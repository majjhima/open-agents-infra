output "launch_template_id" {
  description = "ID of the launch template"
  value       = aws_launch_template.agent_host.id
}

output "autoscaling_group_name" {
  description = "Name of the AutoScaling Group"
  value       = aws_autoscaling_group.agent_host.name
}
