#!/usr/bin/env bash
set -euo pipefail

echo "Checking TARQIX architecture boundaries..."
violations=0

# Core/runtime targets must never import SwiftUI or reintroduce llama.cpp/GGUF
for dir in Sources/TarqixCore Sources/TarqixTools Sources/TarqixLocal Sources/TarqixHarness Sources/TarqixAgents Sources/TarqixKit; do
  if [ -d "$dir" ]; then
    if grep -rn "import SwiftUI" "$dir" >/dev/null 2>&1; then
      echo "ERROR: Forbidden 'import SwiftUI' in $dir" >&2
      violations=$((violations + 1))
    fi
    if grep -rni "llama\.cpp\|gguf" "$dir" >/dev/null 2>&1; then
      echo "ERROR: Forbidden llama.cpp/GGUF reference in $dir" >&2
      violations=$((violations + 1))
    fi
  fi
done

if [ "$violations" -gt 0 ]; then
  echo "ERROR: $violations architecture boundary violation(s) found." >&2
  exit 1
fi
echo "Architecture boundary checks passed."
