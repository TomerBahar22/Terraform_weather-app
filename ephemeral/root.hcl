# Shared by every unit under ephemeral/

remote_state {
  backend = "s3"
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
  config = {
    bucket       = "tomer-terraform-eks-tfstate"
    key          = "ephemeral/${path_relative_to_include()}/terraform.tfstate" # e.g. ephemeral/eks/terraform.tfstate
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "aws" {
      region = var.region
      default_tags {
        tags = {
          Terraform = "true"
          Project   = "weather-app"
        }
      }
    }
  EOF
}

# Passed to every unit; a unit that doesn't declare one just ignores it
inputs = {
  region           = "eu-north-1"
  project_name     = "weather-app"
  eks_cluster_name = "project-eks-cluster"
}
