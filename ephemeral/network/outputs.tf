# Read by ../eks and ../devtools (Terragrunt dependency): keep the names

output "vpc_id" {
  value = module.network.vpc_id
}

output "vpc_cidr" {
  value = module.network.vpc_cidr
}

output "public_subnet_ids" {
  value = module.network.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.network.private_subnet_ids
}

output "data_subnet_id" {
  description = "Private subnet in data_az: GitLab, Jenkins and the node group"
  value       = module.network.private_subnet_ids_by_az[var.data_az]
}
