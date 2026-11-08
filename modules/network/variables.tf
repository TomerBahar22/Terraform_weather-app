variable "name" {
  description = "VPC name; prefix for every resource name in this module"
  type        = string
}

variable "region" {
  description = "AWS region (for the S3 endpoint service name)"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC address range"
  type        = string
}

variable "azs" {
  description = "AZs to use, one public and one private subnet each; the first one gets the NAT gateway"
  type        = list(string)
}

variable "public_subnets" {
  description = "Public subnet CIDRs, one per AZ in azs order"
  type        = list(string)

  validation {
    condition     = length(var.public_subnets) == length(var.azs)
    error_message = "public_subnets needs exactly one CIDR per AZ."
  }
}

variable "private_subnets" {
  description = "Private subnet CIDRs, one per AZ in azs order"
  type        = list(string)

  validation {
    condition     = length(var.private_subnets) == length(var.azs)
    error_message = "private_subnets needs exactly one CIDR per AZ."
  }
}
