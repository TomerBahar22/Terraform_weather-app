# 1. JENKINS AGENT: IAM + POD IDENTITY (For Pod Builds & ECR Pushes)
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
      "ecr:GetDownloadUrlForLayer",
      "ecr:DescribeImages"
    ]
    resources = [data.aws_ecr_repository.app.arn]
  }
}

resource "aws_iam_role_policy" "ecr_push" {
  name   = "ecr-push"
  role   = aws_iam_role.build.id
  policy = data.aws_iam_policy_document.ecr_push.json
}

# Pod Identity binds the build role to the agent SA (namespace + SA name).
# The SA itself is created by the jenkins-bootstrap Helm chart, not Terraform.
# This association is a string-matched mapping — it can exist before the SA does
# and activates once a matching SA appears. Pure AWS resource: destroys without
# needing cluster API access.
resource "aws_eks_pod_identity_association" "build" {
  cluster_name    = module.eks.cluster_name
  namespace       = var.build_namespace
  service_account = var.build_service_account
  role_arn        = aws_iam_role.build.arn
}


# 2. AWS LOAD BALANCER CONTROLLER: IAM + POD IDENTITY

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

# 3. EBS CSI DRIVER: IAM + POD IDENTITY

data "aws_iam_policy_document" "ebs_csi_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy_attachment" "ebs_csi_driver" {
  role       = aws_iam_role.ebs_csi_driver.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

resource "aws_iam_role" "ebs_csi_driver" {
  name               = "${var.project_name}-ebs-csi-driver"
  assume_role_policy = data.aws_iam_policy_document.ebs_csi_assume.json
}


# 4. POSTGRES BACKUPS (CloudNativePG + Barman Cloud plugin): IAM + POD IDENTITY

# The bucket lives in the persistent stack; look it up by name (same pattern as ECR).
data "aws_s3_bucket" "pg_backups" {
  bucket = "${var.project_name}-pg-backups-${data.aws_caller_identity.current.account_id}"
}

data "aws_iam_policy_document" "pg_backup_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "pg_backup" {
  name               = "${var.project_name}-pg-backup"
  assume_role_policy = data.aws_iam_policy_document.pg_backup_assume.json
}

# Only this bucket: list it, and read/write/delete the backup files in it.
data "aws_iam_policy_document" "pg_backup" {
  statement {
    sid       = "ListBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = [data.aws_s3_bucket.pg_backups.arn]
  }

  statement {
    sid       = "ReadWriteBackups"
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${data.aws_s3_bucket.pg_backups.arn}/*"]
  }
}

resource "aws_iam_role_policy" "pg_backup" {
  name   = "pg-backup-s3"
  role   = aws_iam_role.pg_backup.id
  policy = data.aws_iam_policy_document.pg_backup.json
}

# Binds the role to the ServiceAccount CNPG creates for the Cluster (named after it).
# A separate association is fine here: the Postgres pods start long after
# terraform apply (bringup.sh creates the Cluster), so there's no startup race.
resource "aws_eks_pod_identity_association" "pg_backup" {
  cluster_name    = module.eks.cluster_name
  namespace       = var.pg_namespace
  service_account = var.pg_cluster_name
  role_arn        = aws_iam_role.pg_backup.arn
}
