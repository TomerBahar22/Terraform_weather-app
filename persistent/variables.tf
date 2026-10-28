variable "region" {
  type    = string
  default = "eu-north-1"
}

variable "project_name" {
  description = "Must match project_name in the main stack (volumes are looked up by name)"
  type        = string
  default     = "weather-app"
}

variable "data_az" {
  description = "AZ for the data volumes. Must match data_az in ../ephemeral (GitLab, Jenkins and the node group run there)."
  type        = string
  default     = "eu-north-1a"
}

variable "ecr_repository_name" {
  type    = string
  default = "weather-app"
}

variable "gitlab_data_size" {
  description = "GiB for GitLab config, logs and repositories"
  type        = number
  default     = 20
}

variable "jenkins_data_size" {
  description = "GiB for JENKINS_HOME"
  type        = number
  default     = 10
}

variable "mongo_data_size" {
  description = "GiB for MongoDB data"
  type        = number
  default     = 10
}

variable "vault_snapshot_versions" {
  description = "How many older Vault snapshots (S3 versions of latest.snap) to keep"
  type        = number
  default     = 14
}