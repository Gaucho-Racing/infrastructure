output "depot_dev_access_key_id" {
  description = "Access key ID for the depot-dev IAM user. Pairs with depot_dev_secret_access_key in Depot's .env (S3_ACCESS_KEY_ID)."
  value       = aws_iam_access_key.depot_dev.id
}

output "depot_dev_secret_access_key" {
  description = "Secret access key for the depot-dev IAM user. Read with `terraform output -raw depot_dev_secret_access_key` → Depot .env (S3_SECRET_ACCESS_KEY)."
  value       = aws_iam_access_key.depot_dev.secret
  sensitive   = true
}

output "depot_dev_use1_bucket" {
  description = "S3 bucket name for Depot development storage in us-east-1."
  value       = aws_s3_bucket.depot_dev_use1.id
}

output "depot_dev_usw2_bucket" {
  description = "S3 bucket name for Depot development storage in us-west-2."
  value       = aws_s3_bucket.depot_dev_usw2.id
}

output "mapache_staging_clickhouse_ip" {
  description = "Elastic IP of the Mapache staging ClickHouse (HTTPS 8443, native TLS 9440)."
  value       = module.mapache_staging_clickhouse.public_ip
}

output "mapache_staging_clickhouse_instance_id" {
  description = "Instance ID of the Mapache staging ClickHouse, for Session Manager."
  value       = module.mapache_staging_clickhouse.instance_id
}

output "mapache_staging_clickhouse_admin_password_parameter" {
  description = "SSM parameter holding the staging ClickHouse admin password. An admin copies it into Vault."
  value       = module.mapache_staging_clickhouse.admin_password_parameter
}

output "mapache_staging_clickhouse_ca_pem" {
  description = "CA certificate clients trust to verify the staging ClickHouse. Public."
  value       = module.mapache_staging_clickhouse.ca_certificate_pem
}

output "mapache_staging_mqtt_relay_ip" {
  description = "Elastic IP of the Mapache staging MQTT relay (MQTT over TLS on 8883)."
  value       = module.mapache_staging_mqtt_relay.public_ip
}

output "mapache_staging_mqtt_relay_instance_id" {
  description = "Instance ID of the Mapache staging MQTT relay, for Session Manager."
  value       = module.mapache_staging_mqtt_relay.instance_id
}

output "mapache_staging_mqtt_relay_frp_token_parameter" {
  description = "SSM parameter holding the relay's frp token. An admin copies it into Vault as mapache-staging.frp_token."
  value       = module.mapache_staging_mqtt_relay.frp_token_parameter
}

output "mapache_video_staging_bucket" {
  description = "S3 bucket holding Mapache staging video."
  value       = module.mapache_video_staging.bucket
}

output "mapache_video_staging_access_key_id" {
  description = "Access key ID the Mapache staging media service signs with."
  value       = module.mapache_video_staging.access_key_id
}

output "mapache_video_staging_secret_access_key_parameter" {
  description = "SSM parameter holding the staging media service's secret access key. An admin copies it into Vault."
  value       = module.mapache_video_staging.secret_access_key_parameter
}

output "mapache_staging_livekit_ip" {
  description = "Elastic IP of the Mapache staging LiveKit server."
  value       = module.mapache_staging_livekit.public_ip
}

output "mapache_staging_livekit_instance_id" {
  description = "Instance ID of the Mapache staging LiveKit server, for Session Manager."
  value       = module.mapache_staging_livekit.instance_id
}

output "mapache_staging_livekit_url" {
  description = "URL the Mapache staging services and clients connect to LiveKit with."
  value       = module.mapache_staging_livekit.url
}

output "mapache_staging_livekit_api_key" {
  description = "LiveKit API key name for Mapache staging. An admin copies it into Vault with the secret."
  value       = module.mapache_staging_livekit.api_key
}

output "mapache_staging_livekit_api_secret_parameter" {
  description = "SSM parameter holding the Mapache staging LiveKit API secret. An admin copies it into Vault."
  value       = module.mapache_staging_livekit.api_secret_parameter
}
