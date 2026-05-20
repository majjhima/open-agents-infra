# Agent Context: open-agents-infra

## Project

**open-agents-infra** — Open source based infrastructure for hosting AI agents keeping security and cost control in the forefront.

Hosts containerized agentic AI services (Agent Zero and Hermes Agent) on AWS using cost-optimized EC2 SPOT instances.

## Key Technologies

- **IaC:** Open Tofu (community-governed, MPL-2.0, drop-in Terraform replacement)
- **OS:** uCore (Fedora CoreOS derivative)
- **Containers:** Podman + podman-compose
- **Networking:** Tailscale (VPN-only access, no public exposure)
- **Storage:** S3-only persistence (no persistent EBS)
- **Monitoring:** Prometheus + Grafana
- **Secrets:** SSM Parameter Store (SecureString)
- **Bootstrap:** Ignition via Butane

## AI Toolchain

- **Agent Zero** — Autonomous AI agent framework (multi-agent orchestration)
- **OpenCode** — AI-powered code editor
- **Deepseek v4** — Primary open-source LLM
- **Kimi K2.6** — Secondary open-source LLM
- **Venice.ai** — Private, unbiased inference API

## Constraints

- Open source first, avoid proprietary software
- Principal-level engineering standards
- YAGNI: start simple, evolve when needed
- Portable: should work on other providers beyond AWS
- Cost-conscious: SPOT instances, S3-only storage, free-tier services

## Region Requirements

- Minimum: 2 vCPU, 4 GB RAM (x86_64)
- Evaluating: US regions, Thailand (ap-southeast-1), Singapore (ap-southeast-2)
- TODO: Perform EC2 instance type analysis for cost/performance optimization

## Implementation Plan

See: `docs/superpowers/plans/2026-05-19-agentic-ai-infrastructure.md`

## Design Document

See: `docs/superpowers/specs/2026-05-19-agentic-ai-infrastructure-design.md`

## Dotfiles

User's uCore dotfiles: https://github.com/majjhima/ucore-dotfiles.git (public repo)
