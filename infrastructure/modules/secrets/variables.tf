variable "agent_zero_api_key" {
  description = "Agent Zero API key"
  type        = string
  sensitive   = true
}

variable "hermes_api_key" {
  description = "Hermes Agent API key"
  type        = string
  sensitive   = true
}

variable "tailscale_auth_key" {
  description = "Tailscale auth key for host provisioning"
  type        = string
  sensitive   = true
}

variable "grafana_admin_password" {
  description = "Grafana admin password"
  type        = string
  sensitive   = true
  default     = "admin"
}
