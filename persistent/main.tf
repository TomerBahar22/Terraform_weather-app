# ECR

# App images; tags can't be overwritten, every push is scanned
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

# Attached by ../ephemeral/devtools to whichever GitLab/Jenkins instance exists today.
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

# MongoDB data: a static PersistentVolume in the cluster points at this volume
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


# Postgres backups (CloudNativePG + Barman Cloud plugin)

# Bucket names are global across all of AWS, so the account ID keeps it unique.
data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "pg_backups" {
  bucket = "${var.project_name}-pg-backups-${data.aws_caller_identity.current.account_id}"

  tags = {
    Name = "${var.project_name}-pg-backups"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "pg_backups" {
  bucket = aws_s3_bucket.pg_backups.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

#trivy:ignore:AVD-AWS-0132 SSE-S3 on purpose: free, no KMS key or request cost for the daily backups
resource "aws_s3_bucket_server_side_encryption_configuration" "pg_backups" {
  bucket = aws_s3_bucket.pg_backups.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256" # SSE-S3: free, no extra KMS permissions needed
    }
  }
}

# Each day's cluster writes to its own folder (weather-pg-YYYYMMDD). Old folders
# have no cluster left to clean them, so S3 expires them.
resource "aws_s3_bucket_lifecycle_configuration" "pg_backups" {
  bucket = aws_s3_bucket.pg_backups.id

  rule {
    id     = "expire-old-backups"
    status = "Enabled"

    filter {} # whole bucket

    expiration {
      days = 7
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1 # large backups upload in parts; drop half-finished ones
    }
  }
}

# Cosign image signing key (KMS). The private key never leaves KMS.
resource "aws_kms_key" "cosign" {
  description              = "${var.project_name} cosign image signing"
  key_usage                = "SIGN_VERIFY"
  customer_master_key_spec = "ECC_NIST_P256"
  deletion_window_in_days  = 30

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "cosign" {
  name          = "alias/${var.project_name}-cosign"
  target_key_id = aws_kms_key.cosign.key_id
}

# Vault

# KMS key Vault uses to auto-unseal (it encrypts Vault's root key)
resource "aws_kms_key" "vault_unseal" {
  description              = "${var.project_name} Vault auto-unseal"
  key_usage                = "ENCRYPT_DECRYPT"
  customer_master_key_spec = "SYMMETRIC_DEFAULT"
  enable_key_rotation      = true # yearly
  deletion_window_in_days  = 30

  tags = {
    Name = "${var.project_name}-vault-unseal"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "vault_unseal" {
  name          = "alias/${var.project_name}-vault-unseal"
  target_key_id = aws_kms_key.vault_unseal.key_id
}

# Raft snapshots: teardown uploads latest.snap daily; S3 versions keep the history
resource "aws_s3_bucket" "vault_snapshots" {
  bucket = "${var.project_name}-vault-snapshots-${data.aws_caller_identity.current.account_id}"

  tags = {
    Name = "${var.project_name}-vault-snapshots"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "vault_snapshots" {
  bucket = aws_s3_bucket.vault_snapshots.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "vault_snapshots" {
  bucket = aws_s3_bucket.vault_snapshots.id

  versioning_configuration {
    status = "Enabled"
  }
}

#trivy:ignore:AVD-AWS-0132 SSE-S3 on purpose snapshots are already encrypted by Vault's barrier
resource "aws_s3_bucket_server_side_encryption_configuration" "vault_snapshots" {
  bucket = aws_s3_bucket.vault_snapshots.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# latest.snap is overwritten daily: keep the newest vault_snapshot_versions old versions
resource "aws_s3_bucket_lifecycle_configuration" "vault_snapshots" {
  bucket = aws_s3_bucket.vault_snapshots.id

  rule {
    id     = "keep-recent-snapshots"
    status = "Enabled"

    filter {
      prefix = "" # whole bucket
    }

    noncurrent_version_expiration {
      noncurrent_days           = 1
      newer_noncurrent_versions = var.vault_snapshot_versions
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }

  depends_on = [aws_s3_bucket_versioning.vault_snapshots] # noncurrent rules need versioning on
}