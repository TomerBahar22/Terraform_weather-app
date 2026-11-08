variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-north-1"
}

variable "project_name" {
  description = "Prefix for resource names. Must match project_name in ../ephemeral: it looks these up by name"
  type        = string
  default     = "weather-app"
}

variable "data_az" {
  description = "AZ of the data volumes. Must match data_az in ../ephemeral/network (GitLab, Jenkins and the node group run there)"
  type        = string
  default     = "eu-north-1a"
}

variable "ecr_repository_name" {
  description = "ECR repository for the app images"
  type        = string
  default     = "weather-app"
}

variable "gitlab_data_size" {
  description = "GitLab data volume size in GiB (config, logs, repositories)"
  type        = number
  default     = 20
}

variable "jenkins_data_size" {
  description = "Jenkins data volume size in GiB (JENKINS_HOME)"
  type        = number
  default     = 10
}

variable "mongo_data_size" {
  description = "MongoDB data volume size in GiB"
  type        = number
  default     = 10
}

variable "vault_snapshot_versions" {
  description = "How many older Vault snapshots (S3 versions of latest.snap) to keep"
  type        = number
  default     = 14
}