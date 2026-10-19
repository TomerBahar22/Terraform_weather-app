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
  description = "AZ for the data volumes. Must be the AZ of the main stack's first private subnet, where GitLab and Jenkins run."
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
