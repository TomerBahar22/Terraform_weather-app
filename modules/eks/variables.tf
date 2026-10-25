variable "project_name" {
  description = "Prefix for the IAM role names created here"
  type        = string
}

variable "cluster_name" {
  type = string
}

variable "kubernetes_version" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  description = "Private subnets for the control plane ENIs"
  type        = list(string)
}

variable "node_subnet_ids" {
  description = "Private subnets for the node group (one AZ: the data volumes live there)"
  type        = list(string)
}

variable "node_instance_types" {
  type = list(string)
}

variable "admin_ip" {
  description = "Bare IPv4 address allowed to reach the public endpoint, no CIDR suffix"
  type        = string

  validation {
    condition     = can(regex("^\\d+\\.\\d+\\.\\d+\\.\\d+$", var.admin_ip))
    error_message = "admin_ip must be a bare IPv4 address with no /32 suffix."
  }
}

variable "jenkins_principal_arn" {
  description = "IAM role of the Jenkins controller; gets edit rights in jenkins_namespace"
  type        = string
}

variable "jenkins_namespace" {
  description = "Namespace where Jenkins agent pods run"
  type        = string
}

variable "api_access" {
  description = "Security groups allowed to reach the API server on 443: label => { security_group_id, description }"
  type = map(object({
    security_group_id = string
    description       = string
  }))
  default = {}
}

variable "admin_principal_arn" {
  description = "IAM principal granted EKS cluster admin"
  type        = string
}
