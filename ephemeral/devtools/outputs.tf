# Read by bootstrap.sh: keep the names

output "gitlab_url" {
  value = "https://gitlab.${var.domain_name}"
}

output "jenkins_url" {
  value = "https://jenkins.${var.domain_name}"
}

output "waf_web_acl_arn" {
  description = "Read by bootstrap.sh: set on the app Gateway (changes on every apply)"
  value       = module.waf.web_acl_arn
}
