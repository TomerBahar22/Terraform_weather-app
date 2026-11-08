# Shared by every unit under ephemeral folder

remote_state {
  backend = "s3"
  generate = { # write to each unit as backend
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
  config = {
    bucket       = "tomer-terraform-eks-tfstate"
    key          = "ephemeral/${path_relative_to_include()}/terraform.tfstate" # one state per unit, named after its folder
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}

# AWS provider write to each unit as provider.tf
generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "aws" {
      region = var.region # variable passed to every unit by this root.hcl
      default_tags { # tags applied to every resource in the unit
        tags = {
          Terraform = "true"
          Project   = "weather-app"
        }
      }
    }
  EOF
}

# values every unit get a unit that doesn't declare one just ignores it
inputs = {
  region           = "eu-north-1"
  project_name     = "weather-app"
  eks_cluster_name = "project-eks-cluster"
}
