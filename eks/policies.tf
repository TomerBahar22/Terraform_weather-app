# Permissions for the Pod Identity roles in main.tf


# Jenkins agent pods: build and push images to ECR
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


# AWS Load Balancer Controller: the official policy, downloaded to
# policies/lbc.json (do not hand-edit). Kept as a managed policy, the way the
# AWS install guide creates it.
resource "aws_iam_policy" "lbc" {
  name   = "${var.project_name}-lbc"
  policy = file("${path.module}/policies/lbc.json")
}


# CloudNativePG backups: only this bucket; list it and read/write/delete the backup files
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


# ExternalDNS: change records in this hosted zone only; listing is account-wide
# (the Route 53 List* calls cannot be scoped to one zone)
data "aws_iam_policy_document" "external_dns" {
  statement {
    sid       = "ChangeRecords"
    effect    = "Allow"
    actions   = ["route53:ChangeResourceRecordSets"]
    resources = [data.aws_route53_zone.main.arn]
  }

  statement {
    sid    = "ListZonesAndRecords"
    effect = "Allow"
    actions = [
      "route53:ListHostedZones",
      "route53:ListResourceRecordSets",
      "route53:ListTagsForResources"
    ]
    resources = ["*"]
  }
}

# Jenkins agent pods: sign images with the cosign KMS key 
data "aws_iam_policy_document" "cosign_sign" {
  statement {
    sid       = "CosignKms"
    effect    = "Allow"
    actions   = ["kms:Sign", "kms:GetPublicKey", "kms:DescribeKey"]
    resources = [data.aws_kms_alias.cosign.target_key_arn] # the key ARN
  }
}

# Kyverno admission controller: read image signatures (cosign .sig tags) from ECR
data "aws_iam_policy_document" "kyverno_ecr_read" {
  statement {
    sid       = "EcrAuth"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    sid       = "EcrRead"
    effect    = "Allow"
    actions   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:DescribeImages"]
    resources = [data.aws_ecr_repository.app.arn]
  }
}

# Vault server: auto-unseal with the KMS key 
data "aws_iam_policy_document" "vault_unseal" {
  statement {
    sid       = "VaultKmsUnseal"
    effect    = "Allow"
    actions   = ["kms:Encrypt", "kms:Decrypt", "kms:DescribeKey"]
    resources = [data.aws_kms_alias.vault_unseal.target_key_arn] # the key ARN
  }
}

# Karpenter controller: launch and terminate its own nodes, read prices and
# network info, and pass the node group's role to the nodes it launches
data "aws_iam_policy_document" "karpenter_controller" {
  statement {
    sid    = "LaunchNodes"
    effect = "Allow"
    actions = [
      "ec2:CreateFleet",
      "ec2:RunInstances",
      "ec2:CreateLaunchTemplate",
      "ec2:DeleteLaunchTemplate",
      "ec2:CreateTags",
      "ec2:TerminateInstances"
    ]
    resources = ["*"] # instance and launch template IDs don't exist until Karpenter creates them
  }

  statement {
    sid    = "ReadEc2"
    effect = "Allow"
    actions = [
      "ec2:DescribeAvailabilityZones",
      "ec2:DescribeImages",
      "ec2:DescribeInstances",
      "ec2:DescribeInstanceTypeOfferings",
      "ec2:DescribeInstanceTypes",
      "ec2:DescribeLaunchTemplates",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeSpotPriceHistory",
      "ec2:DescribeSubnets"
    ]
    resources = ["*"] # Describe calls cannot be resource-scoped
  }

  statement {
    sid       = "Pricing"
    effect    = "Allow"
    actions   = ["pricing:GetProducts"]
    resources = ["*"]
  }

  statement {
    sid       = "AmiLookup" # resolves the al2023@latest alias
    effect    = "Allow"
    actions   = ["ssm:GetParameter"]
    resources = ["arn:aws:ssm:${var.region}::parameter/aws/service/*"]
  }

  statement {
    sid       = "DescribeCluster"
    effect    = "Allow"
    actions   = ["eks:DescribeCluster"]
    resources = ["arn:aws:eks:${var.region}:${data.aws_caller_identity.current.account_id}:cluster/${var.eks_cluster_name}"]
  }

  statement {
    sid       = "PassNodeRole" # only the node group's role
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${var.eks_cluster_name}-node"]
  }

  statement {
    sid    = "InstanceProfiles" # Karpenter makes one from the NodeClass role
    effect = "Allow"
    actions = [
      "iam:CreateInstanceProfile",
      "iam:TagInstanceProfile",
      "iam:AddRoleToInstanceProfile",
      "iam:RemoveRoleFromInstanceProfile",
      "iam:DeleteInstanceProfile",
      "iam:GetInstanceProfile",
      "iam:ListInstanceProfiles"
    ]
    resources = ["*"]
  }
}
