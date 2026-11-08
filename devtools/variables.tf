variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-north-1"
}

variable "project_name" {
  description = "Prefix used for resource names"
  type        = string
  default     = "weather-app"
}

variable "gitlab_ami" {
  description = "AMI for the GitLab instance"
  type        = string
}

variable "jenkins_ami" {
  description = "AMI for the Jenkins controller instance"
  type        = string
}

variable "jenkins_instance_profile_name" {
  description = "IAM instance profile granting SSM Session Manager access"
  type        = string
  default     = "SSM_EKSInstanceRole"
}

variable "gitlab_instance_profile_name" {
  description = "IAM instance profile granting SSM Session Manager access"
  type        = string
  default     = "SSMInstanceRole"
}

variable "domain_name" {
  description = "Route 53 hosted zone name"
  type        = string
}

variable "acm_certificate_arn" {
  description = "ACM certificate ARN covering *.<domain_name>"
  type        = string
}

variable "gitlab_data_path" {
  description = "Host directory GitLab keeps its data in (GITLAB_HOME, bind-mounted into the container)"
  type        = string
  default     = "/srv/gitlab"
}

variable "jenkins_data_path" {
  description = "Host directory of the jenkins_home Docker volume (check: docker volume inspect jenkins_jenkins_home)"
  type        = string
  default     = "/var/lib/docker/volumes/jenkins_jenkins_home/_data"
}

variable "admin_ip" {
  description = "Admin IP for the ALB listener rules. Empty = auto-detect (laptop). Jenkins passes the currently deployed one."
  type        = string
  default     = ""
}
