variable "project_name" {
  description = "Prefix for resource names"
  type        = string
}

variable "vpc_id" {
  description = "VPC of the ALB and its target groups"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC address range; the ALB may only send traffic inside it"
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets for the ALB (2+ AZs)"
  type        = list(string)
}

variable "acm_certificate_arn" {
  description = "Certificate for the HTTPS listener; must cover gitlab.<domain> and jenkins.<domain>"
  type        = string
}

variable "domain_name" {
  description = "Route 53 hosted zone; gitlab.<domain> and jenkins.<domain> are created in it"
  type        = string
}

variable "admin_ip" {
  description = "Only IP the GitLab/Jenkins listener rules let through (bare IPv4, no /32)"
  type        = string
}

variable "gitlab_instance_id" {
  description = "GitLab instance to register in its target group"
  type        = string
}

variable "jenkins_instance_id" {
  description = "Jenkins instance to register in its target group"
  type        = string
}
