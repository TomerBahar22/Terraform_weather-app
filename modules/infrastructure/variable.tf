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

variable "build_namespace" {
  description = "Namespace where Jenkins agent pods run"
  type        = string
  default     = "jenkins"
}

variable "build_service_account" {
  type    = string
  default = "jenkins-agent"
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
