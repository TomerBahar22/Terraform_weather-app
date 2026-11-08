# Everything this stack reads from other stacks

# The VPC (../network)
data "terraform_remote_state" "network" {
  backend = "s3"
  config = {
    bucket = "tomer-terraform-eks-tfstate"
    key    = "infra/network.tfstate"
    region = "eu-north-1"
  }
}

# The cluster's security groups (../eks)
data "terraform_remote_state" "eks" {
  backend = "s3"
  config = {
    bucket = "tomer-terraform-eks-tfstate"
    key    = "infra/eks.tfstate"
    region = "eu-north-1"
  }
}

# Data volumes from the persistent stack (../persistent), looked up by name
data "aws_ebs_volume" "gitlab_data" {
  most_recent = true

  filter {
    name   = "tag:Name"
    values = ["${var.project_name}-gitlab-data"]
  }
}

data "aws_ebs_volume" "jenkins_data" {
  most_recent = true

  filter {
    name   = "tag:Name"
    values = ["${var.project_name}-jenkins-data"]
  }
}

locals {
  network = data.terraform_remote_state.network.outputs
  eks     = data.terraform_remote_state.eks.outputs
}
