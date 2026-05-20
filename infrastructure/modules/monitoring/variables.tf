variable "log_group_name" {
  description = "CloudWatch log group name"
  type        = string
  default     = "/agent-host/logs"
}

variable "retention_days" {
  description = "Log retention in days"
  type        = number
  default     = 30
}
