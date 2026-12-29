#!/bin/bash
set -euo pipefail

TAILSCALE_DNS="${1:-""}"
BACKUP_BUCKET="${2:-""}"
HOSTNAME="${3:-agent-host}"

if [ -z "$TAILSCALE_DNS" ] || [ -z "$BACKUP_BUCKET" ]; then
    echo "Usage: $0 <tailscale_dns_suffix> <backup_bucket> [hostname]"
    echo "Example: $0 ts.net my-backup-bucket"
    exit 1
fi

TEMPLATE="infrastructure/butane/butane-config.yaml.tmpl"
OUTPUT="infrastructure/butane/ignition.json"

sed -e 's/\\${tailscale_magic_dns}/'"${TAILSCALE_DNS}"'/g' \
    -e 's/\\${hostname}/'"${HOSTNAME}"'/g' \
    -e 's/\\${backup_bucket}/'"${BACKUP_BUCKET}"'/g' \
    "$TEMPLATE" | butane --strict -o "$OUTPUT"

echo "Generated Ignition config: $OUTPUT"
