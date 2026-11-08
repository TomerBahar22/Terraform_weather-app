# Infra ALB for the admin tools on EC2 (GitLab, Jenkins). Only the admin IP
# gets through (listener rule source_ip); everything else hits the 404 default.
# The weather app does NOT use this ALB: its ALB comes from the Gateway (LB Controller).


# Security group

resource "aws_security_group" "this" {
  name        = "${var.project_name}-infra-alb-sg"
  description = "Infra ALB: admin access to GitLab and Jenkins"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.project_name}-infra-alb-sg"
  }
}

# Port 80 is needed even though everything redirects to 443 -- the browser has
# to reach the redirect before it can follow it.
resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.this.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
  description       = "Public HTTP (redirects to 443)"
}

resource "aws_vpc_security_group_ingress_rule" "https" {
  security_group_id = aws_security_group.this.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "Public HTTPS; admin hosts gated by listener source_ip"
}

resource "aws_vpc_security_group_egress_rule" "to_vpc" {
  security_group_id = aws_security_group.this.id
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "-1"
  description       = "To targets inside the VPC"
}


# Load balancer

#trivy:ignore:AVD-AWS-0053 public by design: admin hosts gated by listener source_ip, everything else gets the 404 default
resource "aws_lb" "this" {
  name               = "${var.project_name}-infra-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.this.id]
  subnets            = var.public_subnet_ids

  enable_deletion_protection = false
  drop_invalid_header_fields = true # strip malformed headers before they reach GitLab/Jenkins

  tags = {
    Name = "${var.project_name}-infra-alb"
  }
}


# Target groups

# GitLab and Jenkins run outside the cluster, so they are registered by instance ID.
resource "aws_lb_target_group" "gitlab" {
  name        = "${var.project_name}-gitlab-tg"
  port        = 80
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "instance"

  # Not /-/health: GitLab answers 404 there to IPs outside its monitoring
  # allow-list, which includes the ALB.
  health_check {
    path                = "/users/sign_in"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 5
  }

  tags = { Name = "${var.project_name}-gitlab-tg" }
}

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

  tags = { Name = "${var.project_name}-jenkins-tg" }
}


# Target registration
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
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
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

# The default 404 is what protects the restricted hosts: a request matching no
# rule never reaches a backend.
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.this.arn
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


# Routing — admin hosts gated by source_ip; unmatched requests hit the 404 default.
resource "aws_lb_listener_rule" "gitlab" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 200

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.gitlab.arn
  }

  condition {
    host_header {
      values = ["gitlab.${var.domain_name}"]
    }
  }

  condition {
    source_ip {
      values = ["${var.admin_ip}/32"]
    }
  }
}

resource "aws_lb_listener_rule" "jenkins" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 300

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.jenkins.arn
  }

  condition {
    host_header {
      values = ["jenkins.${var.domain_name}"]
    }
  }

  condition {
    source_ip {
      values = ["${var.admin_ip}/32"]
    }
  }
}

# DNS

# The zone is read, not managed -- destroy must never touch the domain itself.
data "aws_route53_zone" "main" {
  name = var.domain_name
}

resource "aws_route53_record" "gitlab" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = "gitlab"
  type    = "A"

  alias {
    name                   = aws_lb.this.dns_name
    zone_id                = aws_lb.this.zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "jenkins" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = "jenkins"
  type    = "A"

  alias {
    name                   = aws_lb.this.dns_name
    zone_id                = aws_lb.this.zone_id
    evaluate_target_health = false
  }
}
