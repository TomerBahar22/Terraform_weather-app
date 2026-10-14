# Long-lived resources that must survive the daily destroy of the main stack.
# Apply once (and when changing these); never destroy.
terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "tomer-terraform-eks-tfstate"
    key          = "persistent/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Terraform = "true"
      Project   = "weather-app"
      Stack     = "persistent"
    }
  }
}
