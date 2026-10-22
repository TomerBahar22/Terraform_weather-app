output "vpc_id" {
  value = aws_vpc.this.id
}

output "vpc_cidr" {
  value = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "In the order of var.azs"
  value       = [for az in var.azs : aws_subnet.public[az].id]
}

output "private_subnet_ids" {
  description = "In the order of var.azs"
  value       = [for az in var.azs : aws_subnet.private[az].id]
}

output "private_subnet_ids_by_az" {
  description = "Private subnet ID per AZ, e.g. [\"eu-north-1a\"]"
  value       = { for az, subnet in aws_subnet.private : az => subnet.id }
}
