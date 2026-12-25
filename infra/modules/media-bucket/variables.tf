variable "bucket" {
  description = "Globally unique S3 bucket name."
  type        = string
}

variable "iam_user" {
  description = "Name of the IAM user the media service signs with."
  type        = string
}

variable "cors_origins" {
  description = "Web app origins allowed to fetch and upload objects from the browser."
  type        = list(string)
}
