variable "region" {
  description = "AWS region for every resource in this stack"
  type        = string
  default     = "eu-north-1"
}

variable "project_name" {
  description = "Prefix for resource names. Must match the persistent stack: the data volumes are looked up by name"
  type        = string
  default     = "weather-app"
}

variable "gitlab_ami" {
  description = "Baked GitLab AMI"
  type        = string
}

variable "jenkins_ami" {
  description = "Baked Jenkins controller AMI"
  type        = string
}

variable "jenkins_instance_profile_name" {
  description = "Jenkins controller's instance profile (SSM access; its role also has an EKS access entry)"
  type        = string
  default     = "SSM_EKSInstanceRole"
}

variable "gitlab_instance_profile_name" {
  description = "GitLab's instance profile (SSM Session Manager access)"
  type        = string
  default     = "SSMInstanceRole"
}

variable "domain_name" {
  description = "Route 53 hosted zone; gitlab.<domain> and jenkins.<domain> are created in it"
  type        = string
}

variable "acm_certificate_arn" {
  description = "Certificate for the infra ALB; must cover *.<domain_name>"
  type        = string
}

variable "gitlab_data_path" {
  description = "GitLab's data directory on the host (GITLAB_HOME, bind-mounted into the container)"
  type        = string
  default     = "/srv/gitlab"
}

variable "jenkins_data_path" {
  description = "Host directory of the jenkins_home Docker volume (check: docker volume inspect jenkins_jenkins_home)"
  type        = string
  default     = "/var/lib/docker/volumes/jenkins_jenkins_home/_data"
}

variable "admin_ip" {
  description = "Only IP allowed through the GitLab/Jenkins listener rules. Empty = detect this machine's public IP; CI passes the deployed one"
  type        = string
  default     = ""
}

# From ../network (Terragrunt dependency)

variable "vpc_id" {
  description = "VPC for the instances and the infra ALB"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC address range; the infra ALB may only send traffic inside it"
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets for the infra ALB"
  type        = list(string)
}

variable "data_subnet_id" {
  description = "Private subnet in the data AZ; GitLab and Jenkins must run next to their data volumes"
  type        = string
}

# From ../eks (Terragrunt dependency)

variable "node_security_group_id" {
  description = "EKS node security group; agent pods reach GitLab and Jenkins from it"
  type        = string
}

variable "cluster_security_group_id" {
  description = "EKS cluster security group; gets the Jenkins -> API server rule"
  type        = string
}
