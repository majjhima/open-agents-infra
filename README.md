# open-agents-infra

Open source based infrastructure for hosting AI agents keeping security and cost control in the forefront.

## Core tenants

- Use open source software or develop our own. Avoid proprietary licenses and software when possible.
- Design and build as a Principal level Software Engineer.
- Maintain a high bar for quality, maintainability, simplicity, security, efficiency, and cost.

## Main services to run

- [Agent Zero](https://github.com/agent0ai/agent-zero)
- [Hermes Agent](https://github.com/nousresearch/hermes-agent)

## Preferred environment

**Operating System:** [uCore](https://github.com/ublue-os/ucore)

This comes with [cockpit](https://cockpit-project.org/) (for host management), [podman](https://podman.io/) (for container management) and [tailscale](https://tailscale.com/) (for vpn access) pre-installed.

To speed up new instance startup, it may be worth building custom images using an [image template](https://github.com/ublue-os/image-template).

## Infrastructure

Use [Open Tofu](https://opentofu.org/) to define the infrastructure as code. [Dagger](https://github.com/dagger/dagger) may also be an option.

Start with AWS as the initial cloud service provider, but this should be able to run on other providers as well, including on a local network host.

To minimize cost, we can use EC2 SPOT instances be defining the config in an AutoScaling launch template.

## Data

Data should be mounted into each container from the host and backed up to S3. The backups should be made frequently as new data is written to disk (check every 5 minutes). Restore the latest data to disk whenever a new host is provisioned.

## Networking

The host should be isolated from incoming access except through the tailscale vpn (tailnet) with services exposed such as:

```
sudo tailscale serve --service=svc:cockpit-$(hostname -f) --https=443 127.0.0.1:9090

sudo tailscale serve --service=svc:a0-$(hostname -f) --https=443 127.0.0.1:50080
```

SSH access should also be allowed only via the tailnet.

## Monitoring

We also need to monitor host cpu and memory usage to optimize instance size. It will also be useful to track network and agent model usage, but this is not needed initially.

Application and system logs should be published off host, e.g. CloudWatch logs, for troubleshooting.

## Design

The detailed infrastructure design is documented in [docs/superpowers/specs/2026-05-19-agentic-ai-infrastructure-design.md](docs/superpowers/specs/2026-05-19-agentic-ai-infrastructure-design.md).

### Key Decisions

- Single EC2 SPOT instance with AutoScaling Group (size 1)
- uCore (Fedora CoreOS) as the host OS with immutable infrastructure
- Podman + podman-compose for container orchestration
- Tailscale for secure VPN access with no public exposure
- S3-only data persistence with incremental sync (no persistent EBS)
- Prometheus + Grafana for monitoring
- SSM Parameter Store for secrets (free tier)
- Ignition (Butane) for FCOS-native provisioning
- Distrobox for AWS CLI containerization

## Cost

Estimated monthly cost: ~$35-45 (100GB data, m6i.large SPOT)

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
