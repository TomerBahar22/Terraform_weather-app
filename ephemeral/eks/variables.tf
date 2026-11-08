variable "region" {
  description = "AWS region for every resource in this stack"
  type        = string
  default     = "eu-north-1"
}

variable "project_name" {
  description = "Prefix for IAM role names. Must match the persistent stack: its resources are looked up by name"
  type        = string
  default     = "weather-app"
}

variable "eks_cluster_name" {
  description = "EKS cluster name; also used for the node role name and Karpenter's discovery tags"
  type        = string
  default     = "project-eks-cluster"
}

variable "kubernetes_version" {
  description = "EKS control plane version"
  type        = string
  default     = "1.35"
}

variable "node_instance_types" {
  description = "Spot instance types for the node group. Several types = several spot pools; all 8 GiB (4 GiB types run out of memory)"
  type        = list(string)
  default     = ["t3.large", "m5.large", "m6i.large"]
}

variable "jenkins_instance_profile_name" {
  description = "Jenkins controller's instance profile; its role (same name) gets edit rights in build_namespace"
  type        = string
  default     = "SSM_EKSInstanceRole"
}

variable "domain_name" {
  description = "Route 53 hosted zone; ExternalDNS may only change records in it"
  type        = string
}

variable "ecr_repository_name" {
  description = "ECR repository (persistent stack) that the build pushes to and Kyverno reads from"
  type        = string
  default     = "weather-app"
}

variable "build_namespace" {
  description = "Namespace of the Jenkins agent pods"
  type        = string
  default     = "jenkins"
}

variable "build_service_account" {
  description = "ServiceAccount of the Jenkins agent pods; gets ECR push and cosign signing"
  type        = string
  default     = "jenkins-agent"
}

variable "pg_namespace" {
  description = "Namespace of the CloudNativePG cluster"
  type        = string
  default     = "postgres"
}

variable "pg_cluster_name" {
  description = "CloudNativePG Cluster name; CNPG creates a ServiceAccount with this name, which gets the backup bucket"
  type        = string
  default     = "weather-pg"
}

variable "admin_ip" {
  description = "Only IP allowed to reach the public EKS endpoint. Empty = detect this machine's public IP; CI passes the deployed one"
  type        = string
  default     = ""
}

variable "admin_principal_arn" {
  description = "IAM user or role that gets cluster-admin"
  type        = string
}

# From ../network (Terragrunt dependency)

variable "vpc_id" {
  description = "VPC to create the cluster in"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnets for the control plane ENIs, one per AZ"
  type        = list(string)
}

variable "data_subnet_id" {
  description = "Private subnet in the data AZ, where the node group runs"
  type        = string
}
