# Every rule is a separate resource rather than an inline block. This is
# deliberate: inline ingress/egress blocks inside aws_security_group create
# dependency cycles the moment two groups reference each other, and they also
# fight with any rule added outside Terraform.

# ---------------------------------------------------------------------------
# Infra ALB
# ---------------------------------------------------------------------------

resource "aws_security_group" "infra_alb" {
  name        = "${var.project_name}-infra-alb-sg"
  description = "Infra ALB: admin access to GitLab and Jenkins"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-infra-alb-sg"
  }
}

# Port 80 is needed even though everything redirects to 443 -- the browser has
# to reach the redirect before it can follow it.
resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.infra_alb.id
  cidr_ipv4         = "${var.admin_ip}/32"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
  description       = "HTTP from admin IP (redirects to 443)"
}

resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  security_group_id = aws_security_group.infra_alb.id
  cidr_ipv4         = "${var.admin_ip}/32"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS from admin IP"
}

resource "aws_vpc_security_group_egress_rule" "alb_all" {
  security_group_id = aws_security_group.infra_alb.id
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "-1"
  description       = "To targets inside the VPC"
}

# ---------------------------------------------------------------------------
# GitLab
# ---------------------------------------------------------------------------

resource "aws_security_group" "gitlab" {
  name        = "${var.project_name}-gitlab-sg"
  description = "Self-hosted GitLab"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-gitlab-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "gitlab_from_alb" {
  security_group_id            = aws_security_group.gitlab.id
  referenced_security_group_id = aws_security_group.infra_alb.id
  from_port                    = 80
  to_port                      = 80
  ip_protocol                  = "tcp"
  description                  = "HTTP from infra ALB"
}

resource "aws_vpc_security_group_ingress_rule" "gitlab_from_jenkins" {
  security_group_id            = aws_security_group.gitlab.id
  referenced_security_group_id = aws_security_group.jenkins.id
  from_port                    = 80
  to_port                      = 80
  ip_protocol                  = "tcp"
  description                  = "Jenkins cloning repositories"
}

resource "aws_vpc_security_group_ingress_rule" "gitlab_from_nodes" {
  security_group_id            = aws_security_group.gitlab.id
  referenced_security_group_id = module.eks.node_security_group_id
  from_port                    = 80
  to_port                      = 80
  ip_protocol                  = "tcp"
  description                  = "Agent pods cloning repositories"
}

resource "aws_vpc_security_group_egress_rule" "gitlab_all" {
  security_group_id = aws_security_group.gitlab.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Package downloads via NAT"
}

# ---------------------------------------------------------------------------
# Jenkins controller
# ---------------------------------------------------------------------------

resource "aws_security_group" "jenkins" {
  name        = "${var.project_name}-jenkins-sg"
  description = "Jenkins controller"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-jenkins-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "jenkins_from_alb" {
  security_group_id            = aws_security_group.jenkins.id
  referenced_security_group_id = aws_security_group.infra_alb.id
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"
  description                  = "HTTP from infra ALB"
}

resource "aws_vpc_security_group_ingress_rule" "jenkins_from_gitlab" {
  security_group_id            = aws_security_group.jenkins.id
  referenced_security_group_id = aws_security_group.gitlab.id
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"
  description                  = "GitLab webhooks"
}

# Agent pods talk to the controller over two ports: 8080 for the initial
# handshake and artifact upload, 50000 for the JNLP channel. Missing either
# makes builds hang in the queue with no error.
resource "aws_vpc_security_group_ingress_rule" "jenkins_http_from_nodes" {
  security_group_id            = aws_security_group.jenkins.id
  referenced_security_group_id = module.eks.node_security_group_id
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"
  description                  = "Agent pods HTTP to controller"
}

resource "aws_vpc_security_group_ingress_rule" "jenkins_jnlp_from_nodes" {
  security_group_id            = aws_security_group.jenkins.id
  referenced_security_group_id = module.eks.node_security_group_id
  from_port                    = 50000
  to_port                      = 50000
  ip_protocol                  = "tcp"
  description                  = "Agent pods JNLP to controller"
}

resource "aws_vpc_security_group_egress_rule" "jenkins_all" {
  security_group_id = aws_security_group.jenkins.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "Plugin downloads and AWS API via NAT"
}

# ---------------------------------------------------------------------------
# Application ALB (NodePort targets)
# ---------------------------------------------------------------------------

resource "aws_security_group" "app_alb" {
  name        = "${var.project_name}-app-alb-sg"
  description = "Public ALB for the weather app"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-app-alb-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "app_alb_https" {
  security_group_id = aws_security_group.app_alb.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "Public HTTPS"
}

resource "aws_vpc_security_group_ingress_rule" "app_alb_http" {
  security_group_id = aws_security_group.app_alb.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
  description       = "Public HTTP (redirects to 443)"
}

resource "aws_vpc_security_group_egress_rule" "app_alb_all" {
  security_group_id = aws_security_group.app_alb.id
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "-1"
  description       = "To node group NodePort"
}

# ---------------------------------------------------------------------------
# Rules against EKS-managed security groups
# ---------------------------------------------------------------------------

resource "aws_vpc_security_group_ingress_rule" "cluster_from_jenkins" {
  security_group_id            = module.eks.cluster_security_group_id
  referenced_security_group_id = aws_security_group.jenkins.id
  from_port                    = 443
  to_port                      = 443
  ip_protocol                  = "tcp"
  description                  = "Jenkins controller to EKS API server"
}

resource "aws_vpc_security_group_ingress_rule" "nodes_from_app_alb" {
  security_group_id            = module.eks.node_security_group_id
  referenced_security_group_id = aws_security_group.app_alb.id
  from_port                    = var.app_node_port
  to_port                      = var.app_node_port
  ip_protocol                  = "tcp"
  description                  = "App ALB to NodePort"
}
