data "aws_caller_identity" "current" {}


# Long-lived resources from the persistent stack (../../persistent), looked up by name.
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


# GitLab ec2 instance run outside the cluster
resource "aws_instance" "gitlab" {
  ami                    = var.gitlab_ami
  instance_type          = "t3.large"
  subnet_id              = aws_subnet.private[0].id
  vpc_security_group_ids = [aws_security_group.gitlab.id]
  iam_instance_profile   = var.gitlab_instance_profile_name
  monitoring             = true
  private_ip             = "10.0.17.18"

  # Mounts the persistent data volume over the GitLab data directory at boot
  user_data = templatefile("${path.module}/mount_data.sh.tpl", {
    volume_id   = data.aws_ebs_volume.gitlab_data.id
    mount_point = var.gitlab_data_path
  })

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

  lifecycle {
    ignore_changes = [ami]

    precondition {
      condition     = data.aws_ebs_volume.gitlab_data.availability_zone == aws_subnet.private[0].availability_zone
      error_message = "The GitLab data volume must be in the same AZ as the first private subnet."
    }
  }


  tags = {
    Name = "${var.project_name}-gitlab"
    Role = "scm"
  }
}

# Stopping the instance first unmounts the volume cleanly before it is detached on destroy.
resource "aws_volume_attachment" "gitlab_data" {
  device_name                    = "/dev/sdf"
  volume_id                      = data.aws_ebs_volume.gitlab_data.id
  instance_id                    = aws_instance.gitlab.id
  stop_instance_before_detaching = true
}



# Jenkins controller run outside the cluster
resource "aws_instance" "jenkins" {
  ami                    = var.jenkins_ami
  instance_type          = "t3.medium"
  subnet_id              = aws_subnet.private[0].id
  private_ip             = "10.0.19.125"
  vpc_security_group_ids = [aws_security_group.jenkins.id]
  iam_instance_profile   = var.jenkins_instance_profile_name
  monitoring             = true

  # Mounts the persistent data volume over JENKINS_HOME at boot
  user_data = templatefile("${path.module}/mount_data.sh.tpl", {
    volume_id   = data.aws_ebs_volume.jenkins_data.id
    mount_point = var.jenkins_data_path
  })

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

  lifecycle {
    ignore_changes = [ami]

    precondition {
      condition     = data.aws_ebs_volume.jenkins_data.availability_zone == aws_subnet.private[0].availability_zone
      error_message = "The Jenkins data volume must be in the same AZ as the first private subnet."
    }
  }

  tags = {
    Name = "${var.project_name}-jenkins"
    Role = "ci"
  }
}

resource "aws_volume_attachment" "jenkins_data" {
  device_name                    = "/dev/sdf"
  volume_id                      = data.aws_ebs_volume.jenkins_data.id
  instance_id                    = aws_instance.jenkins.id
  stop_instance_before_detaching = true
}

# ECR

# Owned by the persistent stack, so the daily destroy never touches it.
data "aws_ecr_repository" "app" {
  name = var.ecr_repository_name
}

# Forget the repository and its policy from this stack's state without deleting them.
removed {
  from = aws_ecr_repository.app

  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_ecr_lifecycle_policy.app

  lifecycle {
    destroy = false
  }
}
