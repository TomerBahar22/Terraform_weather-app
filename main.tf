module "infrastructure" {
  source = "./modules/infrastructure"

  region                = var.region
  project_name          = var.project_name
  vpc_name              = var.vpc_name
  vpc_cidr              = var.vpc_cidr
  azs                   = var.azs
  public_subnets        = var.public_subnets
  private_subnets       = var.private_subnets
  eks_cluster_name      = var.eks_cluster_name
  kubernetes_version    = var.kubernetes_version
  node_instance_types   = var.node_instance_types
  gitlab_ami            = var.gitlab_ami
  jenkins_ami           = var.jenkins_ami
  instance_profile_name = var.instance_profile_name
  ecr_repository_name   = var.ecr_repository_name
  admin_ip              = local.my_ip
  app_node_port         = var.app_node_port
}

module "aws_alb" {
  source     = "./modules/AWS_ALB"
  depends_on = [module.infrastructure]

  project_name        = var.project_name
  vpc_id              = module.infrastructure.vpc_id
  public_subnet_ids   = module.infrastructure.public_subnet_ids
  security_group_id   = module.infrastructure.infra_alb_sg_id
  acm_certificate_arn = var.acm_certificate_arn
  domain_name         = var.domain_name
  gitlab_instance_id  = module.infrastructure.gitlab_instance_id
  jenkins_instance_id = module.infrastructure.jenkins_instance_id

  admin_ip              = local.my_ip
  node_asg_names        = module.infrastructure.node_asg_names
  app_subdomain         = var.app_subdomain
  app_node_port         = var.app_node_port
  app_health_check_path = var.app_health_check_path
  node_asg_name         = module.infrastructure.node_asg_name
}
