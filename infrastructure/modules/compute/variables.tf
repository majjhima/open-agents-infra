variable "region" {
  description = "AWS region"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "subnet_id" {
  description = "Subnet ID for instance"
  type        = string
}

variable "backup_bucket_name" {
  description = "S3 backup bucket name for IAM policy"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "m6i.large"
}

variable "root_volume_size" {
  description = "Root volume size in GB"
  type        = number
  default     = 20
}

variable "ignition_config" {
  description = "Base64-encoded Ignition configuration"
  type        = string
}

variable "key_name" {
  description = "AWS EC2 key pair name (optional)"
  type        = string
  default     = ""
}
