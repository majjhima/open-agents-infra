variable "bucket_name" {
  description = "Name of the S3 bucket for data backups"
  type        = string
}

variable "environment" {
  description = "Environment tag"
  type        = string
  default     = "production"
}
