variable "name" {
  description = "VPC name; prefix for every resource name in this module"
  type        = string
}

variable "region" {
  description = "AWS region (for the S3 endpoint service name)"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
}

variable "azs" {
  description = "Availability zones, one public + one private subnet each. The first one gets the NAT gateway."
  type        = list(string)
}

variable "public_subnets" {
  description = "Public subnet CIDRs, same order as azs"
  type        = list(string)

  validation {
    condition     = length(var.public_subnets) == length(var.azs)
    error_message = "public_subnets needs exactly one CIDR per AZ."
  }
}

variable "private_subnets" {
  description = "Private subnet CIDRs, same order as azs"
  type        = list(string)

  validation {
    condition     = length(var.private_subnets) == length(var.azs)
    error_message = "private_subnets needs exactly one CIDR per AZ."
  }
}
