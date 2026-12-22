# Single-node ClickHouse on EC2, reached over TLS through an Elastic IP.
# Data lives on its own EBS volume that survives instance replacement and is
# snapshotted daily. Secrets (admin password, TLS key) live in SSM Parameter
# Store and are fetched on every boot, so they never appear in user data.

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
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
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
    values = ["al2023-ami-2023.*-arm64"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  tls_ports       = [8443, 9440]
  ssm_path        = "/clickhouse/${var.name}"
  ssm_path_arn    = "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:parameter${local.ssm_path}"
  data_volume_tag = { ClickHouseSnapshot = var.name }
}

resource "random_password" "admin" {
  length  = 40
  special = false
}

resource "aws_ssm_parameter" "admin_password" {
  name        = "${local.ssm_path}/admin-password"
  description = "Password of the ClickHouse ${var.admin_user} user on ${var.name}"
  type        = "SecureString"
  value       = random_password.admin.result
}

# TLS: a private CA per instance signs the server certificate. Clients pin the
# CA (the ca_certificate_pem output), which is public; the keys stay in state
# and SSM only.
resource "tls_private_key" "ca" {
  algorithm   = "ECDSA"
  ecdsa_curve = "P256"
}

resource "tls_self_signed_cert" "ca" {
  private_key_pem       = tls_private_key.ca.private_key_pem
  is_ca_certificate     = true
  validity_period_hours = 24 * 365 * 10
  allowed_uses          = ["cert_signing", "crl_signing"]

  subject {
    common_name  = "${var.name} ClickHouse CA"
    organization = "Gaucho Racing"
  }
}

resource "tls_private_key" "server" {
  algorithm   = "ECDSA"
  ecdsa_curve = "P256"
}

resource "tls_cert_request" "server" {
  private_key_pem = tls_private_key.server.private_key_pem
  dns_names       = var.tls_dns_names
  ip_addresses    = [aws_eip.this.public_ip]

  subject {
    common_name  = length(var.tls_dns_names) > 0 ? var.tls_dns_names[0] : aws_eip.this.public_ip
    organization = "Gaucho Racing"
  }
}

# Renewal happens on the first apply inside the early renewal window, and
# replaces the instance because the certificate is part of user data.
resource "tls_locally_signed_cert" "server" {
  cert_request_pem      = tls_cert_request.server.cert_request_pem
  ca_private_key_pem    = tls_private_key.ca.private_key_pem
  ca_cert_pem           = tls_self_signed_cert.ca.cert_pem
  validity_period_hours = 24 * 365 * 3
  early_renewal_hours   = 24 * 90
  allowed_uses          = ["digital_signature", "key_encipherment", "server_auth"]
}

resource "aws_ssm_parameter" "tls_key" {
  name        = "${local.ssm_path}/tls-key"
  description = "TLS private key of the ClickHouse server on ${var.name}"
  type        = "SecureString"
  value       = tls_private_key.server.private_key_pem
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

resource "aws_iam_role" "instance" {
  name               = "${var.name}-clickhouse"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.instance.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# SecureStrings use the AWS managed aws/ssm key, whose key policy already
# allows decryption through SSM for principals that can read the parameter.
data "aws_iam_policy_document" "read_secrets" {
  statement {
    actions   = ["ssm:GetParameter", "ssm:GetParameters"]
    resources = ["${local.ssm_path_arn}/*"]
  }
}

resource "aws_iam_role_policy" "read_secrets" {
  name   = "read-clickhouse-secrets"
  role   = aws_iam_role.instance.id
  policy = data.aws_iam_policy_document.read_secrets.json
}

resource "aws_iam_instance_profile" "instance" {
  name = "${var.name}-clickhouse"
  role = aws_iam_role.instance.name
}

resource "aws_security_group" "this" {
  name        = var.name
  description = "ClickHouse ${var.name}: TLS ports only"
  vpc_id      = var.vpc_id

  tags = {
    Name = var.name
  }
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.this.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
  description       = "Image pulls, SSM and package updates"
}

resource "aws_vpc_security_group_ingress_rule" "cidr" {
  for_each = {
    for pair in setproduct(var.allowed_cidr_blocks, local.tls_ports) :
    "${pair[0]}-${pair[1]}" => { cidr = pair[0], port = pair[1] }
  }
  security_group_id = aws_security_group.this.id
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
  cidr_ipv4         = strcontains(each.value.cidr, ":") ? null : each.value.cidr
  cidr_ipv6         = strcontains(each.value.cidr, ":") ? each.value.cidr : null
  description       = "ClickHouse TLS :${each.value.port}"
}

resource "aws_vpc_security_group_ingress_rule" "public" {
  for_each          = var.allow_public_access ? toset([for p in local.tls_ports : tostring(p)]) : toset([])
  security_group_id = aws_security_group.this.id
  ip_protocol       = "tcp"
  from_port         = tonumber(each.value)
  to_port           = tonumber(each.value)
  cidr_ipv4         = "0.0.0.0/0"
  description       = "ClickHouse TLS :${each.value} from anywhere"
}

resource "aws_vpc_security_group_ingress_rule" "sg" {
  for_each = {
    for pair in setproduct(var.allowed_security_group_ids, local.tls_ports) :
    "${pair[0]}-${pair[1]}" => { sg = pair[0], port = pair[1] }
  }
  security_group_id            = aws_security_group.this.id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
  referenced_security_group_id = each.value.sg
  description                  = "ClickHouse TLS :${each.value.port}"
}

resource "aws_ebs_volume" "data" {
  availability_zone = var.availability_zone
  size              = var.data_volume_size_gb
  type              = "gp3"
  encrypted         = true

  tags = merge(local.data_volume_tag, {
    Name = "${var.name}-data"
  })

  lifecycle {
    prevent_destroy = true
  }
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
  availability_zone      = var.availability_zone
  vpc_security_group_ids = [aws_security_group.this.id]
  iam_instance_profile   = aws_iam_instance_profile.instance.name

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = templatefile("${path.module}/user-data.sh.tftpl", {
    region             = data.aws_region.current.region
    ssm_path           = local.ssm_path
    data_volume_id     = replace(aws_ebs_volume.data.id, "-", "")
    clickhouse_version = var.clickhouse_version
    admin_user         = var.admin_user
    tls_cert_pem       = "${tls_locally_signed_cert.server.cert_pem}${tls_self_signed_cert.ca.cert_pem}"
  })

  # Config lives entirely in user data, so a change rebuilds the instance from
  # it; the data volume carries the database across.
  user_data_replace_on_change = true

  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name = var.name
    Role = "clickhouse"
  }
}

resource "aws_volume_attachment" "data" {
  device_name                    = "/dev/sdf"
  volume_id                      = aws_ebs_volume.data.id
  instance_id                    = aws_instance.this.id
  stop_instance_before_detaching = true
}

resource "aws_eip_association" "this" {
  allocation_id = aws_eip.this.id
  instance_id   = aws_instance.this.id
}

data "aws_iam_policy_document" "dlm_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["dlm.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "dlm" {
  name               = "${var.name}-clickhouse-dlm"
  assume_role_policy = data.aws_iam_policy_document.dlm_assume.json
}

resource "aws_iam_role_policy_attachment" "dlm" {
  role       = aws_iam_role.dlm.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AWSDataLifecycleManagerServiceRole"
}

# Crash-consistent snapshots are safe for ClickHouse: parts are immutable once
# written, and a part caught mid-write is detached on restore.
resource "aws_dlm_lifecycle_policy" "data" {
  description        = "Daily snapshots of ${var.name} ClickHouse data"
  execution_role_arn = aws_iam_role.dlm.arn
  state              = "ENABLED"

  policy_details {
    resource_types = ["VOLUME"]
    target_tags    = local.data_volume_tag

    schedule {
      name      = "daily"
      copy_tags = true

      create_rule {
        interval      = 24
        interval_unit = "HOURS"
        times         = ["10:00"]
      }

      retain_rule {
        count = var.snapshot_retention_days
      }
    }
  }
}
