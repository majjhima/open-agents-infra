# Agentic AI Infrastructure Design

**Date:** 2026-05-19
**Status:** Approved
**Topic:** Infrastructure for hosting agentic AI services (Agent Zero, Hermes Agent) in containers on AWS using uCore OS

---

## 1. Executive Summary

This design documents the infrastructure for hosting containerized agentic AI services (Agent Zero and Hermes Agent) on AWS using cost-optimized SPOT instances. The architecture prioritizes simplicity, portability, and open-source tooling while maintaining a high bar for security and operational efficiency.

**Key Decisions:**
- Single EC2 SPOT instance with AutoScaling Group (size 1)
- uCore (Fedora CoreOS) as the host OS with immutable infrastructure
- Podman + podman-compose for container orchestration
- Tailscale for secure VPN access with no public exposure
- S3-only data persistence with incremental sync (no persistent EBS)
- Prometheus + Grafana for monitoring
- Open Tofu for infrastructure as code
- SSM Parameter Store for secrets (free tier)

---

## 2. Core Tenants

1. **Open Source First:** Prefer open source software or develop our own. Avoid proprietary licenses when possible.
2. **Principal-Level Engineering:** Design and build as a Principal-level Software Engineer.
3. **High Quality Bar:** Maintain quality, maintainability, simplicity, security, efficiency, and cost consciousness.
4. **YAGNI (You Aren't Gonna Need It):** Start simple and evolve only when requirements demand it.
5. **Portability:** Design should be transferable to other cloud providers or local infrastructure.

---

## 3. Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                         AWS Cloud                           │
│  ┌─────────────────────────────────────────────────────┐   │
│  │                 EC2 Instance (SPOT)                 │   │
│  │  ┌─────────────┐  ┌─────────────┐  ┌────────────┐  │   │
│  │  │   Agent 0   │  │   Hermes    │  │  Cockpit   │  │   │
│  │  │  (podman)   │  │  (podman)   │  │  (system)  │  │   │
│  │  └──────┬──────┘  └──────┬──────┘  └─────┬──────┘  │   │
│  │         │                  │                │         │   │
│  │  ┌─────────────────────────────────────────────────┐  │   │
│  │  │              Tailscale Network                   │  │   │
│  │  │    Secure access to all services via tailnet     │  │   │
│  │  └─────────────────────────────────────────────────┘  │   │
│  │                                                          │
│  │  ┌──────────────┐  ┌──────────────┐  ┌─────────────┐ │   │
│  │  │  Prometheus  │  │   Grafana    │  │ Data (S3)   │ │   │
│  │  │  (podman)    │  │  (podman)    │  │   Only      │ │   │
│  │  └──────────────┘  └──────────────┘  └─────────────┘ │   │
│  └───────────────────────────────────────────────────────┘   │
│                                                               │
│  ┌───────────────────────────────────────────────────────┐   │
│  │                   S3 Backup Bucket                     │   │
│  │         (incremental sync every 5 minutes)             │   │
│  └───────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────┘
```

### 3.1 Component Summary

| Component | Technology | Purpose |
|-----------|-----------|---------|
| Compute | EC2 SPOT + AutoScaling Group (size 1) | Cost-optimized single host |
| OS | uCore (Fedora CoreOS) | Immutable, container-ready, auto-updates |
| Containers | Podman + podman-compose | Rootless containers as services |
| Networking | Tailscale | Secure VPN access, no public exposure |
| Storage | Ephemeral EBS + S3 | Local runtime persistence + off-site backup |
| Monitoring | Prometheus + Grafana | Metrics collection and visualization |
| IaC | Open Tofu | Infrastructure definition |
| Bootstrap | Ignition (Butane) | FCOS-native provisioning |
| Secrets | SSM Parameter Store | Free, encrypted parameter storage |

### 3.2 Data Flow

1. **Boot:** EC2 launches → Ignition runs → packages layered → tailscale joins → data restored from S3 → podman-compose starts agents → tailscale serve endpoints registered → deployment pinned
2. **Runtime:** Agents write state to local disk → systemd timer syncs changes to S3 every 5 minutes
3. **Shutdown:** `ExecStopPost` triggers final S3 sync → instance terminates → new SPOT instance launches → cycle repeats

---

## 4. Compute Infrastructure

### 4.1 Instance Specification

- **Instance Type:** Configurable (start with `t3.large` or `m6i.large`, optimize based on monitoring)
- **Purchase Option:** SPOT with AutoScaling Group (min=1, max=1, desired=1)
- **AMI:** uCore (Fedora CoreOS derivative) — can be built using the [uBlue image template](https://github.comublue-os/image-template) and imported as a custom AMI, or use Fedora CoreOS official AMI with post-boot customization
- **Root Volume:** 20GB gp3 (sufficient for OS and containers)
- **No Persistent Data Volume:** All data stored in S3, restored on boot

### 4.2 AutoScaling Configuration

```hcl
resource "aws_autoscaling_group" "agent_host" {
  name                = "agent-host-asg"
  min_size            = 1
  max_size            = 1
  desired_capacity    = 1
  vpc_zone_identifier = [aws_subnet.private.id]
  
  launch_template {
    id      = aws_launch_template.agent_host.id
    version = "$Latest"
  }
  
  # SPOT instance configuration
  mixed_instances_policy {
    launch_template {
      launch_template_specification {
        launch_template_id = aws_launch_template.agent_host.id
      }
      
      override {
        instance_type = "m6i.large"
      }
      override {
        instance_type = "m5.large"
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

### 4.3 IAM Instance Role

Minimal permissions:
- `ssm:GetParameter`, `ssm:GetParameters` (for secrets)
- `kms:Decrypt` (for SecureString parameters)
- `s3:GetObject`, `s3:PutObject`, `s3:ListBucket`, `s3:DeleteObject` (for backup bucket)
- `logs:CreateLogGroup`, `logs:CreateLogStream`, `logs:PutLogEvents` (for CloudWatch Logs)

---

## 5. Data Management and Backup Strategy

### 5.1 Storage Architecture

**S3-Only Persistence:**
- No persistent EBS volume for data (saves ~$8/month)
- All data stored in S3 with versioning enabled
- Restored to ephemeral disk on boot
- Local disk serves as cache only

**S3 Bucket Configuration:**
- Name: `sonshinedev-agent-data-<account-id>-<region>`
- Versioning: Enabled
- Lifecycle: Transition non-current versions to Glacier after 30 days
- Encryption: SSE-S3 or SSE-KMS

**Directory Structure (restored to `/data`):**
```
/data/
├── agents/
│   ├── agent-zero/          # Agent Zero state, knowledge, history
│   └── hermes/              # Hermes Agent state
├── prometheus/              # Prometheus time-series data
│   ├── data/
│   └── prometheus.yml
├── grafana/                 # Grafana dashboards and SQLite DB
│   ├── data/
│   └── provisioning/
└── backups/
    └── last-sync.txt        # Timestamp of last successful backup
```

### 5.2 Backup Mechanism

**Incremental Sync (every 5 minutes):**
```bash
#!/bin/bash
# /usr/local/bin/backup-data.sh

# Find files modified in last 5 minutes and sync to S3
find /data -mmin -5 -print0 | \
  xargs -0 -r /usr/local/bin/distrobox enter awscli -- \
  aws s3 sync /data s3://${backup_bucket}/data/
```

**Systemd Timer:**
```ini
[Unit]
Description=Periodic data backup to S3

[Timer]
OnCalendar=*:0/5
Persistent=true

[Install]
WantedBy=timers.target
```

**Shutdown Sync:**
```ini
# In data-backup.service
ExecStopPost=/usr/local/bin/backup-data.sh
```

### 5.3 Restore on Boot

```bash
# In bootstrap.sh
/usr/local/bin/distrobox enter awscli -- \
  aws s3 sync s3://${backup_bucket}/data/ /data/ || true
```

**Cost Estimate:**
- S3 Standard (100GB): ~$2.30/month
- PUT requests: ~$0.005/1,000
- GET requests: ~$0.0004/1,000
- **Total: ~$2.50/month** (vs ~$8.00 for persistent EBS)

---

## 6. Networking and Security

### 6.1 Tailscale Architecture

**Authentication:**
- Tailscale auth key stored in SSM Parameter Store (`/infrastructure/tailscale/auth_key`)
- Retrieved by bootstrap script via IAM instance role
- Host joins tailnet automatically with hostname-based tags

**Service Exposure:**
Each service gets a dedicated tailscale serve endpoint:

```bash
# Cockpit (host management)
sudo tailscale serve --service=svc:cockpit-$(hostname -f) --https=443 127.0.0.1:9090

# Agent Zero
sudo tailscale serve --service=svc:a0-$(hostname -f) --https=443 127.0.0.1:50080

# Hermes Agent
sudo tailscale serve --service=svc:hermes-$(hostname -f) --https=443 127.0.0.1:50081

# Grafana
sudo tailscale serve --service=svc:grafana-$(hostname -f) --https=443 127.0.0.1:3000
```

### 6.2 AWS Security Model

- **No Public IP:** Instance has no public IP (or if required for VPC endpoints, locked by security group)
- **Security Group:** Outbound-only (HTTPS to S3, tailscale UDP)
- **No Inbound Rules:** All access via tailnet

### 6.3 Tailscale ACLs

Tag-based access control:
```json
{
  "tagOwners": {
    "tag:agent-host": ["autogroup:owner"],
    "tag:agent-admin": ["autogroup:owner"]
  },
  "acls": [
    {
      "action": "accept",
      "src": ["tag:agent-admin"],
      "dst": ["tag:agent-host:*"]
    },
    {
      "action": "accept",
      "src": ["autogroup:member"],
      "dst": ["tag:agent-host:443"]
    }
  ]
}
```

### 6.4 Host Hardening

- **SSH:** Key-only, tailnet-only access, password auth disabled
- **Firewalld:** Block all ports except localhost-bound services
- **Auto-updates:** uCore/Fedora CoreOS handles OS updates automatically
- **Podman:** Rootless containers where possible

### 6.5 SSH Access

```bash
# Via tailnet only
ssh core@hostname.tailnet-name.ts.net

# Or use tailscale ssh
tailscale ssh core@hostname
```

---

## 7. Monitoring Stack

### 7.1 Architecture

Both run as podman containers managed by podman-compose:

**Prometheus:**
- Image: `docker.io/prom/prometheus:latest`
- Port: `127.0.0.1:9090` (tailscale-exposed)
- Config: `/data/prometheus/prometheus.yml`
- Data: `/data/prometheus/data` (backed up to S3)
- Scrapes: node_exporter, cadvisor, agent metrics

**Grafana:**
- Image: `docker.io/grafana/grafana:latest`
- Port: `127.0.0.1:3000` (tailscale-exposed)
- Config: `/data/grafana/` (config-as-code)
- Data: SQLite DB in `/data/grafana/data`

**node_exporter:**
- Runs on host to expose CPU, memory, disk, network metrics
- Port: `127.0.0.1:9100`

### 7.2 Metrics Collected

| Metric Source | What We Track |
|--------------|---------------|
| node_exporter | CPU, memory, disk I/O, network I/O, load average |
| cadvisor | Container CPU, memory, network per container |
| Prometheus self | Scraping health, storage usage |
| Agent endpoints | Model usage, request counts, response times (if available) |

### 7.3 Backup Strategy

- Prometheus data: Daily snapshot to S3 (time-series data is recreatable)
- Grafana dashboards: Config-as-code in git, restored on boot
- Grafana DB: Backed up with standard data sync

### 7.4 Access

- Grafana: `https://grafana-<hostname>.tailnet-name.ts.net`
- Prometheus: `https://prometheus-<hostname>.tailnet-name.ts.net` (optional)

---

## 8. Agent Configuration

### 8.1 Configurable Agent List

Agents defined in Open Tofu variables:

```hcl
variable "agents" {
  type = list(object({
    name      = string
    image     = string
    port      = number
    data_path = string
    env_vars  = map(string)
  }))
  
  default = [
    {
      name      = "agent-zero"
      image     = "ghcr.io/agent0ai/agent-zero:latest"
      port      = 50080
      data_path = "/data/agents/agent-zero"
      env_vars  = {}
    },
    {
      name      = "hermes"
      image     = "ghcr.io/nousresearch/hermes-agent:latest"
      port      = 50081
      data_path = "/data/agents/hermes"
      env_vars  = {}
    }
  ]
}
```

### 8.2 Podman-Compose Configuration

```yaml
version: '3.8'

services:
  agent-zero:
    image: ghcr.io/agent0ai/agent-zero:latest
    ports:
      - "127.0.0.1:50080:50080"
    volumes:
      - /data/agents/agent-zero:/app/data:Z
    env_file:
      - /run/secrets/agent-zero.env
    secrets:
      - agent_zero_api_key
    restart: unless-stopped

  hermes:
    image: ghcr.io/nousresearch/hermes-agent:latest
    ports:
      - "127.0.0.1:50081:50081"
    volumes:
      - /data/agents/hermes:/app/data:Z
    env_file:
      - /run/secrets/hermes.env
    secrets:
      - hermes_api_key
    restart: unless-stopped

  prometheus:
    image: docker.io/prom/prometheus:latest
    ports:
      - "127.0.0.1:9090:9090"
    volumes:
      - /data/prometheus/prometheus.yml:/etc/prometheus/prometheus.yml:Z
      - /data/prometheus/data:/prometheus:Z
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.path=/prometheus'
    restart: unless-stopped

  grafana:
    image: docker.io/grafana/grafana:latest
    ports:
      - "127.0.0.1:3000:3000"
    volumes:
      - /data/grafana:/var/lib/grafana:Z
    environment:
      - GF_SECURITY_ADMIN_PASSWORD__FILE=/run/secrets/grafana-admin-password
    restart: unless-stopped

secrets:
  agent_zero_api_key:
    file: /run/secrets/agent-zero-api-key
  hermes_api_key:
    file: /run/secrets/hermes-api-key
  grafana_admin_password:
    file: /run/secrets/grafana-admin-password
```

### 8.3 Multiple Instances Support

The list-based config naturally supports:
- Multiple instances of the same agent (different ports)
- Different agents entirely
- Easy addition/removal without code changes

---

## 9. Secrets Management

### 9.1 Why SSM Parameter Store

| Feature | Secrets Manager | SSM Parameter Store |
|---------|----------------|---------------------|
| Cost | $0.40/secret/month | Free (Standard tier) |
| Encryption | KMS | KMS (SecureString) |
| API calls | Chargeable | Free (Standard tier) |
| **Best for** | High-frequency rotation | Static config, API keys |

### 9.2 SSM Parameter Structure

```
/agents/agent-zero/openai_api_key    (SecureString)
/agents/hermes/api_key               (SecureString)
/infrastructure/tailscale/auth_key   (SecureString)
/monitoring/grafana/admin_password   (SecureString)
```

### 9.3 Secret Retrieval at Boot

```bash
# In bootstrap.sh
mkdir -p /run/secrets
chmod 700 /run/secrets

# Fetch agent secrets
for agent in agent-zero hermes; do
    /usr/local/bin/distrobox enter awscli -- \
        aws ssm get-parameter \
            --name "/agents/$agent/env" \
            --with-decryption \
            --query Parameter.Value \
            --output text > "/run/secrets/$agent.env"
    chmod 600 "/run/secrets/$agent.env"
done
```

### 9.4 IAM Policy

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["ssm:GetParameter", "ssm:GetParameters"],
      "Resource": [
        "arn:aws:ssm:*:*:parameter/agents/*",
        "arn:aws:ssm:*:*:parameter/infrastructure/*",
        "arn:aws:ssm:*:*:parameter/monitoring/*"
      ]
    },
    {
      "Effect": "Allow",
      "Action": ["kms:Decrypt"],
      "Resource": "arn:aws:kms:*:*:key/*"
    }
  ]
}
```

---

## 10. Host Bootstrap (Ignition)

### 10.1 Butane to Ignition

The bootstrap uses Fedora CoreOS native Ignition via Butane. Template variables (e.g., `${tailscale_magic_dns}`, `${hostname}`, `${backup_bucket}`) are substituted by Open Tofu before transpilation.

**Example:**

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

### 10.2 Bootstrap Script

```bash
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

for agent in agent-zero hermes; do
    /usr/local/bin/distrobox enter awscli -- \
        aws ssm get-parameter \
            --name "/agents/$agent/env" \
            --with-decryption \
            --query Parameter.Value \
            --output text > "/run/secrets/$agent.env"
    chmod 600 "/run/secrets/$agent.env"
done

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
```

### 10.3 Home Directory Setup

```bash
# In bootstrap.sh, after tailscale setup
sudo -u core bash << 'INNEREOF'
    mkdir -p ~/git
    cd ~/git
    git clone https://github.com/majjhima/ucore-dotfiles.git
    cd ucore-dotfiles
    ./install.sh
INNEREOF
```

**Note:** Shell is already set to zsh in the passwd section, so no `chsh` needed.

---

## 11. Open Tofu Module Structure

```
infrastructure/
├── modules/
│   ├── vpc/                    # VPC, subnets, IGW (or use default VPC)
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   ├── compute/                # EC2, IAM, security groups, launch template
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   ├── storage/                # S3 bucket, lifecycle rules
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   ├── secrets/                # SSM parameters
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   └── monitoring/             # CloudWatch log group
│       ├── main.tf
│       ├── variables.tf
│       └── outputs.tf
├── environments/
│   └── aws/
│       ├── main.tf             # Root module - composes all modules
│       ├── variables.tf
│       ├── outputs.tf
│       └── terraform.tfvars    # Gitignored - contains secrets
└── butane/
    ├── butane-config.yaml.tmpl # Template with Terraform variables
    └── ignition.json           # Generated output
```

### 11.1 Multi-Provider Considerations

While starting with AWS, the module design should support future portability:
- `modules/compute/` abstracts EC2-specific details
- `modules/storage/` abstracts S3
- Future modules: `compute-libvirt`, `storage-minio`, etc.
- Same interface, different implementations

---

## 12. CI/CD — Deferred to Phase 2

### 12.1 Phase 1 (Manual)

Local `tofu apply` from dev container:
- Developer runs `tofu plan` and `tofu apply` locally
- Review changes before applying
- State stored in S3 backend (configure in `main.tf`)

### 12.2 Phase 2 (Automated)

**Options to Evaluate:**

**GitHub Actions:**
- Native GitHub integration
- Free for public repos
- Simple workflow: `checkout` → `setup-tofu` → `plan` → `apply`

**Dagger:**
- Reproducible pipelines in Go/Python
- Works locally and in any CI
- Vendor-neutral
- More complex setup but portable

**Decision:** Defer to Phase 2 after infrastructure is stable.

---

## 13. Cost Estimate

| Component | Monthly Cost (100GB data) |
|-----------|------------------------|
| EC2 SPOT (m6i.large, ~70% savings) | ~$30-40 |
| EBS (20GB gp3 root) | ~$1.60 |
| S3 Standard (100GB) | ~$2.30 |
| S3 PUT requests | ~$0.50 |
| SSM Parameter Store | Free |
| CloudWatch Logs | ~$0.50-1.00 |
| Tailscale (Personal Pro) | ~$0 (free for personal use) |
| **Total** | **~$35-45/month** |

**Optimization Options:**
- Use smaller instance type initially (t3.medium: ~$15-20/month SPOT)
- S3 Intelligent-Tiering for automatic cost optimization
- Shutdown instance when not in use (data preserved in S3)

---

## 14. Error Handling and Recovery

### 14.1 Failure Scenarios

| Scenario | Detection | Recovery |
|----------|-----------|----------|
| SPOT interruption | AutoScaling termination notice | New instance launched, data restored from S3 |
| Container crash | Systemd restart policy | Automatic restart by systemd |
| Data corruption | Manual or monitoring alert | Restore from S3 version |
| Tailscale disconnect | Health check | Restart tailscale service |
| Bootstrap failure | systemd status | Manual intervention, logs in journalctl |

### 14.2 Health Checks

- Systemd service status for all containers
- Prometheus alerting rules (Phase 2)
- CloudWatch alarm for instance health (Phase 2)

---

## 15. Testing Strategy

### 15.1 Local Testing

- Validate Butane config: `butane --strict butane-config.yaml`
- Test podman-compose locally: `podman-compose up -d`
- Test backup script: Run manually and verify S3 sync

### 15.2 Integration Testing

- Launch test instance with new Ignition config
- Verify all services start
- Verify tailscale connectivity
- Verify data backup and restore
- Verify monitoring dashboards

### 15.3 Disaster Recovery Testing

- Terminate SPOT instance
- Verify AutoScaling launches replacement
- Verify data is restored
- Verify services are accessible

---

## 16. Future Enhancements

### Phase 2 (Short Term)
- CI/CD pipeline (GitHub Actions or Dagger)
- Prometheus alerting rules
- CloudWatch Logs integration
- Custom uCore image with pre-layered packages

### Phase 3 (Medium Term)
- Multiple agent instances (horizontal scaling)
- Load balancer for agent endpoints
- Custom metrics and dashboards
- Automated secret rotation

### Phase 4 (Long Term)
- Multi-region deployment
- Multi-provider support (GCP, Azure, local)
- Kubernetes migration (if needed)
- Advanced monitoring (distributed tracing)

---

## 17. Open Questions and Decisions

| Question | Decision | Date |
|----------|----------|------|
| Open Tofu vs Terraform | Open Tofu | 2026-05-19 |
| Dagger vs GitHub Actions | Defer to Phase 2 | 2026-05-19 |
| Persistent EBS vs S3-only | S3-only | 2026-05-19 |
| Monitoring stack | Prometheus + Grafana | 2026-05-19 |
| Secrets storage | SSM Parameter Store | 2026-05-19 |
| Bootstrap method | Ignition (Butane) | 2026-05-19 |
| Container orchestration | Podman-compose | 2026-05-19 |
| Default shell | zsh (via Ignition passwd) | 2026-05-19 |
| AWS CLI installation | Distrobox container | 2026-05-19 |

---

## 18. Appendix

### 18.1 Reference Documentation

- [uCore Documentation](https://github.com/ublue-os/ucore)
- [Fedora CoreOS Bare Metal](https://docs.fedoraproject.org/en-US/fedora-coreos/bare-metal/)
- [Fedora CoreOS on AWS](https://docs.fedoraproject.org/en-US/fedora-coreos/provisioning-aws/)
- [Butane Specification](https://coreos.github.io/butane/specs/)
- [Agent Zero Docker](https://github.com/agent0ai/agent-zero)
- [Hermes Agent Docker](https://hermes-agent.nousresearch.com/docs/user-guide/docker)
- [Open Tofu Documentation](https://opentofu.org/docs/)
- [Podman Compose](https://github.com/containers/podman-compose)

### 18.2 Relevant Repositories

- [uCore Dotfiles](https://github.com/majjhima/ucore-dotfiles)
- [uBlue OS Image Template](https://github.com/ublue-os/image-template)

---

**Document Status:** Approved by user
**Next Step:** Write implementation plan using writing-plans skill
