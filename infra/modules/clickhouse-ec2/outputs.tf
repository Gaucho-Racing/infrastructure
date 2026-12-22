output "instance_id" {
  description = "EC2 instance ID. Open a shell with `aws ssm start-session --target <id>`."
  value       = aws_instance.this.id
}

output "public_ip" {
  description = "Elastic IP clients connect to. Stable across instance replacement."
  value       = aws_eip.this.public_ip
}

output "private_ip" {
  description = "Private IP inside the VPC."
  value       = aws_instance.this.private_ip
}

output "security_group_id" {
  description = "Security group of the instance."
  value       = aws_security_group.this.id
}

output "https_port" {
  description = "HTTPS interface port."
  value       = 8443
}

output "native_tls_port" {
  description = "Native protocol port over TLS."
  value       = 9440
}

output "admin_user" {
  description = "Admin user with access_management."
  value       = var.admin_user
}

output "admin_password_parameter" {
  description = "SSM SecureString holding the admin password. An admin copies it into Vault; it is never an output."
  value       = aws_ssm_parameter.admin_password.name
}

output "ca_certificate_pem" {
  description = "CA that signed the server certificate. Public; clients trust it to verify the server."
  value       = tls_self_signed_cert.ca.cert_pem
}
