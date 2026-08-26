variable "region" {
  type = string
}

variable "project_name" {
  type = string
}

variable "vpc_name" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "azs" {
  type = list(string)
}

variable "public_subnets" {
  type = list(string)
}

variable "private_subnets" {
  type = list(string)
}

variable "eks_cluster_name" {
  type = string
}

variable "kubernetes_version" {
  type = string
}

variable "node_instance_types" {
  type = list(string)
}

variable "gitlab_ami" {
  type = string
}

variable "jenkins_ami" {
  type = string
}

variable "jenkins_instance_profile_name" {
  type = string
}
variable "gitlab_instance_profile_name" {
  description = "IAM instance profile granting SSM Session Manager access"
  type        = string
}
variable "ecr_repository_name" {
  type = string
}

variable "admin_ip" {
  description = "Bare IPv4 address, no CIDR suffix"
  type        = string

  validation {
    condition     = can(regex("^\\d+\\.\\d+\\.\\d+\\.\\d+$", var.admin_ip))
    error_message = "admin_ip must be a bare IPv4 address with no /32 suffix."
  }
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

variable "build_namespace" {
  description = "Namespace where Jenkins agent pods run"
  type        = string
  default     = "jenkins"
}

variable "build_service_account" {
  type    = string
  default = "jenkins-agent"
}
variable "app_namespaces" {
  description = "Namespaces the Jenkins agent deploys into"
  type        = list(string)
  default     = ["product", "stage"]
}

variable "jenkins_ec2_role_name" {
  description = "Name of the pre-existing Jenkins EC2 instance role"
  type        = string
  default     = "SSM_EKSInstanceRole"
}