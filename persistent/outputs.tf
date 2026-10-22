output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "gitlab_data_volume_id" {
  value = aws_ebs_volume.gitlab_data.id
}

output "jenkins_data_volume_id" {
  value = aws_ebs_volume.jenkins_data.id
}

output "mongo_data_volume_id" {
  value = aws_ebs_volume.mongo_data.id
}

output "pg_backup_bucket" {
  value = aws_s3_bucket.pg_backups.bucket
}
