variable "name" {
  description = "IAM role name"
  type        = string
}

variable "inline_policies" {
  description = "Inline policies written for this role only: policy name => policy JSON"
  type        = map(string)
  default     = {}
}

variable "managed_policy_arns" {
  description = "Existing policies to attach (AWS- or customer-managed): short label => policy ARN"
  type        = map(string)
  default     = {}
}

variable "create_association" {
  description = "false when something else creates the association, e.g. an EKS add-on's own pod_identity_association"
  type        = bool
  default     = true
}

variable "cluster_name" {
  description = "EKS cluster for the association (needed when create_association = true)"
  type        = string
  default     = null
}

variable "namespace" {
  description = "Namespace of the ServiceAccount (needed when create_association = true)"
  type        = string
  default     = null
}

variable "service_account" {
  description = "ServiceAccount the role is bound to (needed when create_association = true)"
  type        = string
  default     = null
}
