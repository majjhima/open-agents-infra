#!/bin/bash
set -euo pipefail

echo "Setting up AWS CLI distrobox..."

if ! command -v distrobox &> /dev/null; then
    echo "distrobox not found. Installing..."
    echo "Please ensure distrobox is installed via rpm-ostree"
    exit 1
fi

if ! distrobox list | grep -q "awscli"; then
    distrobox create --name awscli --image amazon/aws-cli:latest
    echo "AWS CLI distrobox created"
else
    echo "AWS CLI distrobox already exists"
fi

echo "AWS CLI setup complete"
