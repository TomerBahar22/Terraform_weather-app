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
  description = "Instance types for the node group. Multiple types means multiple spot capacity pools."
  type        = list(string)
  default     = ["t3.large", "m5.large", "m6i.large", "c5.large"]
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

variable "app_subdomain" {
  description = "Subdomain for the weather app"
  type        = string
  default     = "weather"
}

variable "app_node_port" {
  description = "NodePort for the weather app. Must match nodePort in service.yaml."
  type        = number
  default     = 30080
}

variable "app_health_check_path" {
  description = "Path the ALB polls on the app. Must return 200."
  type        = string
  default     = "/"
}
variable "product_node_port" {
  description = "NodePort the weather app Service listens on. Must match the Service manifest."
  type        = number
  default     = 30080
}
variable "stage_node_port" {
  description = "NodePort the weather app Service listens on. Must match the Service manifest."
  type        = number
  default     = 30081
}

variable "product_app_namespace" {
  type    = string
  default = "product"
}
variable "stage_app_namespace" {
  type    = string
  default = "stage"
}

variable "product_subdomain" {
  type    = string
  default = "weather"
}

variable "stage_subdomain" {
  type    = string
  default = "stage"
}