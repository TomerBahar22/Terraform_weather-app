# Several of these are read by bootstrap.sh / teardown.sh 

output "cluster_name" {
  description = "Pass to: aws eks update-kubeconfig --name"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "ecr_repository_url" {
  description = "Push target for the build pipeline"
  value       = data.aws_ecr_repository.app.repository_url
}

output "gitlab_url" {
  value = "https://gitlab.${var.domain_name}"
}

output "jenkins_url" {
  value = "https://jenkins.${var.domain_name}"
}

output "detected_admin_ip" {
  description = "IP currently allowed through the ALB and EKS endpoint"
  value       = local.my_ip
}

output "vpc_id" {
  value = module.network.vpc_id
}

output "region" {
  description = "Read by bootstrap.sh / teardown.sh"
  value       = var.region
}

output "domain_name" {
  description = "Read by bootstrap.sh / teardown.sh"
  value       = var.domain_name
}

output "waf_web_acl_arn" {
  description = "Read by bootstrap.sh: set on the app Gateway (changes on every apply)"
  value       = module.waf.web_acl_arn
}
