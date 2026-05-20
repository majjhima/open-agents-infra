terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # backend "s3" {
  #   bucket = "your-terraform-state-bucket"
  #   key    = "agent-host/terraform.tfstate"
  #   region = "us-east-1"
  # }
}

provider "aws" {
  region = var.region
}

module "vpc" {
  source            = "../../modules/vpc"
  region            = var.region
  availability_zone = var.availability_zone
}

module "storage" {
  source      = "../../modules/storage"
  bucket_name = "sonshinedev-agent-data-${data.aws_caller_identity.current.account_id}-${var.region}"
}

module "secrets" {
  source                 = "../../modules/secrets"
  agent_zero_api_key     = var.agent_zero_api_key
  hermes_api_key         = var.hermes_api_key
  tailscale_auth_key     = var.tailscale_auth_key
  grafana_admin_password = var.grafana_admin_password
}

module "compute" {
  source             = "../../modules/compute"
  region             = var.region
  vpc_id             = module.vpc.vpc_id
  subnet_id          = module.vpc.subnet_id
  backup_bucket_name = module.storage.bucket_name
  instance_type      = var.instance_type
  ignition_config    = file("${path.module}/../../butane/ignition.json")
}

module "monitoring" {
  source = "../../modules/monitoring"
}

data "aws_caller_identity" "current" {}
