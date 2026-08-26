resource "aws_lb" "infra" {
  name               = "${var.project_name}-infra-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [var.security_group_id]
  subnets            = var.public_subnet_ids

  enable_deletion_protection = false

  tags = {
    Name = "${var.project_name}-infra-alb"
  }
}

# ---------------------------------------------------------------------------
# Target groups
# ---------------------------------------------------------------------------
# port is the port ON THE INSTANCE, not the listener port.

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

# NodePorts are cluster-wide unique, so each environment needs its own port
# and therefore its own target group.
resource "aws_lb_target_group" "product" {
  name                 = "${var.project_name}-product-tg"
  port                 = var.product_node_port
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "instance"
  deregistration_delay = 30

  health_check {
    path                = var.app_health_check_path
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = { Name = "${var.project_name}-product-tg" }
}

resource "aws_lb_target_group" "stage" {
  name                 = "${var.project_name}-stage-tg"
  port                 = var.stage_node_port
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  target_type          = "instance"
  deregistration_delay = 30

  health_check {
    path                = var.app_health_check_path
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = { Name = "${var.project_name}-stage-tg" }
}

# ---------------------------------------------------------------------------
# Target registration
# ---------------------------------------------------------------------------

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

# Attach the ASG, not instances: a reclaimed spot node's replacement then
# registers itself. Otherwise traffic stops the first time a node cycles.
resource "aws_autoscaling_attachment" "product" {
  autoscaling_group_name = var.node_asg_name
  lb_target_group_arn    = aws_lb_target_group.product.arn
}

resource "aws_autoscaling_attachment" "stage" {
  autoscaling_group_name = var.node_asg_name
  lb_target_group_arn    = aws_lb_target_group.stage.arn
}

# ---------------------------------------------------------------------------
# Listeners
# ---------------------------------------------------------------------------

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

# The default 404 is what protects the restricted hosts: a request matching no
# rule never reaches a backend.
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

# ---------------------------------------------------------------------------
# Routing
# ---------------------------------------------------------------------------

# Production is the only genuinely public host.
resource "aws_lb_listener_rule" "product" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 100

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.product.arn
  }

  condition {
    host_header {
      values = ["${var.product_subdomain}.${var.domain_name}"]
    }
  }
}

# Everything below is gated at layer 7 rather than by the security group,
# because one ALB has one security group and production needs it open.
# Two condition blocks are ANDed: hostname AND source address must both match.
# Anything else falls through to the 404 default.
#
# source_ip reads the connection's real source address, not X-Forwarded-For,
# so it cannot be spoofed with a header.
resource "aws_lb_listener_rule" "stage" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 110

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.stage.arn
  }

  condition {
    host_header {
      values = ["${var.stage_subdomain}.${var.domain_name}"]
    }
  }

  condition {
    source_ip {
      values = ["${var.admin_ip}/32"]
    }
  }
}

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

# ---------------------------------------------------------------------------
# DNS
# ---------------------------------------------------------------------------
# The zone is read, not managed -- destroy must never touch the domain itself.

data "aws_route53_zone" "main" {
  name = var.domain_name
}

# Alias records, not CNAMEs: they resolve to the ALB's current addresses
# automatically and cost nothing to query. All four point at the same ALB;
# the host header decides the backend.

resource "aws_route53_record" "product" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = var.product_subdomain
  type    = "A"

  alias {
    name                   = aws_lb.infra.dns_name
    zone_id                = aws_lb.infra.zone_id
    evaluate_target_health = true
  }
}

resource "aws_route53_record" "stage" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = var.stage_subdomain
  type    = "A"

  alias {
    name                   = aws_lb.infra.dns_name
    zone_id                = aws_lb.infra.zone_id
    evaluate_target_health = true
  }
}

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