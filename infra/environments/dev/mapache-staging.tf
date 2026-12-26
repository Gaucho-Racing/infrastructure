# Mapache v4 staging data stores that run in AWS. Postgres stays on
# gr-foundry next to the services; ClickHouse runs here.
#
# A public-only VPC: the instance has an Elastic IP and needs no NAT gateway.
# gr-foundry has no static egress IP, so ClickHouse is open to the internet
# on its TLS ports only, gated by TLS and the admin password. Its data volume
# has no backups yet.

locals {
  mapache_staging_az = "us-west-2a"
}

resource "aws_vpc" "mapache_staging" {
  cidr_block           = "10.20.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "mapache-staging"
  }
}

resource "aws_internet_gateway" "mapache_staging" {
  vpc_id = aws_vpc.mapache_staging.id

  tags = {
    Name = "mapache-staging"
  }
}

resource "aws_subnet" "mapache_staging_public" {
  vpc_id            = aws_vpc.mapache_staging.id
  cidr_block        = "10.20.0.0/24"
  availability_zone = local.mapache_staging_az

  tags = {
    Name = "mapache-staging-public-${local.mapache_staging_az}"
  }
}

resource "aws_route_table" "mapache_staging_public" {
  vpc_id = aws_vpc.mapache_staging.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.mapache_staging.id
  }

  tags = {
    Name = "mapache-staging-public"
  }
}

resource "aws_route_table_association" "mapache_staging_public" {
  subnet_id      = aws_subnet.mapache_staging_public.id
  route_table_id = aws_route_table.mapache_staging_public.id
}

# The default security group allows all traffic between its members; strip it
# so nothing can be launched into it by accident with open rules.
resource "aws_default_security_group" "mapache_staging" {
  vpc_id = aws_vpc.mapache_staging.id
}

module "mapache_staging_clickhouse" {
  source = "../../modules/clickhouse-ec2"

  name                = "mapache-staging-clickhouse"
  vpc_id              = aws_vpc.mapache_staging.id
  subnet_id           = aws_subnet.mapache_staging_public.id
  availability_zone   = local.mapache_staging_az
  instance_type       = "t4g.medium"
  data_volume_size_gb = 50
  allow_public_access = true

  depends_on = [aws_route_table_association.mapache_staging_public]
}

# Public MQTT. EMQX runs on gr-foundry, so devices reach it through an frp
# relay here; EMQX terminates TLS with a Let's Encrypt certificate.
module "mapache_staging_mqtt_relay" {
  source = "../../modules/tcp-relay"

  name      = "mapache-staging-mqtt-relay"
  vpc_id    = aws_vpc.mapache_staging.id
  subnet_id = aws_subnet.mapache_staging_public.id
  ports     = [8883]

  depends_on = [aws_route_table_association.mapache_staging_public]
}

data "cloudflare_zone" "mapache_staging" {
  filter = {
    name = "mapache-staging.racing"
  }
}

resource "cloudflare_dns_record" "mapache_staging_mqtt" {
  zone_id = data.cloudflare_zone.mapache_staging.zone_id
  name    = "mqtt.mapache-staging.racing"
  type    = "A"
  content = module.mapache_staging_mqtt_relay.public_ip
  ttl     = 300
  proxied = false
  comment = "frp relay for Mapache staging MQTT (terraform: infra/environments/dev)"
}

module "mapache_video_staging" {
  source = "../../modules/media-bucket"

  bucket       = "mapache-video-staging"
  iam_user     = "mapache-video-staging"
  cors_origins = ["https://mapache-staging.racing", "http://localhost:10310", "http://localhost:5173"]
}

# Real-time video. Phones publish to LiveKit here and the web app subscribes;
# media needs UDP and a public address, which gr-foundry cannot give it.
module "mapache_staging_livekit" {
  source = "../../modules/livekit-ec2"

  name      = "mapache-staging-livekit"
  domain    = "live.mapache-staging.racing"
  vpc_id    = aws_vpc.mapache_staging.id
  subnet_id = aws_subnet.mapache_staging_public.id

  depends_on = [aws_route_table_association.mapache_staging_public]
}

resource "cloudflare_dns_record" "mapache_staging_live" {
  zone_id = data.cloudflare_zone.mapache_staging.zone_id
  name    = "live.mapache-staging.racing"
  type    = "A"
  content = module.mapache_staging_livekit.public_ip
  ttl     = 300
  proxied = false
  comment = "LiveKit for Mapache staging video (terraform: infra/environments/dev)"
}
