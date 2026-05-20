terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

resource "aws_cloudwatch_log_group" "agent_host" {
  name              = var.log_group_name
  retention_in_days = var.retention_days

  tags = {
    Name = "agent-host-logs"
  }
}
