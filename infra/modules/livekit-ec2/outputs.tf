output "instance_id" {
  description = "EC2 instance ID, for Session Manager."
  value       = aws_instance.this.id
}

output "public_ip" {
  description = "Elastic IP the domain points at and media flows to."
  value       = aws_eip.this.public_ip
}

output "url" {
  description = "WebSocket URL clients and servers use."
  value       = "wss://${var.domain}"
}

output "api_key" {
  description = "LiveKit API key name. Not secret on its own; it pairs with the secret in api_secret_parameter."
  value       = random_string.api_key.result
}

output "api_secret_parameter" {
  description = "SSM parameter holding the LiveKit API secret. An admin copies it into Vault."
  value       = aws_ssm_parameter.api_secret.name
}
