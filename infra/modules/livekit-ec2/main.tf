# A single LiveKit SFU on an Elastic IP, for real-time video from phones to
# the web. WebRTC media needs UDP and a public address, which gr-foundry and
# its Cloudflare tunnel cannot give it, so it runs here instead.
#
# Caddy terminates TLS for signaling with a Let's Encrypt certificate and
# proxies to LiveKit on localhost; media goes straight to the EIP over the
# muxed UDP port, or the ICE/TCP port when UDP is blocked. The API secret
# lives in SSM and is read on every boot, so it never appears in user data.
# An admin copies it into Vault for the services that mint tokens.

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

data "aws_ami" "al2023_arm64" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-kernel-*-arm64"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  ssm_path     = "/livekit/${var.name}"
  ssm_path_arn = "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:parameter${local.ssm_path}"

  public_ports = {
    "tcp-80"                  = { protocol = "tcp", port = 80, description = "ACME HTTP-01 and HTTPS redirect" }
    "tcp-443"                 = { protocol = "tcp", port = 443, description = "Signaling over TLS" }
    "tcp-${var.rtc_tcp_port}" = { protocol = "tcp", port = var.rtc_tcp_port, description = "ICE/TCP media fallback" }
    "udp-${var.rtc_udp_port}" = { protocol = "udp", port = var.rtc_udp_port, description = "ICE/UDP media" }
  }
}

resource "random_string" "api_key" {
  length  = 12
  special = false
  upper   = true
  lower   = false
}

resource "random_password" "api_secret" {
  length  = 48
  special = false
}

resource "aws_ssm_parameter" "api_secret" {
  name        = "${local.ssm_path}/api-secret"
  description = "LiveKit API secret for key ${random_string.api_key.result} on ${var.name}"
  type        = "SecureString"
  value       = random_password.api_secret.result
}

resource "aws_security_group" "this" {
  name        = var.name
  description = "LiveKit SFU ${var.name}"
  vpc_id      = var.vpc_id

  tags = {
    Name = var.name
  }
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.this.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "public" {
  for_each = local.public_ports

  security_group_id = aws_security_group.this.id
  ip_protocol       = each.value.protocol
  from_port         = each.value.port
  to_port           = each.value.port
  cidr_ipv4         = "0.0.0.0/0"
  description       = each.value.description
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = var.name
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "read_secrets" {
  statement {
    actions   = ["ssm:GetParameter"]
    resources = ["${local.ssm_path_arn}/*"]
  }
}

resource "aws_iam_role_policy" "read_secrets" {
  name   = "read-livekit-secrets"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.read_secrets.json
}

resource "aws_iam_instance_profile" "this" {
  name = var.name
  role = aws_iam_role.this.name
}

resource "aws_eip" "this" {
  domain = "vpc"

  tags = {
    Name = var.name
  }
}

resource "aws_instance" "this" {
  ami                    = data.aws_ami.al2023_arm64.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.this.id]
  iam_instance_profile   = aws_iam_instance_profile.this.name

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_size = 8
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = templatefile("${path.module}/user-data.sh.tftpl", {
    region          = data.aws_region.current.region
    domain          = var.domain
    node_ip         = aws_eip.this.public_ip
    api_key         = random_string.api_key.result
    secret_param    = aws_ssm_parameter.api_secret.name
    rtc_udp_port    = var.rtc_udp_port
    rtc_tcp_port    = var.rtc_tcp_port
    livekit_version = var.livekit_version
    livekit_sha256  = var.livekit_sha256
    caddy_version   = var.caddy_version
    caddy_sha512    = var.caddy_sha512
  })

  user_data_replace_on_change = true

  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name = var.name
    Role = "livekit"
  }

  depends_on = [aws_iam_role_policy.read_secrets]
}

resource "aws_eip_association" "this" {
  instance_id   = aws_instance.this.id
  allocation_id = aws_eip.this.id
}
