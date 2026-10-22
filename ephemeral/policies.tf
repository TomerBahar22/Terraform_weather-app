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

# LBC: resolve the WAF by name (wafv2-acl-name annotation).
data "aws_iam_policy_document" "lbc_waf_lookup" {
  statement {
    sid       = "ListWebACLs"
    effect    = "Allow"
    actions   = ["wafv2:ListWebACLs"]
    resources = ["*"] # List* calls can't be scoped to one ACL
  }
}
