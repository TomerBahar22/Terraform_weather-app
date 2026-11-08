variable "name" {
  description = "Web ACL name"
  type        = string
}

variable "alb_arn" {
  description = "ALB to protect (the infra ALB; the app ALB is attached by the LB Controller)"
  type        = string
}

variable "app_hosts" {
  description = "Public app hosts the Common rule set inspects (GitLab/Jenkins are excluded)"
  type        = list(string)

  validation { # the WAF or_statement needs at least 2 statements
    condition     = length(var.app_hosts) >= 2
    error_message = "app_hosts needs at least 2 hosts (the WAF or_statement needs 2+ statements)."
  }
}