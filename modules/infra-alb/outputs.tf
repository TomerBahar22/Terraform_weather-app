output "security_group_id" {
  description = "Allow this SG into the targets"
  value       = aws_security_group.this.id
}

output "alb_dns_name" {
  value = aws_lb.this.dns_name
}

output "alb_arn" {
  description = "Infra ALB ARN, for the WAF association"
  value       = aws_lb.this.arn
}