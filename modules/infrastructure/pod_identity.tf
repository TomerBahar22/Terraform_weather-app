# ==============================================================================
# 1. JENKINS AGENT: IAM + POD IDENTITY (For Pod Builds & ECR Pushes)
# ==============================================================================
data "aws_iam_policy_document" "build_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "build" {
  name               = "${var.project_name}-build"
  assume_role_policy = data.aws_iam_policy_document.build_assume.json
}

data "aws_iam_policy_document" "ecr_push" {
  statement {
    sid       = "EcrAuth"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"] # GetAuthorizationToken cannot be resource-scoped
  }

  statement {
    sid    = "EcrPushPull"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:CompleteLayerUpload",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer"
    ]
    resources = [aws_ecr_repository.app.arn]
  }
}

resource "aws_iam_role_policy" "ecr_push" {
  name   = "ecr-push"
  role   = aws_iam_role.build.id
  policy = data.aws_iam_policy_document.ecr_push.json
}

resource "kubernetes_service_account_v1" "jenkins_agent" {
  metadata {
    name      = var.build_service_account
    namespace = var.build_namespace
  }
}

# Pod Identity binds the build role to the agent SA (namespace + SA name).
resource "aws_eks_pod_identity_association" "build" {
  cluster_name    = module.eks.cluster_name
  namespace       = var.build_namespace
  service_account = var.build_service_account
  role_arn        = aws_iam_role.build.arn
}


# jenkins controller runs outside the cluster, so it needs an IAM role to schedule agent pods in the build namespace and deploy into the app namespaces.
# The role is assumed by the controller's EC2 instance profile.
# NOTE: still needed while Jenkins owns CD. Once Argo CD takes over deploys,
# shrink this to build_namespace only (or remove).
data "aws_iam_role" "jenkins_ec2_role" {
  name = var.jenkins_ec2_role_name
}

# Controller schedules agent pods in the build namespace and needs the app
# namespaces for deploys — scope to those instead of cluster-wide admin.
resource "aws_eks_access_policy_association" "jenkins_controller" {
  cluster_name  = module.eks.cluster_name
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminPolicy"
  principal_arn = data.aws_iam_role.jenkins_ec2_role.arn

  access_scope {
    type       = "namespace"
    namespaces = concat([var.build_namespace], var.app_namespaces)
  }
}

resource "kubernetes_namespace_v1" "app" {
  for_each = toset(var.app_namespaces)
  metadata {
    name = each.value
  }
}

# NOTE: grants the agent SA deploy rights in app namespaces for Jenkins-driven CD.
# Becomes unnecessary once Argo CD owns deploys — remove in the Argo cleanup step.
resource "kubernetes_role_binding_v1" "jenkins_agent_deployer" {
  for_each = kubernetes_namespace_v1.app

  metadata {
    name      = "${var.project_name}-agent-deployer"
    namespace = each.value.metadata[0].name
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = "edit"
  }

  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account_v1.jenkins_agent.metadata[0].name
    namespace = var.build_namespace
  }
}

resource "kubernetes_namespace_v1" "jenkins" {
  metadata {
    name = "jenkins"
  }
}

# ==============================================================================
# 2. AWS LOAD BALANCER CONTROLLER: IAM + POD IDENTITY
#    Pods in kube-system provision ALBs from Ingress objects.
# ==============================================================================

# Official policy, downloaded to lbc_iam_policy.json (do not hand-edit).
resource "aws_iam_policy" "lbc" {
  name   = "${var.project_name}-lbc"
  policy = file("${path.module}/lbc_iam_policy.json")
}

data "aws_iam_policy_document" "lbc_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lbc" {
  name               = "${var.project_name}-lbc"
  assume_role_policy = data.aws_iam_policy_document.lbc_assume.json
}

resource "aws_iam_role_policy_attachment" "lbc" {
  role       = aws_iam_role.lbc.name
  policy_arn = aws_iam_policy.lbc.arn
}

# Pod Identity binds the LBC role to the controller SA the Helm chart creates.
resource "aws_eks_pod_identity_association" "lbc" {
  cluster_name    = module.eks.cluster_name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.lbc.arn
}