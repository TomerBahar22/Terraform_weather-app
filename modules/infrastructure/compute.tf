data "aws_caller_identity" "current" {}


# GitLab ec2 instance run outside the cluster
resource "aws_instance" "gitlab" {
  ami                    = var.gitlab_ami
  instance_type          = "t3.large"
  subnet_id              = aws_subnet.private[0].id
  vpc_security_group_ids = [aws_security_group.gitlab.id]
  iam_instance_profile   = var.gitlab_instance_profile_name
  monitoring             = true

  root_block_device {
    volume_size           = 50
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }

  tags = {
    Name = "${var.project_name}-gitlab"
    Role = "scm"
  }
}


# Jenkins controller run outside the cluster
resource "aws_instance" "jenkins" {
  ami                    = var.jenkins_ami
  instance_type          = "t3.medium"
  subnet_id              = aws_subnet.private[0].id
  vpc_security_group_ids = [aws_security_group.jenkins.id]
  iam_instance_profile   = var.jenkins_instance_profile_name
  monitoring             = true

  root_block_device {
    volume_size           = 50
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }

  tags = {
    Name = "${var.project_name}-jenkins"
    Role = "ci"
  }
}

# ECR

resource "aws_ecr_repository" "app" {
  name = var.ecr_repository_name

  # A commit SHA should mean exactly one image, forever.
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = {
    Name = var.ecr_repository_name
  }
}

# Untagged layers accumulate fastest -- every rebuilt image orphans the
# previous one's layers. Rules are evaluated in rulePriority order and the
# "any" rule must be last.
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
