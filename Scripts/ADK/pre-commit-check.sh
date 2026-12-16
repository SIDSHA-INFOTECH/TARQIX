#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
"${SCRIPT_DIR}/secret-scan.sh"
"${SCRIPT_DIR}/architecture-boundary-check.sh"

echo "Checking SPDX-License-Identifier headers..."
missing=0
while IFS= read -r -d '' file; do
  if ! grep -q "SPDX-License-Identifier: GPL-3.0-only" "$file"; then
    echo "Missing GPL-3.0-only header: $file" >&2
    missing=$((missing + 1))
  fi
done < <(find Sources Tests Examples/TarqixAI/Sources -name "*.swift" -print0)

if [ "$missing" -gt 0 ]; then
  echo "ERROR: $missing Swift file(s) missing SPDX header." >&2
  exit 1
fi
echo "Pre-commit ADK checks passed."
