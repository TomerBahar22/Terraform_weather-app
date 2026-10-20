variable "name" {
  description = "IAM role name"
  type        = string
}

variable "inline_policies" {
  description = "Inline policies: policy name => policy JSON"
  type        = map(string)
  default     = {}
}

variable "managed_policy_arns" {
  description = "Policies to attach: short label => policy ARN"
  type        = map(string)
  default     = {}
}

variable "create_association" {
  description = "false when something else creates the association (e.g. an EKS add-on's own pod_identity_association)"
  type        = bool
  default     = true
}

variable "cluster_name" {
  description = "EKS cluster for the association"
  type        = string
  default     = null
}

variable "namespace" {
  description = "Namespace of the ServiceAccount"
  type        = string
  default     = null
}

variable "service_account" {
  description = "ServiceAccount name"
  type        = string
  default     = null
}
