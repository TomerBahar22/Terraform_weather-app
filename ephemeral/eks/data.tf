# Resources from the persistent stack (../../persistent), looked up by name.
# Outputs of ../network come in as variables (terragrunt.hcl).

# Account ID, for building ARNs
data "aws_caller_identity" "current" {}

# App images: the build pushes here, Kyverno reads signatures from here
data "aws_ecr_repository" "app" {
  name = var.ecr_repository_name
}

# CloudNativePG backups
data "aws_s3_bucket" "pg_backups" {
  bucket = "${var.project_name}-pg-backups-${data.aws_caller_identity.current.account_id}"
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

