# Read by ../devtools (terraform_remote_state) and by bootstrap.sh / teardown.sh

output "cluster_name" {
  description = "Pass to: aws eks update-kubeconfig --name"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "node_security_group_id" {
  value = module.eks.node_security_group_id
}

output "cluster_security_group_id" {
  value = module.eks.cluster_security_group_id
}

output "ecr_repository_url" {
  description = "Push target for the build pipeline"
  value       = data.aws_ecr_repository.app.repository_url
}

output "detected_admin_ip" {
  description = "IP currently allowed to reach the EKS endpoint"
  value       = local.my_ip
}

output "region" {
  value = var.region
}

output "domain_name" {
  value = var.domain_name
}
