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

variable "vpc_name" {
  description = "Name of the VPC"
  type        = string
  default     = "eks-vpc"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "azs" {
  description = "Availability zones, one per subnet pair"
  type        = list(string)
  default     = ["eu-north-1a", "eu-north-1b"]
}

variable "public_subnets" {
  description = "Public subnet CIDRs. Small: only NAT and ALB ENIs live here."
  type        = list(string)
  default     = ["10.0.0.0/24", "10.0.1.0/24"]
}

variable "private_subnets" {
  description = "Private subnet CIDRs. Large: the VPC CNI gives every pod a real VPC IP."
  type        = list(string)
  default     = ["10.0.16.0/20", "10.0.32.0/20"]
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

variable "gitlab_ami" {
  description = "AMI for the GitLab instance"
  type        = string
}

variable "jenkins_ami" {
  description = "AMI for the Jenkins controller instance"
  type        = string
}

variable "jenkins_instance_profile_name" {
  description = "IAM instance profile granting SSM Session Manager access"
  type        = string
  default     = "SSM_EKSInstanceRole"
}

variable "gitlab_instance_profile_name" {
  description = "IAM instance profile granting SSM Session Manager access"
  type        = string
  default     = "SSMInstanceRole"
}

variable "domain_name" {
  description = "Route 53 hosted zone name"
  type        = string
}

variable "acm_certificate_arn" {
  description = "ACM certificate ARN covering *.<domain_name>"
  type        = string
}

variable "ecr_repository_name" {
  description = "ECR repository for application images"
  type        = string
  default     = "weather-app"
}

variable "data_az" {
  description = "AZ of the persistent data volumes (must match data_az in ../persistent). GitLab, Jenkins and the node group run here."
  type        = string
  default     = "eu-north-1a"

  validation {
    condition     = contains(var.azs, var.data_az)
    error_message = "data_az must be one of azs."
  }
}

variable "gitlab_data_path" {
  description = "Host directory GitLab keeps its data in (GITLAB_HOME, bind-mounted into the container)"
  type        = string
  default     = "/srv/gitlab"
}

variable "jenkins_data_path" {
  description = "Host directory of the jenkins_home Docker volume (check: docker volume inspect jenkins_jenkins_home)"
  type        = string
  default     = "/var/lib/docker/volumes/jenkins_jenkins_home/_data"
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
  description = "Admin IP for the EKS endpoint and ALB rules. Empty = auto-detect (laptop). Jenkins passes the currently deployed one."
  type        = string
  default     = ""
}

variable "admin_principal_arn" {
  description = "IAM principal granted EKS cluster admin"
  type        = string
}
