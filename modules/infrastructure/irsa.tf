# ==============================================================================
# 1. JENKINS AGENT: IAM + IRSA + ROLE BINDING (For Pod Builds & ECR Pushes)
# ==============================================================================

data "aws_iam_policy_document" "build_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [module.eks.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${module.eks.oidc_provider}:sub"
      values   = ["system:serviceaccount:${var.build_namespace}:${var.build_service_account}"]
    }

    condition {
      test     = "StringEquals"
      variable = "${module.eks.oidc_provider}:aud"
      values   = ["sts.amazonaws.com"]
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
    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.build.arn
    }
  }
}


# jenkins controller runs outside the cluster, so it needs an IAM role to schedule agent pods in the build namespace and deploy into the app namespaces.
# The role is assumed by the controller's EC2 instance profile.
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