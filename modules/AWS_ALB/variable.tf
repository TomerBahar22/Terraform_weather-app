variable "project_name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "security_group_id" {
  description = "Created in the infrastructure module so GitLab and Jenkins can reference it"
  type        = string
}

variable "acm_certificate_arn" {
  type = string
}

variable "domain_name" {
  type = string
}

variable "gitlab_instance_id" {
  type = string
}

variable "jenkins_instance_id" {
  type = string
}

variable "admin_ip" {
  type = string
}

variable "node_asg_names" {
  type = list(string)
}

variable "product_node_port" {
  type = number
}

variable "stage_node_port" {
  type = number
}

variable "product_subdomain" {
  type    = string
}

variable "stage_subdomain" {
  type    = string
}

variable "app_health_check_path" {
  type    = string
  default = "/"
}

variable "node_asg_name" {
  type = string
}