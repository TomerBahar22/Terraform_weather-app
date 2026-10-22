output "web_acl_arn" {
  description = "Web ACL ARN (changes on every apply)"
  value       = aws_wafv2_web_acl.this.arn
}

output "web_acl_name" {
  description = "Stable name, used by the app Ingress annotation wafv2-acl-name"
  value       = aws_wafv2_web_acl.this.name
}