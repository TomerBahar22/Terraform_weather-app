# ECR
import {
  to = aws_ecr_repository.app
  id = var.ecr_repository_name
}

resource "aws_ecr_repository" "app" {
  name = var.ecr_repository_name

  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = {
    Name = var.ecr_repository_name
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images after 1 day"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 1
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep only the 20 most recent images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 20
        }
        action = { type = "expire" }
      }
    ]
  })
}


# Data volumes

# Attached by the main stack to whichever GitLab/Jenkins instance exists today.
# The instance's user data formats a volume on first use (copying the data
# already on the AMI) and mounts it before the containers start.
resource "aws_ebs_volume" "gitlab_data" {
  availability_zone = var.data_az
  size              = var.gitlab_data_size
  type              = "gp3"
  encrypted         = true

  tags = {
    Name = "${var.project_name}-gitlab-data"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_ebs_volume" "jenkins_data" {
  availability_zone = var.data_az
  size              = var.jenkins_data_size
  type              = "gp3"
  encrypted         = true

  tags = {
    Name = "${var.project_name}-jenkins-data"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_ebs_volume" "mongo_data" {
  availability_zone = var.data_az
  size              = var.mongo_data_size
  type              = "gp3"
  encrypted         = true

  tags = {
    Name = "${var.project_name}-mongo-data"
  }

  lifecycle {
    prevent_destroy = true
  }
}
