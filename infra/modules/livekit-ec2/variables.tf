variable "name" {
  description = "Name for the instance, security group, IAM role and SSM path."
  type        = string
}

variable "domain" {
  description = "Public hostname clients connect to. Must resolve to the instance's EIP, unproxied, so Caddy can get a Let's Encrypt certificate for it."
  type        = string
}

variable "vpc_id" {
  description = "VPC to launch into."
  type        = string
}

variable "subnet_id" {
  description = "Public subnet to launch into. Clients reach the instance through its EIP."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type. An SFU forwards packets without transcoding, so a small ARM instance carries a handful of 720p streams."
  type        = string
  default     = "t4g.small"
}

variable "rtc_udp_port" {
  description = "Single UDP port all ICE/UDP media is muxed over."
  type        = number
  default     = 7882
}

variable "rtc_tcp_port" {
  description = "ICE/TCP fallback port for networks that block UDP."
  type        = number
  default     = 7881
}

variable "livekit_version" {
  description = "Pinned livekit-server release."
  type        = string
  default     = "1.14.1"
}

variable "livekit_sha256" {
  description = "SHA-256 of livekit_<livekit_version>_linux_arm64.tar.gz from the release's checksums.txt."
  type        = string
  default     = "b1c0e69aee187f43b31bf819abd269458a1d592cea10a6b2e7b839739740d21b"
}

variable "caddy_version" {
  description = "Pinned Caddy release, which terminates TLS for signaling."
  type        = string
  default     = "2.11.9"
}

variable "caddy_sha512" {
  description = "SHA-512 of caddy_<caddy_version>_linux_arm64.tar.gz from the release's caddy_<caddy_version>_checksums.txt."
  type        = string
  default     = "9e5e76d7888542924de2c25353ae87c5f77e2a22c5b1198633cae13688922282e05383d142599205c88d8d80eee5e967d291214d7abce4835329a191b20dd6e0"
}
