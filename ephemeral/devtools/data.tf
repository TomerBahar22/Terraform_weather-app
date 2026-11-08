# Data volumes from the persistent stack (../../persistent), looked up by name.
# Outputs of ../network and ../eks come in as variables (terragrunt.hcl).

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
