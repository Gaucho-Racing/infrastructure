output "instance_id" {
  description = "EC2 instance ID, for Session Manager."
  value       = aws_instance.this.id
}

output "public_ip" {
  description = "Elastic IP clients and frpc connect to."
  value       = aws_eip.this.public_ip
}

output "frp_token_parameter" {
  description = "SSM parameter holding the frp token. An admin copies it into Vault."
  value       = aws_ssm_parameter.frp_token.name
}
