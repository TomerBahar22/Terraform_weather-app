# A service on its own EC2 instance (GitLab, Jenkins): security group, the
# instance, and its persistent data volume from the persistent stack.
# The data volume is attached after boot; mount_data.sh.tpl waits for it and
# mounts it over data_path before the containers start.

data "aws_subnet" "this" {
  id = var.subnet_id
}


# Security group

resource "aws_security_group" "this" {
  name        = "${var.name}-sg"
  description = var.description
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name}-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = var.ingress_rules

  security_group_id            = aws_security_group.this.id
  referenced_security_group_id = each.value.source_security_group_id
  from_port                    = each.value.port
  to_port                      = each.value.port
  ip_protocol                  = "tcp"
  description                  = each.value.description
}

#trivy:ignore:AVD-AWS-0104 GitLab/Jenkins need outbound internet (packages, plugins, AWS APIs) via the NAT
resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.this.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = var.egress_description
}


# Instance

resource "aws_instance" "this" {
  ami                    = var.ami
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  private_ip             = var.private_ip
  vpc_security_group_ids = [aws_security_group.this.id]
  iam_instance_profile   = var.instance_profile_name
  monitoring             = true

  user_data = templatefile("${path.module}/mount_data.sh.tpl", {
    volume_id   = var.data_volume_id
    mount_point = var.data_path
  })

  root_block_device {
    volume_size           = var.root_volume_size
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
      condition     = var.data_volume_az == data.aws_subnet.this.availability_zone
      error_message = "The data volume (${var.data_volume_az}) must be in the same AZ as the subnet (${data.aws_subnet.this.availability_zone})."
    }
  }

  tags = {
    Name = var.name
    Role = var.role
  }
}

# Stopping the instance first unmounts the volume cleanly before it is
# detached on destroy.
resource "aws_volume_attachment" "data" {
  device_name                    = "/dev/sdf"
  volume_id                      = var.data_volume_id
  instance_id                    = aws_instance.this.id
  stop_instance_before_detaching = true
}
