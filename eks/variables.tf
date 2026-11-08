variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-north-1"
}

variable "project_name" {
  description = "Prefix used for resource names"
  type        = string
  default     = "weather-app"
}

variable "eks_cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
  default     = "project-eks-cluster"
}

variable "kubernetes_version" {
  description = "EKS control plane version"
  type        = string
  default     = "1.35"
}

variable "node_instance_types" {
  description = "Instance types for the node group. Multiple types means multiple spot capacity pools. All 8 GiB: 4 GiB types (c5.large) fill up on memory requests."
  type        = list(string)
  default     = ["t3.large", "m5.large", "m6i.large"]
}

variable "jenkins_instance_profile_name" {
  description = "Jenkins controller's instance profile (its role has the same name); gets edit rights in build_namespace"
  type        = string
  default     = "SSM_EKSInstanceRole"
}

variable "domain_name" {
  description = "Route 53 hosted zone name"
  type        = string
}

variable "ecr_repository_name" {
  description = "ECR repository for application images"
  type        = string
  default     = "weather-app"
}

variable "build_namespace" {
  description = "Namespace where Jenkins agent pods run"
  type        = string
  default     = "jenkins"
}

variable "build_service_account" {
  description = "ServiceAccount of the Jenkins agent pods (pushes to ECR)"
  type        = string
  default     = "jenkins-agent"
}

variable "pg_namespace" {
  description = "Namespace of the CloudNativePG cluster"
  type        = string
  default     = "postgres"
}

variable "pg_cluster_name" {
  description = "CloudNativePG Cluster name; CNPG creates a ServiceAccount with the same name"
  type        = string
  default     = "weather-pg"
}

variable "admin_ip" {
  description = "Admin IP for the EKS endpoint. Empty = auto-detect (laptop). Jenkins passes the currently deployed one."
  type        = string
  default     = ""
}

variable "admin_principal_arn" {
  description = "IAM principal granted EKS cluster admin"
  type        = string
}
