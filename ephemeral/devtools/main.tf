# Daily stack 3/3: GitLab and Jenkins on EC2 (in the data volumes' AZ), their ALB and the WAF

module "gitlab" {
  source = "../../modules/ec2-service"

  name        = "${var.project_name}-gitlab"
  description = "Self-hosted GitLab"
  role        = "scm"

  vpc_id                = var.vpc_id
  subnet_id             = var.data_subnet_id
  private_ip            = "10.0.17.18" # Argo CD and Jenkins reach GitLab by this IP
  ami                   = var.gitlab_ami
  instance_type         = "t3.large"
  instance_profile_name = var.gitlab_instance_profile_name

  data_volume_id = data.aws_ebs_volume.gitlab_data.id
  data_volume_az = data.aws_ebs_volume.gitlab_data.availability_zone
  data_path      = var.gitlab_data_path

  ingress_rules = {
    alb = {
      port                     = 80
      source_security_group_id = module.infra_alb.security_group_id
      description              = "HTTP from infra ALB"
    }
    jenkins = {
      port                     = 80
      source_security_group_id = module.jenkins.security_group_id
      description              = "Jenkins cloning repositories"
    }
    nodes = {
      port                     = 80
      source_security_group_id = var.node_security_group_id
      description              = "Agent pods cloning repositories"
    }
  }
  egress_description = "Package downloads via NAT"
}

module "jenkins" {
  source = "../../modules/ec2-service"

  name        = "${var.project_name}-jenkins"
  description = "Jenkins controller"
  role        = "ci"

  vpc_id                = var.vpc_id
  subnet_id             = var.data_subnet_id
  private_ip            = "10.0.19.125" # GitLab webhooks and agent pods reach Jenkins by this IP
  ami                   = var.jenkins_ami
  instance_type         = "t3.medium"
  instance_profile_name = var.jenkins_instance_profile_name

  data_volume_id = data.aws_ebs_volume.jenkins_data.id
  data_volume_az = data.aws_ebs_volume.jenkins_data.availability_zone
  data_path      = var.jenkins_data_path

  # Agent pods talk to the controller over two ports: 8080 for the initial
  # handshake and artifact upload, 50000 for the JNLP channel
  ingress_rules = {
    alb = {
      port                     = 8080
      source_security_group_id = module.infra_alb.security_group_id
      description              = "HTTP from infra ALB"
    }
    gitlab = {
      port                     = 8080
      source_security_group_id = module.gitlab.security_group_id
      description              = "GitLab webhooks"
    }
    nodes_http = {
      port                     = 8080
      source_security_group_id = var.node_security_group_id
      description              = "Agent pods HTTP to controller"
    }
    nodes_jnlp = {
      port                     = 50000
      source_security_group_id = var.node_security_group_id
      description              = "Agent pods JNLP to controller"
    }
  }
  egress_description = "Plugin downloads and AWS API via NAT"
}

# Infra ALB: HTTPS for GitLab and Jenkins, admin IP only
module "infra_alb" {
  source = "../../modules/infra-alb"

  project_name        = var.project_name
  vpc_id              = var.vpc_id
  vpc_cidr            = var.vpc_cidr
  public_subnet_ids   = var.public_subnet_ids
  acm_certificate_arn = var.acm_certificate_arn
  domain_name         = var.domain_name
  admin_ip            = local.my_ip # locals.tf
  gitlab_instance_id  = module.gitlab.instance_id
  jenkins_instance_id = module.jenkins.instance_id
}

# WAF: attached to the infra ALB here; bootstrap.sh puts the same ACL on the app ALB
module "waf" {
  source    = "../../modules/waf"
  name      = "${var.project_name}-waf"
  app_hosts = ["weather.${var.domain_name}", "stage.${var.domain_name}"]
  alb_arn   = module.infra_alb.alb_arn
}

# Jenkins controller -> EKS API server (private endpoint, 443). Lives here, not in
# ../eks, so the eks stack doesn't depend on this one.
resource "aws_vpc_security_group_ingress_rule" "jenkins_api" {
  security_group_id            = var.cluster_security_group_id
  referenced_security_group_id = module.jenkins.security_group_id
  from_port                    = 443
  to_port                      = 443
  ip_protocol                  = "tcp"
  description                  = "Jenkins controller to EKS API server"
}
