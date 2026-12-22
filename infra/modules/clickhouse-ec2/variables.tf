variable "name" {
  description = "Name for the instance and everything it owns: tags, the security group, IAM role, SSM parameter path and snapshot policy."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,40}$", var.name))
    error_message = "name must be lowercase letters, digits and dashes, starting with a letter."
  }
}

variable "vpc_id" {
  description = "VPC the instance lives in."
  type        = string
}

variable "subnet_id" {
  description = "Public subnet to launch into. The instance is reached through its Elastic IP."
  type        = string
}

variable "availability_zone" {
  description = "AZ of subnet_id. The data volume is created here, and EBS volumes cannot move between AZs."
  type        = string
}

variable "instance_type" {
  description = "Graviton (arm64) instance type. ClickHouse wants RAM more than CPU; t4g.medium (2 vCPU, 4 GiB) suits staging, use an r8g for sustained production load."
  type        = string
  default     = "t4g.medium"

  validation {
    condition     = can(regex("^[a-z][0-9]+g[a-z]*\\.", var.instance_type))
    error_message = "instance_type must be a Graviton (arm64) type; the AMI is arm64."
  }
}

variable "data_volume_size_gb" {
  description = "Size of the gp3 data volume. It can be grown in place."
  type        = number
  default     = 50
}

variable "clickhouse_version" {
  description = "Exact clickhouse/clickhouse-server image tag. Pin a full version so a replaced instance runs the same build; changing it replaces the instance."
  type        = string
  default     = "26.8.72.6-alpine"
}

variable "admin_user" {
  description = "Admin user with access_management, used to create every other user and grant from SQL."
  type        = string
  default     = "admin"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]*$", var.admin_user)) && var.admin_user != "default"
    error_message = "admin_user must be a lowercase identifier other than \"default\"."
  }
}

variable "allowed_cidr_blocks" {
  description = "CIDR blocks allowed to reach the TLS ports (8443 HTTPS, 9440 native). Use allow_public_access to open them to everyone."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.allowed_cidr_blocks : can(cidrhost(c, 0)) && !contains(["0.0.0.0/0", "::/0"], c)])
    error_message = "allowed_cidr_blocks must be valid CIDRs; set allow_public_access instead of listing 0.0.0.0/0 or ::/0."
  }
}

variable "allow_public_access" {
  description = "Open the TLS ports to the whole internet, leaving TLS and the password as the only gate. For clients without a stable IP."
  type        = bool
  default     = false
}

variable "allowed_security_group_ids" {
  description = "Security groups allowed to reach the TLS ports from inside the VPC."
  type        = list(string)
  default     = []
}

variable "tls_dns_names" {
  description = "DNS names clients use to connect. They go in the server certificate next to the Elastic IP."
  type        = list(string)
  default     = []
}

variable "snapshot_retention_days" {
  description = "Daily snapshots of the data volume to keep."
  type        = number
  default     = 7

  validation {
    condition     = var.snapshot_retention_days >= 1 && var.snapshot_retention_days <= 1000
    error_message = "snapshot_retention_days must be between 1 and 1000."
  }
}
