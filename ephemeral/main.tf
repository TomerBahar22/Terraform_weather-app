# VPC 
module "network" {
  source = "../modules/network"

  name            = var.vpc_name
  region          = var.region
  vpc_cidr        = var.vpc_cidr
  azs             = var.azs
  public_subnets  = var.public_subnets
  private_subnets = var.private_subnets
}

# EKS cluster and its node group. The cluster is private, with no public endpoint.
module "eks" {
  source = "../modules/eks"

  project_name        = var.project_name
  cluster_name        = var.eks_cluster_name
  kubernetes_version  = var.kubernetes_version
  vpc_id              = module.network.vpc_id
  subnet_ids          = module.network.private_subnet_ids
  node_subnet_ids     = [module.network.private_subnet_ids_by_az[var.data_az]]
  node_instance_types = var.node_instance_types
  admin_ip            = local.my_ip
  admin_principal_arn = var.admin_principal_arn

  # the Jenkins instance role has the same name as its instance profile
  jenkins_principal_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${var.jenkins_instance_profile_name}"
  jenkins_namespace     = var.build_namespace

  api_access = {
    jenkins = {
      security_group_id = module.jenkins.security_group_id
      description       = "Jenkins controller to EKS API server"
    }
  }
}

# GitLab and Jenkins on EC2, in the data volumes' AZ

module "gitlab" {
  source = "../modules/ec2-service"

  name        = "${var.project_name}-gitlab"
  description = "Self-hosted GitLab"
  role        = "scm"

  vpc_id                = module.network.vpc_id
  subnet_id             = module.network.private_subnet_ids_by_az[var.data_az]
  private_ip            = "10.0.17.18" # Argo CD and Jenkins reach GitLab by this IP
  ami                   = var.gitlab_ami
  instance_type         = "t3.large"
  instance_profile_name = var.gitlab_instance_profile_name

  data_volume_id = data.aws_ebs_volume.gitlab_data.id
  data_volume_az = data.aws_ebs_volume.gitlab_data.availability_zone
  data_path      = var.gitlab_data_path

  ingress_rules = {
    alb = {
      port                     = 80
      source_security_group_id = module.infra_alb.security_group_id
      description              = "HTTP from infra ALB"
    }
    jenkins = {
      port                     = 80
      source_security_group_id = module.jenkins.security_group_id
      description              = "Jenkins cloning repositories"
    }
    nodes = {
      port                     = 80
      source_security_group_id = module.eks.node_security_group_id
      description              = "Agent pods cloning repositories"
    }
  }
  egress_description = "Package downloads via NAT"
}

module "jenkins" {
  source = "../modules/ec2-service"

  name        = "${var.project_name}-jenkins"
  description = "Jenkins controller"
  role        = "ci"

  vpc_id                = module.network.vpc_id
  subnet_id             = module.network.private_subnet_ids_by_az[var.data_az]
  private_ip            = "10.0.19.125"
  ami                   = var.jenkins_ami
  instance_type         = "t3.medium"
  instance_profile_name = var.jenkins_instance_profile_name

  data_volume_id = data.aws_ebs_volume.jenkins_data.id
  data_volume_az = data.aws_ebs_volume.jenkins_data.availability_zone
  data_path      = var.jenkins_data_path

  # Agent pods talk to the controller over two ports: 8080 for the initial
  # handshake and artifact upload, 50000 for the JNLP channel
  ingress_rules = {
    alb = {
      port                     = 8080
      source_security_group_id = module.infra_alb.security_group_id
      description              = "HTTP from infra ALB"
    }
    gitlab = {
      port                     = 8080
      source_security_group_id = module.gitlab.security_group_id
      description              = "GitLab webhooks"
    }
    nodes_http = {
      port                     = 8080
      source_security_group_id = module.eks.node_security_group_id
      description              = "Agent pods HTTP to controller"
    }
    nodes_jnlp = {
      port                     = 50000
      source_security_group_id = module.eks.node_security_group_id
      description              = "Agent pods JNLP to controller"
    }
  }
  egress_description = "Plugin downloads and AWS API via NAT"
}

# ALB for gitlab and jenkins
module "infra_alb" {
  source = "../modules/infra-alb"

  project_name        = var.project_name
  vpc_id              = module.network.vpc_id
  vpc_cidr            = module.network.vpc_cidr
  public_subnet_ids   = module.network.public_subnet_ids
  acm_certificate_arn = var.acm_certificate_arn
  domain_name         = var.domain_name
  admin_ip            = local.my_ip
  gitlab_instance_id  = module.gitlab.instance_id
  jenkins_instance_id = module.jenkins.instance_id
}


# AWS access for pods (EKS Pod Identity). Policies: policies.tf

module "build_pod_identity" { # pod identity for the Jenkins agent 
  source = "../modules/pod-identity"

  name            = "${var.project_name}-build"
  cluster_name    = module.eks.cluster_name
  namespace       = var.build_namespace
  service_account = var.build_service_account
  inline_policies = {
    "ecr-push"    = data.aws_iam_policy_document.ecr_push.json
    "cosign-sign" = data.aws_iam_policy_document.cosign_sign.json
  }
}

module "lbc_pod_identity" { # pod identity for the AWS Load Balancer Controller (LBC)
  source = "../modules/pod-identity"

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
  source = "../modules/pod-identity"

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
  source = "../modules/pod-identity"

  name            = "${var.project_name}-external-dns"
  cluster_name    = module.eks.cluster_name
  namespace       = "external-dns"
  service_account = "external-dns" # created by the ExternalDNS Helm chart
  inline_policies = {
    "route53-records" = data.aws_iam_policy_document.external_dns.json
  }
}

module "waf" { # WAF protects the two ALBs
  source    = "../modules/waf"
  name      = "${var.project_name}-waf"
  app_hosts = ["weather.${var.domain_name}", "stage.${var.domain_name}"]
  alb_arn   = module.infra_alb.alb_arn
}

# Jenkins Terraform CI pods: plan only (read-only)
module "terraform_plan_pod_identity" {
  source = "../modules/pod-identity"

  name            = "${var.project_name}-terraform-plan"
  cluster_name    = module.eks.cluster_name
  namespace       = var.build_namespace
  service_account = "jenkins-terraform" # gitops/manifests/jenkins
  managed_policy_arns = {
    readonly = "arn:aws:iam::aws:policy/ReadOnlyAccess"
  }
}

module "kyverno_pod_identity" { # Kyverno: read cosign signatures from ECR
  source = "../modules/pod-identity"

  name            = "${var.project_name}-kyverno"
  cluster_name    = module.eks.cluster_name
  namespace       = "kyverno"
  service_account = "kyverno-admission-controller"
  inline_policies = {
    "ecr-read" = data.aws_iam_policy_document.kyverno_ecr_read.json
  }
}

module "vault_pod_identity" { # Vault auto-unseal with KMS
  source = "../modules/pod-identity"

  name            = "${var.project_name}-vault"
  cluster_name    = module.eks.cluster_name
  namespace       = "vault"
  service_account = "vault" # created by the Vault Helm chart (release name "vault")
  inline_policies = {
    "vault-kms-unseal" = data.aws_iam_policy_document.vault_unseal.json
  }
}

module "karpenter_pod_identity" {
  source          = "../modules/pod-identity"
  name            = "${var.project_name}-karpenter"
  cluster_name    = module.eks.cluster_name
  namespace       = "karpenter"
  service_account = "karpenter"
  inline_policies = {
    "karpenter-controller" = data.aws_iam_policy_document.karpenter_controller.json
  }
}
