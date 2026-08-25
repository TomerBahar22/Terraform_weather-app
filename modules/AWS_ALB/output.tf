output "alb_arn" {
  value = aws_lb.infra.arn
}

output "alb_dns_name" {
  value = aws_lb.infra.dns_name
}

output "alb_zone_id" {
  value = aws_lb.infra.zone_id
}

output "gitlab_target_group_arn" {
  value = aws_lb_target_group.gitlab.arn
}

output "jenkins_target_group_arn" {
  value = aws_lb_target_group.jenkins.arn
}

