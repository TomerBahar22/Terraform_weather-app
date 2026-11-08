# Daily stack 1/3: the VPC. Applied first, destroyed last.
module "network" {
  source = "../../modules/network"

  name            = var.vpc_name
  region          = var.region
  vpc_cidr        = var.vpc_cidr
  azs             = var.azs
  public_subnets  = var.public_subnets
  private_subnets = var.private_subnets
}
