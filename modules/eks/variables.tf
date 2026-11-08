variable "project_name" {
  description = "Prefix for the IAM role names created here"
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster name; also the node role name prefix and Karpenter's discovery tag"
  type        = string
}

variable "kubernetes_version" {
  description = "EKS control plane version"
  type        = string
}

variable "vpc_id" {
  description = "VPC of the cluster"
  type        = string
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
  description = "Spot instance types for the node group"
  type        = list(string)
}

variable "admin_ip" {
  description = "Only IP allowed to reach the public endpoint (bare IPv4, no /32)"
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
  description = "Namespace the Jenkins role may edit (where its agent pods run)"
  type        = string
}

variable "api_access" {
  description = "Extra SGs allowed to the API server on 443: label => { security_group_id, description }. Unused today: ../ephemeral/devtools adds the Jenkins rule itself"
  type = map(object({
    security_group_id = string
    description       = string
  }))
  default = {}
}

variable "admin_principal_arn" {
  description = "IAM user or role that gets cluster-admin"
  type        = string
}
