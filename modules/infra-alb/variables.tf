variable "project_name" {
  description = "Prefix for resource names"
  type        = string
}

variable "vpc_id" {
  type = string
}

variable "vpc_cidr" {
  description = "Outbound from the ALB is limited to the VPC"
  type        = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "acm_certificate_arn" {
  type = string
}

variable "domain_name" {
  description = "Route 53 hosted zone; gitlab.<domain> and jenkins.<domain> are created in it"
  type        = string
}

variable "admin_ip" {
  description = "Bare IPv4 address allowed through the listener rules"
  type        = string
}

variable "gitlab_instance_id" {
  type = string
}

variable "jenkins_instance_id" {
  type = string
}
