# AWS access for pods (EKS Pod Identity). Policies: policies.tf

# Jenkins agent: push images to ECR and sign them
module "build_pod_identity" {
  source = "../../modules/pod-identity"

  name            = "${var.project_name}-build"
  cluster_name    = module.eks.cluster_name
  namespace       = var.build_namespace
  service_account = var.build_service_account
  inline_policies = {
    "ecr-push"    = data.aws_iam_policy_document.ecr_push.json
    "cosign-sign" = data.aws_iam_policy_document.cosign_sign.json
  }
}

# AWS Load Balancer Controller (LBC)
module "lbc_pod_identity" {
  source = "../../modules/pod-identity"

  name            = "${var.project_name}-lbc"
  cluster_name    = module.eks.cluster_name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller" # created by the LBC Helm chart
  managed_policy_arns = {
    lbc = aws_iam_policy.lbc.arn
  }
}

# CNPG creates a ServiceAccount named after the Cluster. Its pods start long
# after apply (bootstrap.sh creates the Cluster), so there's no startup race.
module "pg_backup_pod_identity" {
  source = "../../modules/pod-identity"

  name            = "${var.project_name}-pg-backup"
  cluster_name    = module.eks.cluster_name
  namespace       = var.pg_namespace
  service_account = var.pg_cluster_name
  inline_policies = {
    "pg-backup-s3" = data.aws_iam_policy_document.pg_backup.json
  }
}

# ExternalDNS (gitops/apps/external-dns.yaml) creates the HTTPRoute hosts' records
module "external_dns_pod_identity" {
  source = "../../modules/pod-identity"

  name            = "${var.project_name}-external-dns"
  cluster_name    = module.eks.cluster_name
  namespace       = "external-dns"
  service_account = "external-dns" # created by the ExternalDNS Helm chart
  inline_policies = {
    "route53-records" = data.aws_iam_policy_document.external_dns.json
  }
}

# Jenkins Terraform CI pods: plan only (read-only)
module "terraform_plan_pod_identity" {
  source = "../../modules/pod-identity"

  name            = "${var.project_name}-terraform-plan"
  cluster_name    = module.eks.cluster_name
  namespace       = var.build_namespace
  service_account = "jenkins-terraform" # gitops/manifests/jenkins
  managed_policy_arns = {
    readonly = "arn:aws:iam::aws:policy/ReadOnlyAccess"
  }
}

# Kyverno: read cosign signatures from ECR
module "kyverno_pod_identity" {
  source = "../../modules/pod-identity"

  name            = "${var.project_name}-kyverno"
  cluster_name    = module.eks.cluster_name
  namespace       = "kyverno"
  service_account = "kyverno-admission-controller"
  inline_policies = {
    "ecr-read" = data.aws_iam_policy_document.kyverno_ecr_read.json
  }
}

# Vault auto-unseal with KMS
module "vault_pod_identity" {
  source = "../../modules/pod-identity"

  name            = "${var.project_name}-vault"
  cluster_name    = module.eks.cluster_name
  namespace       = "vault"
  service_account = "vault" # created by the Vault Helm chart (release name "vault")
  inline_policies = {
    "vault-kms-unseal" = data.aws_iam_policy_document.vault_unseal.json
  }
}

# Karpenter controller: launches and removes its own nodes
module "karpenter_pod_identity" {
  source = "../../modules/pod-identity"

  name            = "${var.project_name}-karpenter"
  cluster_name    = module.eks.cluster_name
  namespace       = "karpenter"
  service_account = "karpenter" # created by the Karpenter Helm chart
  inline_policies = {
    "karpenter-controller" = data.aws_iam_policy_document.karpenter_controller.json
  }
}
