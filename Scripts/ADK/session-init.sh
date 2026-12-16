#!/usr/bin/env bash
set -euo pipefail

echo "=== TARQIX ADK Session Initialization ==="
echo "Branch: $(git branch --show-current)"
echo "HEAD:   $(git rev-parse --short HEAD)"
swift --version
echo "Working tree:"
git status --short
