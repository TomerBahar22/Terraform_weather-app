output "cluster_name" {
  description = "Pass to: aws eks update-kubeconfig --name"
  value       = module.infrastructure.cluster_name
}

output "cluster_endpoint" {
  value = module.infrastructure.cluster_endpoint
}

output "ecr_repository_url" {
  description = "Push target for the build pipeline"
  value       = module.infrastructure.ecr_repository_url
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
  description = "VPC ID"
  value       = module.infrastructure.vpc_id
}

output "region" {
  description = "Read by bringup.sh / teardown.sh"
  value       = var.region
}

output "domain_name" {
  description = "Read by bringup.sh / teardown.sh"
  value       = var.domain_name
}
