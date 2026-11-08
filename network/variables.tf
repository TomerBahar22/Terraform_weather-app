variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-north-1"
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

variable "data_az" {
  description = "AZ of the persistent data volumes (must match data_az in ../persistent). GitLab, Jenkins and the node group run here."
  type        = string
  default     = "eu-north-1a"

  validation {
    condition     = contains(var.azs, var.data_az)
    error_message = "data_az must be one of azs."
  }
}
