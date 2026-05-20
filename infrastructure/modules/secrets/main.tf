terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

resource "aws_ssm_parameter" "agent_zero_api_key" {
  name  = "/agents/agent-zero/api_key"
  type  = "SecureString"
  value = var.agent_zero_api_key
}

resource "aws_ssm_parameter" "hermes_api_key" {
  name  = "/agents/hermes/api_key"
  type  = "SecureString"
  value = var.hermes_api_key
}

resource "aws_ssm_parameter" "tailscale_auth_key" {
  name  = "/infrastructure/tailscale/auth_key"
  type  = "SecureString"
  value = var.tailscale_auth_key
}

resource "aws_ssm_parameter" "grafana_admin_password" {
  name  = "/monitoring/grafana/admin_password"
  type  = "SecureString"
  value = var.grafana_admin_password
}
