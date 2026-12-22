variable "name" {
  description = "Name for the relay instance, security group, IAM role and SSM path."
  type        = string
}

variable "vpc_id" {
  description = "VPC to launch into."
  type        = string
}

variable "subnet_id" {
  description = "Public subnet to launch into. The instance is reached through its EIP."
  type        = string
}

variable "ports" {
  description = "Public TCP ports to relay. frpc may bind only these."
  type        = list(number)

  validation {
    condition     = length(var.ports) > 0
    error_message = "At least one port is required."
  }
}

variable "instance_type" {
  description = "EC2 instance type. frps only copies bytes, so the smallest ARM instance is enough."
  type        = string
  default     = "t4g.nano"
}

variable "frp_version" {
  description = "Pinned frp release. Keep in step with the frpc image tag."
  type        = string
  default     = "0.72.1"
}

variable "frp_sha256" {
  description = "SHA-256 of frp_<frp_version>_linux_arm64.tar.gz from the release's frp_sha256_checksums.txt."
  type        = string
  default     = "3e871c34999cc25a20078fe3ccd3e58c6bdd339abe7a07320c5431cb08f0ce2d"
}

variable "frp_bind_port" {
  description = "Port frpc connects to for its control connection."
  type        = number
  default     = 7000
}
