# One IAM role for one Kubernetes ServiceAccount through EKS Pod Identity:
# trust policy + permissions + (optionally) the association that binds the
# role to <namespace>/<service_account>.
#
# The association is a string match, so it can exist before the
# ServiceAccount does; it activates once a matching SA appears.

data "aws_iam_policy_document" "assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = var.name
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

# Permissions written for this role only (map key = policy name)
resource "aws_iam_role_policy" "this" {
  for_each = var.inline_policies

  name   = each.key
  role   = aws_iam_role.this.id
  policy = each.value
}

# AWS-managed or customer-managed policies (map key = a short label)
resource "aws_iam_role_policy_attachment" "this" {
  for_each = var.managed_policy_arns

  role       = aws_iam_role.this.name
  policy_arn = each.value
}

resource "aws_eks_pod_identity_association" "this" {
  count = var.create_association ? 1 : 0

  cluster_name    = var.cluster_name
  namespace       = var.namespace
  service_account = var.service_account
  role_arn        = aws_iam_role.this.arn

  lifecycle {
    precondition {
      condition     = var.cluster_name != null && var.namespace != null && var.service_account != null
      error_message = "create_association = true needs cluster_name, namespace and service_account."
    }
  }
}
