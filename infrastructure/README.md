# open-agents-infra / Infrastructure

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
