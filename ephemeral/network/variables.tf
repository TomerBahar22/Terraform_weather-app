variable "region" {
  description = "AWS region for every resource in this stack"
  type        = string
  default     = "eu-north-1"
}

variable "vpc_name" {
  description = "VPC Name tag; also the prefix of every network resource name"
  type        = string
  default     = "eks-vpc"
}

variable "vpc_cidr" {
  description = "VPC address range; every subnet below must fit inside it"
  type        = string
  default     = "10.0.0.0/16"
}

variable "azs" {
  description = "AZs to use, one public and one private subnet each; the first one gets the NAT gateway"
  type        = list(string)
  default     = ["eu-north-1a", "eu-north-1b"]
}

variable "public_subnets" {
  description = "Public subnet CIDRs, one per AZ in azs order. Small: only the NAT gateway and ALB ENIs live here"
  type        = list(string)
  default     = ["10.0.0.0/24", "10.0.1.0/24"]
}

variable "private_subnets" {
  description = "Private subnet CIDRs, one per AZ in azs order. Large: the VPC CNI gives every pod its own VPC IP"
  type        = list(string)
  default     = ["10.0.16.0/20", "10.0.32.0/20"]
}

variable "data_az" {
  description = "AZ of the persistent data volumes (must match data_az in ../../persistent). GitLab, Jenkins and the node group run here"
  type        = string
  default     = "eu-north-1a"

  validation {
    condition     = contains(var.azs, var.data_az)
    error_message = "data_az must be one of azs."
  }
}
