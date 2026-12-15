#!/usr/bin/env bash
set -euo pipefail

echo "Running TARQIX ADK secret scan..."
if grep -rnE '(sk-[A-Za-z0-9]{20,}|AIza[0-9A-Za-z_-]{35}|ghp_[A-Za-z0-9]{36}|AKIA[0-9A-Z]{16})' Sources Tests Examples 2>/dev/null; then
  echo "ERROR: Potential secret detected!" >&2
  exit 1
fi
echo "Secret scan passed (0 findings)."
