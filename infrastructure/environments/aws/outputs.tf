output "backup_bucket_name" {
  description = "S3 backup bucket name"
  value       = module.storage.bucket_name
}

output "log_group_name" {
  description = "CloudWatch log group name"
  value       = module.monitoring.log_group_name
}

output "autoscaling_group_name" {
  description = "AutoScaling Group name"
  value       = module.compute.autoscaling_group_name
}
