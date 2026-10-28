# Everything this stack uses from the persistent stack (../persistent),
# looked up by name. The two stacks share no state.

data "aws_caller_identity" "current" {}

data "aws_ecr_repository" "app" {
  name = var.ecr_repository_name
}

data "aws_s3_bucket" "pg_backups" {
  bucket = "${var.project_name}-pg-backups-${data.aws_caller_identity.current.account_id}"
}

data "aws_ebs_volume" "gitlab_data" {
  most_recent = true

  filter {
    name   = "tag:Name"
    values = ["${var.project_name}-gitlab-data"]
  }
}

data "aws_ebs_volume" "jenkins_data" {
  most_recent = true

  filter {
    name   = "tag:Name"
    values = ["${var.project_name}-jenkins-data"]
  }
}

# The hosted zone itself is never managed here; ExternalDNS writes records into it
data "aws_route53_zone" "main" {
  name = var.domain_name
}

# KMS key for signing container images with cosign.
data "aws_kms_alias" "cosign" {
  name = "alias/${var.project_name}-cosign"
}

# KMS key Vault uses for auto-unseal (encrypts Vault's root key).
data "aws_kms_alias" "vault_unseal" {
  name = "alias/${var.project_name}-vault-unseal"
}