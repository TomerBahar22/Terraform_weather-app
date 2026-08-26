output "vpc_id" {
  value = aws_vpc.main.id
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  value = aws_subnet.private[*].id
}

output "infra_alb_sg_id" {
  value = aws_security_group.infra_alb.id
}

output "gitlab_instance_id" {
  value = aws_instance.gitlab.id
}

output "jenkins_instance_id" {
  value = aws_instance.jenkins.id
}

output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "cluster_certificate_authority_data" {
  value = module.eks.cluster_certificate_authority_data
}

output "oidc_provider_arn" {
  description = "Needed when adding IRSA roles"
  value       = module.eks.oidc_provider_arn
}

output "node_security_group_id" {
  value = module.eks.node_security_group_id
}

output "node_asg_names" {
  description = "Attach to a target group so spot replacements register automatically"
  value       = module.eks.eks_managed_node_groups_autoscaling_group_names
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "node_asg_name" {
  value = module.eks.eks_managed_node_groups_autoscaling_group_names[0]
}
output "build_role_arn" {
  description = "Annotate the agent ServiceAccount with this"
  value       = aws_iam_role.build.arn
}