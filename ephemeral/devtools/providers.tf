# Provider versions only: the S3 backend and the AWS provider are generated
# by Terragrunt from ../root.hcl (backend.tf, provider.tf; gitignored)
terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.0"
    }
  }
}

