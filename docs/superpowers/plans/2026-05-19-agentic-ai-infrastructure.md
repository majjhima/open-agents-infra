# Agentic AI Infrastructure Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the AWS infrastructure for hosting Agent Zero and Hermes Agent on a single EC2 SPOT instance using uCore OS, with S3 data backup, tailscale networking, and Prometheus/Grafana monitoring.

**Architecture:** Open Tofu manages AWS resources (VPC, EC2, S3, IAM, SSM). Fedora CoreOS/uCore boots via Ignition config generated from Butane template. A bootstrap script configures the host, installs packages via rpm-ostree, sets up tailscale, restores data from S3, and starts podman-compose services.

**Tech Stack:** Open Tofu, AWS (EC2 SPOT, S3, SSM, CloudWatch), uCore/Fedora CoreOS, Ignition/Butane, Podman/Podman Compose, Tailscale, Prometheus, Grafana, Distrobox

---

## File Structure

```
/workspaces/sonshinedev-code-ws/
├── infrastructure/
│   ├── modules/
│   │   ├── vpc/
│   │   │   ├── main.tf
│   │   │   ├── variables.tf
│   │   │   └── outputs.tf
│   │   ├── storage/
│   │   │   ├── main.tf
│   │   │   ├── variables.tf
│   │   │   └── outputs.tf
│   │   ├── secrets/
│   │   │   ├── main.tf
│   │   │   ├── variables.tf
│   │   │   └── outputs.tf
│   │   ├── compute/
│   │   │   ├── main.tf
│   │   │   ├── variables.tf
│   │   │   └── outputs.tf
│   │   └── monitoring/
│   │       ├── main.tf
│   │       ├── variables.tf
│   │       └── outputs.tf
│   ├── environments/
│   │   └── aws/
│   │       ├── main.tf
│   │       ├── variables.tf
│   │       ├── outputs.tf
│   │       └── terraform.tfvars.example
│   └── butane/
│       ├── butane-config.yaml.tmpl
│       └── ignition.json
├── scripts/
│   ├── bootstrap.sh
│   ├── backup-data.sh
│   └── setup-awscli-distrobox.sh
└── services/
    └── docker-compose.yml
```

---

## Prerequisites

- AWS CLI configured locally
- Open Tofu installed (`tofu` command)
- Butane installed (`butane` command)
- AWS account with appropriate permissions
- Tailscale account and auth key

---

## Task 1: Project Scaffolding

**Files:**
- Create: `infrastructure/.gitkeep`
- Create: `infrastructure/modules/vpc/main.tf`
- Create: `infrastructure/modules/vpc/variables.tf`
- Create: `infrastructure/modules/vpc/outputs.tf`
- Create: `infrastructure/modules/storage/main.tf`
- Create: `infrastructure/modules/storage/variables.tf`
- Create: `infrastructure/modules/storage/outputs.tf`
- Create: `infrastructure/modules/secrets/main.tf`
- Create: `infrastructure/modules/secrets/variables.tf`
- Create: `infrastructure/modules/secrets/outputs.tf`
- Create: `infrastructure/modules/compute/main.tf`
- Create: `infrastructure/modules/compute/variables.tf`
- Create: `infrastructure/modules/compute/outputs.tf`
- Create: `infrastructure/modules/monitoring/main.tf`
- Create: `infrastructure/modules/monitoring/variables.tf`
- Create: `infrastructure/modules/monitoring/outputs.tf`
- Create: `infrastructure/environments/aws/main.tf`
- Create: `infrastructure/environments/aws/variables.tf`
- Create: `infrastructure/environments/aws/outputs.tf`
- Create: `infrastructure/environments/aws/terraform.tfvars.example`
- Create: `scripts/setup-awscli-distrobox.sh`
- Create: `scripts/backup-data.sh`
- Create: `services/docker-compose.yml`
- Modify: `.gitignore` (add `*.tfvars` and `*.tfstate*`)

- [ ] **Step 1: Create directory structure**

Run:
```bash
mkdir -p infrastructure/modules/{vpc,storage,secrets,compute,monitoring}
mkdir -p infrastructure/environments/aws
mkdir -p infrastructure/butane
mkdir -p scripts services
touch infrastructure/modules/{vpc,storage,secrets,compute,monitoring}/{main,variables,outputs}.tf
```

- [ ] **Step 2: Update .gitignore**

Edit `.gitignore`, add:
```
# Terraform / Open Tofu
*.tfvars
*.tfstate
*.tfstate.*
.terraform/
.terraform.lock.hcl
plan.out

# Butane / Ignition
*.ign
ignition.json
```

- [ ] **Step 3: Commit scaffolding**

```bash
git add .
git commit -m "chore: add infrastructure project scaffolding"
```

---

## Task 2: VPC Module

**Files:**
- Modify: `infrastructure/modules/vpc/variables.tf`
- Modify: `infrastructure/modules/vpc/main.tf`
- Modify: `infrastructure/modules/vpc/outputs.tf`

- [ ] **Step 1: Write VPC module variables**

`infrastructure/modules/vpc/variables.tf`:
```hcl
variable "region" {
  description = "AWS region"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zone" {
  description = "Availability zone for subnet"
  type        = string
}
```

- [ ] **Step 2: Write VPC module implementation**

`infrastructure/modules/vpc/main.tf`:
```hcl
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "agent-host-vpc"
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "agent-host-igw"
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 0)
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = false  # No public IP - tailscale only

  tags = {
    Name = "agent-host-public"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "agent-host-public-rt"
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
```

- [ ] **Step 3: Write VPC module outputs**

`infrastructure/modules/vpc/outputs.tf`:
```hcl
output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "subnet_id" {
  description = "ID of the public subnet"
  value       = aws_subnet.public.id
}
```

- [ ] **Step 4: Validate VPC module**

Run:
```bash
cd infrastructure/modules/vpc
tofu init
tofu validate
```
Expected: `Success! The configuration is valid.`

- [ ] **Step 5: Commit VPC module**

```bash
git add infrastructure/modules/vpc/
git commit -m "feat: add vpc module"
```

---

## Task 3: Storage Module (S3 Bucket)

**Files:**
- Modify: `infrastructure/modules/storage/variables.tf`
- Modify: `infrastructure/modules/storage/main.tf`
- Modify: `infrastructure/modules/storage/outputs.tf`

- [ ] **Step 1: Write storage module variables**

`infrastructure/modules/storage/variables.tf`:
```hcl
variable "bucket_name" {
  description = "Name of the S3 bucket for data backups"
  type        = string
}

variable "environment" {
  description = "Environment tag"
  type        = string
  default     = "production"
}
```

- [ ] **Step 2: Write storage module implementation**

`infrastructure/modules/storage/main.tf`:
```hcl
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

resource "aws_s3_bucket" "backup" {
  bucket = var.bucket_name

  tags = {
    Name        = var.bucket_name
    Environment = var.environment
  }
}

resource "aws_s3_bucket_versioning" "backup" {
  bucket = aws_s3_bucket.backup.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "backup" {
  bucket = aws_s3_bucket.backup.id

  rule {
    id     = "transition-old-versions"
    status = "Enabled"

    noncurrent_version_transition {
      noncurrent_days = 30
      storage_class   = "GLACIER_IR"
    }

    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "backup" {
  bucket = aws_s3_bucket.backup.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
```

- [ ] **Step 3: Write storage module outputs**

`infrastructure/modules/storage/outputs.tf`:
```hcl
output "bucket_name" {
  description = "Name of the backup bucket"
  value       = aws_s3_bucket.backup.bucket
}

output "bucket_arn" {
  description = "ARN of the backup bucket"
  value       = aws_s3_bucket.backup.arn
}
```

- [ ] **Step 4: Validate storage module**

Run:
```bash
cd infrastructure/modules/storage
tofu init
tofu validate
```
Expected: `Success! The configuration is valid.`

- [ ] **Step 5: Commit storage module**

```bash
git add infrastructure/modules/storage/
git commit -m "feat: add s3 storage module for data backups"
```

---

## Task 4: Secrets Module (SSM Parameter Store)

**Files:**
- Modify: `infrastructure/modules/secrets/variables.tf`
- Modify: `infrastructure/modules/secrets/main.tf`
- Modify: `infrastructure/modules/secrets/outputs.tf`

- [ ] **Step 1: Write secrets module variables**

`infrastructure/modules/secrets/variables.tf`:
```hcl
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
  default     = "admin"  # Change in production
}
```

- [ ] **Step 2: Write secrets module implementation**

`infrastructure/modules/secrets/main.tf`:
```hcl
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
```

- [ ] **Step 3: Write secrets module outputs**

`infrastructure/modules/secrets/outputs.tf`:
```hcl
output "parameter_prefix" {
  description = "Prefix for SSM parameters"
  value       = "/agents"
}

output "tailscale_parameter_name" {
  description = "Name of the tailscale auth key parameter"
  value       = aws_ssm_parameter.tailscale_auth_key.name
}
```

- [ ] **Step 4: Validate secrets module**

Run:
```bash
cd infrastructure/modules/secrets
tofu init
tofu validate
```
Expected: `Success! The configuration is valid.`

- [ ] **Step 5: Commit secrets module**

```bash
git add infrastructure/modules/secrets/
git commit -m "feat: add ssm secrets module"
```

---

## Task 5: Compute Module (EC2, IAM, Launch Template, ASG)

**Files:**
- Modify: `infrastructure/modules/compute/variables.tf`
- Modify: `infrastructure/modules/compute/main.tf`
- Modify: `infrastructure/modules/compute/outputs.tf`

- [ ] **Step 1: Write compute module variables**

`infrastructure/modules/compute/variables.tf`:
```hcl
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
```

- [ ] **Step 2: Write IAM role and instance profile**

`infrastructure/modules/compute/main.tf` (first part):
```hcl
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

resource "aws_iam_role" "instance" {
  name = "agent-host-instance-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy" "instance" {
  name = "agent-host-instance-policy"
  role = aws_iam_role.instance.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters"
        ]
        Resource = [
          "arn:aws:ssm:*:*:parameter/agents/*",
          "arn:aws:ssm:*:*:parameter/infrastructure/*",
          "arn:aws:ssm:*:*:parameter/monitoring/*"
        ]
      },
      {
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:ListBucket",
          "s3:DeleteObject"
        ]
        Resource = [
          "arn:aws:s3:::${var.backup_bucket_name}",
          "arn:aws:s3:::${var.backup_bucket_name}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_instance_profile" "instance" {
  name = "agent-host-instance-profile"
  role = aws_iam_role.instance.name
}
```

- [ ] **Step 3: Write security group**

`infrastructure/modules/compute/main.tf` (security group):
```hcl
resource "aws_security_group" "instance" {
  name_prefix = "agent-host-sg"
  vpc_id      = var.vpc_id

  # Outbound only - no inbound rules (all access via tailscale)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "agent-host-sg"
  }
}
```

- [ ] **Step 4: Write launch template and ASG**

`infrastructure/modules/compute/main.tf` (launch template and ASG):
```hcl
# Find latest Fedora CoreOS AMI
data "aws_ami" "fcos" {
  most_recent = true
  owners      = ["125523088429"]  # Fedora CoreOS AWS account

  filter {
    name   = "name"
    values = ["fedora-coreos-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

resource "aws_launch_template" "agent_host" {
  name_prefix   = "agent-host-"
  image_id      = data.aws_ami.fcos.id
  instance_type = var.instance_type

  iam_instance_profile {
    name = aws_iam_instance_profile.instance.name
  }

  vpc_security_group_ids = [aws_security_group.instance.id]

  user_data = base64encode(var.ignition_config)

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = var.root_volume_size
      volume_type           = "gp3"
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "agent-host"
    }
  }
}

resource "aws_autoscaling_group" "agent_host" {
  name                = "agent-host-asg"
  min_size            = 1
  max_size            = 1
  desired_capacity    = 1
  vpc_zone_identifier = [var.subnet_id]

  launch_template {
    id      = aws_launch_template.agent_host.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "agent-host"
    propagate_at_launch = true
  }

  # Use capacity-optimized for best SPOT experience
  mixed_instances_policy {
    launch_template {
      launch_template_specification {
        launch_template_id = aws_launch_template.agent_host.id
        version            = "$Latest"
      }

      override {
        instance_type     = "m6i.large"
        weighted_capacity = "1"
      }

      override {
        instance_type     = "m5.large"
        weighted_capacity = "1"
      }

      override {
        instance_type     = "t3.large"
        weighted_capacity = "1"
      }
    }

    instances_distribution {
      on_demand_base_capacity                  = 0
      on_demand_percentage_above_base_capacity = 0
      spot_allocation_strategy                 = "capacity-optimized"
    }
  }
}
```

- [ ] **Step 5: Write compute module outputs**

`infrastructure/modules/compute/outputs.tf`:
```hcl
output "launch_template_id" {
  description = "ID of the launch template"
  value       = aws_launch_template.agent_host.id
}

output "autoscaling_group_name" {
  description = "Name of the AutoScaling Group"
  value       = aws_autoscaling_group.agent_host.name
}
```

- [ ] **Step 6: Validate compute module**

Run:
```bash
cd infrastructure/modules/compute
tofu init
tofu validate
```
Expected: `Success! The configuration is valid.`

- [ ] **Step 7: Commit compute module**

```bash
git add infrastructure/modules/compute/
git commit -m "feat: add compute module with ec2, iam, and asg"
```

---

## Task 6: Monitoring Module (CloudWatch)

**Files:**
- Modify: `infrastructure/modules/monitoring/variables.tf`
- Modify: `infrastructure/modules/monitoring/main.tf`
- Modify: `infrastructure/modules/monitoring/outputs.tf`

- [ ] **Step 1: Write monitoring module variables**

`infrastructure/modules/monitoring/variables.tf`:
```hcl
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
```

- [ ] **Step 2: Write monitoring module implementation**

`infrastructure/modules/monitoring/main.tf`:
```hcl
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
```

- [ ] **Step 3: Write monitoring module outputs**

`infrastructure/modules/monitoring/outputs.tf`:
```hcl
output "log_group_name" {
  description = "Name of the CloudWatch log group"
  value       = aws_cloudwatch_log_group.agent_host.name
}

output "log_group_arn" {
  description = "ARN of the CloudWatch log group"
  value       = aws_cloudwatch_log_group.agent_host.arn
}
```

- [ ] **Step 4: Validate monitoring module**

Run:
```bash
cd infrastructure/modules/monitoring
tofu init
tofu validate
```
Expected: `Success! The configuration is valid.`

- [ ] **Step 5: Commit monitoring module**

```bash
git add infrastructure/modules/monitoring/
git commit -m "feat: add cloudwatch monitoring module"
```

---

## Task 7: Root Environment Module (environments/aws)

**Files:**
- Modify: `infrastructure/environments/aws/variables.tf`
- Modify: `infrastructure/environments/aws/main.tf`
- Modify: `infrastructure/environments/aws/outputs.tf`
- Create: `infrastructure/environments/aws/terraform.tfvars.example`

- [ ] **Step 1: Write root variables**

`infrastructure/environments/aws/variables.tf`:
```hcl
variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "availability_zone" {
  description = "Availability zone"
  type        = string
  default     = "us-east-1a"
}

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
  description = "Tailscale auth key"
  type        = string
  sensitive   = true
}

variable "grafana_admin_password" {
  description = "Grafana admin password"
  type        = string
  sensitive   = true
  default     = "admin"
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "m6i.large"
}
```

- [ ] **Step 2: Write root main.tf**

`infrastructure/environments/aws/main.tf`:
```hcl
terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Configure S3 backend for state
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
  source = "../../modules/storage"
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
```

- [ ] **Step 3: Write root outputs**

`infrastructure/environments/aws/outputs.tf`:
```hcl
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
```

- [ ] **Step 4: Write terraform.tfvars.example**

`infrastructure/environments/aws/terraform.tfvars.example`:
```hcl
# Copy this file to terraform.tfvars and fill in your values
# terraform.tfvars is gitignored - NEVER commit secrets

region             = "us-east-1"
availability_zone  = "us-east-1a"
instance_type      = "m6i.large"

# Required secrets - fill these in
agent_zero_api_key     = "your-agent-zero-api-key"
hermes_api_key         = "your-hermes-api-key"
tailscale_auth_key     = "your-tailscale-auth-key"
grafana_admin_password = "your-secure-password"
```

- [ ] **Step 5: Validate root module**

Run:
```bash
cd infrastructure/environments/aws
tofu init
tofu validate
```
Expected: `Success! The configuration is valid.`

- [ ] **Step 6: Commit root environment**

```bash
git add infrastructure/environments/aws/
git commit -m "feat: add root aws environment module"
```

---

## Task 8: Butane Configuration Template

**Files:**
- Create: `infrastructure/butane/butane-config.yaml.tmpl`
- Create: `scripts/generate-ignition.sh`

- [ ] **Step 1: Write Butane template**

`infrastructure/butane/butane-config.yaml.tmpl`:
```yaml
variant: fcos
version: 1.5.0

passwd:
  users:
    - name: core
      groups: [sudo, wheel, systemd-journal]
      shell: /usr/bin/zsh

storage:
  directories:
    - path: /data
      mode: 0755
    - path: /opt/services
      mode: 0755

  files:
    - path: /etc/cockpit/cockpit.conf
      contents:
        inline: |
          [WebService]
          Origins = https://cockpit.${tailscale_magic_dns} https://${hostname}:9090
      mode: 0644

    - path: /usr/local/bin/bootstrap.sh
      mode: 0755
      contents:
        inline: |
          #!/bin/bash
          set -euo pipefail

          echo "=== Bootstrap starting ==="

          # Phase 1: Setup AWS CLI via distrobox
          echo "=== Phase 1: AWS CLI Distrobox ==="
          distrobox create --name awscli --image amazon/aws-cli:latest

          # Phase 2: Fetch SSM secrets
          echo "=== Phase 2: Fetch Secrets ==="
          mkdir -p /run/secrets
          chmod 700 /run/secrets

          # Fetch agent secrets
          /usr/local/bin/distrobox enter awscli -- \
              aws ssm get-parameter \
                  --name "/agents/agent-zero/api_key" \
                  --with-decryption \
                  --query Parameter.Value \
                  --output text > /run/secrets/agent-zero-api-key
          chmod 600 /run/secrets/agent-zero-api-key

          /usr/local/bin/distrobox enter awscli -- \
              aws ssm get-parameter \
                  --name "/agents/hermes/api_key" \
                  --with-decryption \
                  --query Parameter.Value \
                  --output text > /run/secrets/hermes-api-key
          chmod 600 /run/secrets/hermes-api-key

          /usr/local/bin/distrobox enter awscli -- \
              aws ssm get-parameter \
                  --name "/monitoring/grafana/admin_password" \
                  --with-decryption \
                  --query Parameter.Value \
                  --output text > /run/secrets/grafana-admin-password
          chmod 600 /run/secrets/grafana-admin-password

          # Phase 3: Restore data from S3
          echo "=== Phase 3: Restore Data ==="
          /usr/local/bin/distrobox enter awscli -- \
              aws s3 sync s3://${backup_bucket}/data/ /data/ || true

          # Phase 4: Clone dotfiles
          echo "=== Phase 4: Dotfiles ==="
          sudo -u core bash << 'INNEREOF'
              mkdir -p ~/git
              cd ~/git
              git clone https://github.com/majjhima/ucore-dotfiles.git
              cd ucore-dotfiles
              ./install.sh
          INNEREOF

          # Phase 5: Start podman-compose services
          echo "=== Phase 5: Start Services ==="
          cd /opt/services
          podman-compose up -d

          # Phase 6: Register tailscale serve endpoints
          echo "=== Phase 6: Tailscale Serve ==="
          tailscale serve --service=svc:cockpit-$(hostname -f) --https=443 127.0.0.1:9090
          tailscale serve --service=svc:a0-$(hostname -f) --https=443 127.0.0.1:50080
          tailscale serve --service=svc:hermes-$(hostname -f) --https=443 127.0.0.1:50081
          tailscale serve --service=svc:grafana-$(hostname -f) --https=443 127.0.0.1:3000

          echo "=== Bootstrap complete ==="

    - path: /usr/local/bin/backup-data.sh
      mode: 0755
      contents:
        inline: |
          #!/bin/bash
          # Find files modified in last 5 minutes and sync to S3
          find /data -mmin -5 -print0 | \
            xargs -0 -r /usr/local/bin/distrobox enter awscli -- \
            aws s3 sync /data s3://${backup_bucket}/data/

systemd:
  units:
    - name: rpm-ostree-install.service
      enabled: true
      contents: |
        [Unit]
        Description=Layer additional packages and pin deployment
        ConditionPathExists=!/var/lib/rpm-ostree-install.done

        [Service]
        Type=oneshot
        RemainAfterExit=yes

        # Step 1: Install packages
        ExecStart=/usr/bin/rpm-ostree install --apply-live -y zsh waypipe wl-clipboard

        # Step 2: Pin the current deployment
        ExecStart=/usr/bin/ostree admin pin 0

        # Step 3: Verify pinning
        ExecStart=/usr/bin/rpm-ostree status

        # Step 4: Mark as complete
        ExecStart=/bin/touch /var/lib/rpm-ostree-install.done

        [Install]
        WantedBy=multi-user.target

    - name: cockpit.socket
      enabled: true

    - name: podman.socket
      enabled: true

    - name: data-backup.timer
      enabled: true
      contents: |
        [Unit]
        Description=Periodic data backup to S3

        [Timer]
        OnCalendar=*:0/5
        Persistent=true

        [Install]
        WantedBy=timers.target

    - name: data-backup.service
      contents: |
        [Unit]
        Description=Backup data to S3

        [Service]
        Type=oneshot
        ExecStart=/usr/local/bin/backup-data.sh
        ExecStopPost=/usr/local/bin/backup-data.sh

    - name: bootstrap.service
      enabled: true
      contents: |
        [Unit]
        Description=Bootstrap host setup
        After=network-online.target rpm-ostree-install.service
        Wants=network-online.target

        [Service]
        Type=oneshot
        RemainAfterExit=yes
        ExecStart=/usr/local/bin/bootstrap.sh

        [Install]
        WantedBy=multi-user.target
```

- [ ] **Step 2: Write ignition generation script**

`scripts/generate-ignition.sh`:
```bash
#!/bin/bash
set -euo pipefail

# Generate Ignition config from Butane template
# Usage: ./scripts/generate-ignition.sh <tailscale_dns_suffix> <backup_bucket>

TAILSCALE_DNS="${1:-}"
BACKUP_BUCKET="${2:-}"
HOSTNAME="${3:-agent-host}"

if [ -z "$TAILSCALE_DNS" ] || [ -z "$BACKUP_BUCKET" ]; then
    echo "Usage: $0 <tailscale_dns_suffix> <backup_bucket> [hostname]"
    echo "Example: $0 ts.net my-backup-bucket"
    exit 1
fi

TEMPLATE="infrastructure/butane/butane-config.yaml.tmpl"
OUTPUT="infrastructure/butane/ignition.json"

# Substitute variables and generate Ignition config
sed -e "s/\\${tailscale_magic_dns}/${TAILSCALE_DNS}/g" \
    -e "s/\\${hostname}/${HOSTNAME}/g" \
    -e "s/\\${backup_bucket}/${BACKUP_BUCKET}/g" \
    "$TEMPLATE" | butane --strict -o "$OUTPUT"

echo "Generated Ignition config: $OUTPUT"
```

- [ ] **Step 3: Make scripts executable and validate**

Run:
```bash
chmod +x scripts/generate-ignition.sh
bash scripts/generate-ignition.sh ts.net my-backup-bucket
```
Expected: `Generated Ignition config: infrastructure/butane/ignition.json`

- [ ] **Step 4: Commit Butane config**

```bash
git add infrastructure/butane/ scripts/generate-ignition.sh
git commit -m "feat: add butane ignition config and generation script"
```

---

## Task 9: Podman Compose Services Configuration

**Files:**
- Create: `services/docker-compose.yml`

- [ ] **Step 1: Write podman-compose configuration**

`services/docker-compose.yml`:
```yaml
version: '3.8'

services:
  agent-zero:
    image: ghcr.io/agent0ai/agent-zero:latest
    container_name: agent-zero
    ports:
      - "127.0.0.1:50080:50080"
    volumes:
      - /data/agents/agent-zero:/app/data:Z
    env_file:
      - /run/secrets/agent-zero.env
    secrets:
      - agent_zero_api_key
    restart: unless-stopped
    labels:
      - "com.centurylinklabs.watchtower.enable=false"

  hermes:
    image: ghcr.io/nousresearch/hermes-agent:latest
    container_name: hermes
    ports:
      - "127.0.0.1:50081:50081"
    volumes:
      - /data/agents/hermes:/app/data:Z
    env_file:
      - /run/secrets/hermes.env
    secrets:
      - hermes_api_key
    restart: unless-stopped
    labels:
      - "com.centurylinklabs.watchtower.enable=false"

  prometheus:
    image: docker.io/prom/prometheus:latest
    container_name: prometheus
    ports:
      - "127.0.0.1:9090:9090"
    volumes:
      - /data/prometheus/prometheus.yml:/etc/prometheus/prometheus.yml:Z
      - /data/prometheus/data:/prometheus:Z
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.path=/prometheus'
      - '--web.enable-lifecycle'
    restart: unless-stopped

  grafana:
    image: docker.io/grafana/grafana:latest
    container_name: grafana
    ports:
      - "127.0.0.1:3000:3000"
    volumes:
      - /data/grafana:/var/lib/grafana:Z
    environment:
      - GF_SECURITY_ADMIN_PASSWORD__FILE=/run/secrets/grafana-admin-password
      - GF_SERVER_ROOT_URL=https://grafana-${HOSTNAME}.tailnet-name.ts.net
      - GF_SERVER_SERVE_FROM_SUB_PATH=false
    restart: unless-stopped
    depends_on:
      - prometheus

secrets:
  agent_zero_api_key:
    file: /run/secrets/agent-zero-api-key
  hermes_api_key:
    file: /run/secrets/hermes-api-key
  grafana_admin_password:
    file: /run/secrets/grafana-admin-password
```

- [ ] **Step 2: Create Prometheus config directory**

Run:
```bash
mkdir -p services/prometheus-config
cat > services/prometheus-config/prometheus.yml << 'EOF'
global:
  scrape_interval: 15s

scrape_configs:
  - job_name: 'prometheus'
    static_configs:
      - targets: ['localhost:9090']

  - job_name: 'node'
    static_configs:
      - targets: ['node-exporter:9100']

  - job_name: 'cadvisor'
    static_configs:
      - targets: ['cadvisor:8080']
EOF
```

- [ ] **Step 3: Commit services config**

```bash
git add services/
git commit -m "feat: add podman-compose services configuration"
```

---

## Task 10: Bootstrap and Backup Scripts

**Files:**
- Create: `scripts/setup-awscli-distrobox.sh`
- Modify: `scripts/backup-data.sh` (already created in scaffolding)

- [ ] **Step 1: Write AWS CLI setup script**

`scripts/setup-awscli-distrobox.sh`:
```bash
#!/bin/bash
set -euo pipefail

# Setup AWS CLI via distrobox for use in bootstrap
# This script is run during the initial host setup

echo "Setting up AWS CLI distrobox..."

# Check if distrobox is installed
if ! command -v distrobox &> /dev/null; then
    echo "distrobox not found. Installing..."
    # distrobox should be installed via rpm-ostree in the Ignition config
    echo "Please ensure distrobox is installed via rpm-ostree"
    exit 1
fi

# Create AWS CLI container
if ! distrobox list | grep -q "awscli"; then
    distrobox create --name awscli --image amazon/aws-cli:latest
    echo "AWS CLI distrobox created"
else
    echo "AWS CLI distrobox already exists"
fi

echo "AWS CLI setup complete"
```

- [ ] **Step 2: Write backup script**

`scripts/backup-data.sh`:
```bash
#!/bin/bash
set -euo pipefail

# Incremental backup of /data to S3
# Only syncs files modified in the last 5 minutes

BACKUP_BUCKET="${BACKUP_BUCKET:-}"

if [ -z "$BACKUP_BUCKET" ]; then
    echo "Error: BACKUP_BUCKET environment variable not set"
    exit 1
fi

echo "Starting incremental backup to s3://${BACKUP_BUCKET}/data/..."

# Find files modified in last 5 minutes and sync
find /data -mmin -5 -print0 | \
    xargs -0 -r /usr/local/bin/distrobox enter awscli -- \
    aws s3 sync /data "s3://${BACKUP_BUCKET}/data/" \
    --exclude "*/prometheus/data/*" \
    --exclude "*/tmp/*"

echo "Backup complete"
```

- [ ] **Step 3: Make scripts executable**

Run:
```bash
chmod +x scripts/*.sh
```

- [ ] **Step 4: Commit scripts**

```bash
git add scripts/
git commit -m "feat: add bootstrap and backup scripts"
```

---

## Task 11: Documentation and README Update

**Files:**
- Modify: `README.md`
- Create: `infrastructure/README.md`

- [ ] **Step 1: Add deployment instructions to README**

Add to `README.md` after the Cost section:

```markdown
## Deployment

### Prerequisites

- [Open Tofu](https://opentofu.org/docs/intro/install/) installed
- [Butane](https://coreos.github.io/butane/getting-started/) installed
- AWS CLI configured with appropriate credentials
- Tailscale account and auth key

### Quick Start

1. **Configure secrets:**
   ```bash
   cd infrastructure/environments/aws
   cp terraform.tfvars.example terraform.tfvars
   # Edit terraform.tfvars with your secrets
   ```

2. **Generate Ignition config:**
   ```bash
   ./scripts/generate-ignition.sh <tailscale-dns> <backup-bucket-name>
   ```

3. **Deploy infrastructure:**
   ```bash
   cd infrastructure/environments/aws
   tofu init
   tofu plan -out plan.out
   tofu apply plan.out
   ```

4. **Verify deployment:**
   - Check AutoScaling Group in AWS Console
   - Verify instance joins your tailnet
   - Access services via tailscale

### Architecture

See the [design document](docs/superpowers/specs/2026-05-19-agentic-ai-infrastructure-design.md) for detailed architecture.
```

- [ ] **Step 2: Create infrastructure README**

`infrastructure/README.md`:
```markdown
# Infrastructure

Open Tofu modules for deploying the agentic AI services infrastructure.

## Structure

- `modules/` - Reusable infrastructure modules
  - `vpc/` - Virtual Private Cloud (VPC, subnets, IGW)
  - `storage/` - S3 bucket for data backups
  - `secrets/` - SSM Parameter Store for sensitive configuration
  - `compute/` - EC2 instance, IAM roles, AutoScaling Group
  - `monitoring/` - CloudWatch log group
- `environments/aws/` - Root module for AWS deployment
- `butane/` - Fedora CoreOS Ignition configuration

## Deployment

See the main project README for deployment instructions.
```

- [ ] **Step 3: Commit documentation**

```bash
git add README.md infrastructure/README.md
git commit -m "docs: add deployment instructions and infrastructure readme"
```

---

## Task 12: Validation and Testing

**Files:**
- Modify: Various (validation commands)

- [ ] **Step 1: Validate all modules**

Run:
```bash
for dir in infrastructure/modules/*/ infrastructure/environments/aws/; do
    echo "=== Validating $dir ==="
    cd "$dir"
    tofu init -backend=false
    tofu validate
    cd - > /dev/null
done
```
Expected: All modules show `Success! The configuration is valid.`

- [ ] **Step 2: Format all Terraform files**

Run:
```bash
cd infrastructure
tofu fmt -recursive
```

- [ ] **Step 3: Generate plan (dry run)**

Run:
```bash
cd infrastructure/environments/aws
# NOTE: This requires real AWS credentials and will fail without them
tofu plan -target=module.vpc -target=module.storage
```

- [ ] **Step 4: Commit formatting changes**

```bash
git add -A
git commit -m "style: format all terraform files"
```

---

## Spec Coverage Check

| Spec Section | Implementation Task | Status |
|-------------|----------------------|--------|
| Single EC2 SPOT + ASG | Task 5 (Compute module) | ✅ Covered |
| uCore OS + Ignition | Task 8 (Butane config) | ✅ Covered |
| Podman + podman-compose | Task 9 (docker-compose.yml) | ✅ Covered |
| Tailscale networking | Task 8 (Butane bootstrap) | ✅ Covered |
| S3-only storage | Task 3 (Storage), Task 8 (Restore) | ✅ Covered |
| Prometheus + Grafana | Task 9 (docker-compose.yml) | ✅ Covered |
| SSM Parameter Store | Task 4 (Secrets module) | ✅ Covered |
| Data backup every 5 min | Task 8 (Systemd timer), Task 10 (backup script) | ✅ Covered |
| Shutdown backup | Task 8 (ExecStopPost) | ✅ Covered |
| Cost optimization | Task 5 (SPOT instances, Task 3 (S3 lifecycle) | ✅ Covered |
| Multi-region evaluation | AGENTS.md TODO | ✅ Documented |
| EC2 instance type analysis | AGENTS.md TODO | ✅ Documented |

---

## Self-Review Checklist

- [ ] No placeholders or TBDs in tasks
- [ ] Every task shows exact file paths
- [ ] Every task shows exact commands with expected output
- [ ] All modules validate successfully
- [ ] Terraform files are formatted
- [ ] No secrets in any committed files
- [ ] `.gitignore` updated for Terraform and Ignition files
- [ ] All spec requirements have corresponding tasks

**Plan complete and saved to `docs/superpowers/plans/2026-05-19-agentic-ai-infrastructure.md`.**

## Execution Options

**1. Subagent-Driven (recommended)** - I dispatch a fresh subagent per task, review between tasks, fast iteration

**2. Inline Execution** - Execute tasks in this session using executing-plans, batch execution with checkpoints

Which approach would you prefer?
