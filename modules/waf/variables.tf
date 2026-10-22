variable "name" {
  description = "The name of the WAF"
  type        = string
}

variable "alb_arn" {
  description = "ALB to protect (the infra ALB; the app ALB is attached by the LB Controller)"
  type        = string
}

variable "app_hosts" {
  description = "Public app hosts the Common rule set inspects (GitLab/Jenkins/n8n are excluded)"
  type        = list(string)

  validation { #checks that [stage.tomerbahar.click] and [weather.tomerbahar.click] are in the list
    condition     = length(var.app_hosts) >= 2
    error_message = "or_statement needs at least 2 hosts."
  }
}