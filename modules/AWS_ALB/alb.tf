resource "aws_lb" "infra" {
  name               = "${var.project_name}-infra-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [var.security_group_id]
  subnets            = var.public_subnet_ids

  # Defaults to true in most modules, which turns terraform destroy into a
  # manual console visit. This stack is torn down routinely.
  enable_deletion_protection = false

  tags = {
    Name = "${var.project_name}-infra-alb"
  }
}

# Target group gitlab
resource "aws_lb_target_group" "gitlab" {
  name        = "${var.project_name}-gitlab-tg"
  port        = 80
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "instance"

  health_check {
    path                = "/-/health"
    matcher             = "200,302"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 5
  }

  tags = {
    Name = "${var.project_name}-gitlab-tg"
  }
}

# Target group jenkins
resource "aws_lb_target_group" "jenkins" {
  name        = "${var.project_name}-jenkins-tg"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "instance"


  health_check {
    path                = "/login"
    matcher             = "200,403"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 5
  }

  tags = {
    Name = "${var.project_name}-jenkins-tg"
  }
}

resource "aws_lb_target_group_attachment" "gitlab" {
  target_group_arn = aws_lb_target_group.gitlab.arn
  target_id        = var.gitlab_instance_id
  port             = 80
}

resource "aws_lb_target_group_attachment" "jenkins" {
  target_group_arn = aws_lb_target_group.jenkins.arn
  target_id        = var.jenkins_instance_id
  port             = 8080
}


# Listeners

# http listener redirects to https. The redirect is handled by the ALB.
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.infra.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

# https listener give the actual traffic to the target groups.
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.infra.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.acm_certificate_arn

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "Not found"
      status_code  = "404"
    }
  }
}


# host name gitlab goes to the gitlab target group.
resource "aws_lb_listener_rule" "gitlab" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.gitlab.arn
  }

  condition {
    host_header {
      values = ["gitlab.${var.domain_name}"]
    }
  }
}

# host name jenkins goes to the jenkins target group.
resource "aws_lb_listener_rule" "jenkins" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 20

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.jenkins.arn
  }

  condition {
    host_header {
      values = ["jenkins.${var.domain_name}"]
    }
  }
}


# DNS
data "aws_route53_zone" "main" {
  name = var.domain_name
}

# Alias records, not CNAMEs: they resolve to the ALB's current addresses
#gitlab alias record
resource "aws_route53_record" "gitlab" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = "gitlab"
  type    = "A"

  alias {
    name                   = aws_lb.infra.dns_name
    zone_id                = aws_lb.infra.zone_id
    evaluate_target_health = false
  }
}
# jenkins alias record
resource "aws_route53_record" "jenkins" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = "jenkins"
  type    = "A"

  alias {
    name                   = aws_lb.infra.dns_name
    zone_id                = aws_lb.infra.zone_id
    evaluate_target_health = false
  }
}
