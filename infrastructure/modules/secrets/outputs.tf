output "parameter_prefix" {
  description = "Prefix for SSM parameters"
  value       = "/agents"
}

output "tailscale_parameter_name" {
  description = "Name of the tailscale auth key parameter"
  value       = aws_ssm_parameter.tailscale_auth_key.name
}
