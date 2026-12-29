#!/bin/bash
set -euo pipefail

BACKUP_BUCKET="${BACKUP_BUCKET:-}"

if [ -z "$BACKUP_BUCKET" ]; then
    echo "Error: BACKUP_BUCKET environment variable not set"
    exit 1
fi

echo "Starting incremental backup to s3://${BACKUP_BUCKET}/data/..."

find /data -mmin -5 -print0 | \
    xargs -0 -r /usr/local/bin/distrobox enter awscli -- \
    aws s3 sync /data "s3://${BACKUP_BUCKET}/data/" \
    --exclude "*/prometheus/data/*" \
    --exclude "*/tmp/*"

echo "Backup complete"
