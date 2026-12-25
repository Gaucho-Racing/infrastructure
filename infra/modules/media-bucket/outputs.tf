output "bucket" {
  description = "S3 bucket name."
  value       = aws_s3_bucket.this.id
}

output "region" {
  description = "Region the bucket lives in."
  value       = aws_s3_bucket.this.region
}

output "access_key_id" {
  description = "Access key ID of the IAM user. Not secret."
  value       = aws_iam_access_key.this.id
}

output "secret_access_key_parameter" {
  description = "SSM parameter holding the IAM user's secret access key. An admin copies it into Vault."
  value       = aws_ssm_parameter.secret_access_key.name
}
