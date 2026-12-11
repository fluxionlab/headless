#!/usr/bin/env bash
set -euo pipefail

TARGET_ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
mkdir -p "$TARGET_ROOT/.deps"

if [[ -d "$TARGET_ROOT/.deps/delta" && -f "$TARGET_ROOT/.deps/delta/moon.mod" ]]; then
  exit 0
fi

DELTA_SRC=""
if [[ -n "${DELTA_DIR:-}" && -f "${DELTA_DIR}/moon.mod" ]]; then
  DELTA_SRC="$(cd "$DELTA_DIR" && pwd)"
elif [[ -f "$TARGET_ROOT/../delta/moon.mod" ]]; then
  DELTA_SRC="$(cd "$TARGET_ROOT/../delta" && pwd)"
elif [[ -f "/Users/draco/Work/fluxionlab/delta/moon.mod" ]]; then
  DELTA_SRC="/Users/draco/Work/fluxionlab/delta"
elif [[ -f "/Users/camus/Work/fluxionlab/delta/moon.mod" ]]; then
  DELTA_SRC="/Users/camus/Work/fluxionlab/delta"
else
  echo "error: cannot locate fluxionlab/delta checkout (checked \$DELTA_DIR, ../delta, /Users/draco/Work/fluxionlab/delta)" >&2
  exit 1
fi

ln -sfn "$DELTA_SRC" "$TARGET_ROOT/.deps/delta"
