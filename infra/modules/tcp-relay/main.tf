# frps on an Elastic IP, for exposing raw TCP services on gr-foundry. The
# cluster has no public IP and the Cloudflare tunnel only carries HTTP, so the
# in-cluster frpc dials out to this box and public traffic on var.ports is
# relayed back down that connection.
#
# The frp token lives in SSM and is read on every boot, so it never appears in
# user data. An admin copies it into Vault for frpc.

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
  ssm_path     = "/tcp-relay/${var.name}"
  ssm_path_arn = "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:parameter${local.ssm_path}"
}

resource "random_password" "frp_token" {
  length  = 48
  special = false
}

resource "aws_ssm_parameter" "frp_token" {
  name        = "${local.ssm_path}/frp-token"
  description = "Token frpc authenticates to the ${var.name} relay with"
  type        = "SecureString"
  value       = random_password.frp_token.result
}

resource "aws_security_group" "this" {
  name        = var.name
  description = "frps relay ${var.name}"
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
  for_each = toset([for p in var.ports : tostring(p)])

  security_group_id = aws_security_group.this.id
  ip_protocol       = "tcp"
  from_port         = tonumber(each.value)
  to_port           = tonumber(each.value)
  cidr_ipv4         = "0.0.0.0/0"
  description       = "Relayed port ${each.value}"
}

# Open to the world because gr-foundry's egress IP is not stable. frps
# requires TLS and the token, and only lets clients bind var.ports.
resource "aws_vpc_security_group_ingress_rule" "frp_control" {
  security_group_id = aws_security_group.this.id
  ip_protocol       = "tcp"
  from_port         = var.frp_bind_port
  to_port           = var.frp_bind_port
  cidr_ipv4         = "0.0.0.0/0"
  description       = "frpc control connection from gr-foundry"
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
  name   = "read-relay-secrets"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.read_secrets.json
}

resource "aws_iam_instance_profile" "this" {
  name = var.name
  role = aws_iam_role.this.name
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
    region        = data.aws_region.current.region
    token_param   = aws_ssm_parameter.frp_token.name
    frp_version   = var.frp_version
    frp_sha256    = var.frp_sha256
    frp_bind_port = var.frp_bind_port
    ports         = var.ports
  })

  user_data_replace_on_change = true

  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name = var.name
    Role = "frps"
  }

  depends_on = [aws_iam_role_policy.read_secrets]
}

resource "aws_eip" "this" {
  domain = "vpc"

  tags = {
    Name = var.name
  }
}

resource "aws_eip_association" "this" {
  instance_id   = aws_instance.this.id
  allocation_id = aws_eip.this.id
}
