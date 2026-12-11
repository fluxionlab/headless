#!/usr/bin/env bash
set -euo pipefail

TARGET_ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
mkdir -p "$TARGET_ROOT/.deps"

if [[ -n "${DELTA_DIR:-}" ]]; then
  if [[ ! -f "${DELTA_DIR}/moon.mod" ]]; then
    echo "error: DELTA_DIR='${DELTA_DIR}' does not contain moon.mod" >&2
    exit 1
  fi
  ln -sfn "$(cd "$DELTA_DIR" && pwd)" "$TARGET_ROOT/.deps/delta"
  exit 0
fi

if [[ -d "$TARGET_ROOT/.deps/delta" && -f "$TARGET_ROOT/.deps/delta/moon.mod" ]]; then
  exit 0
fi

DELTA_SRC=""
if [[ -f "$TARGET_ROOT/../delta/moon.mod" ]]; then
  DELTA_SRC="$(cd "$TARGET_ROOT/../delta" && pwd)"
elif git -C "$TARGET_ROOT" rev-parse --git-common-dir >/dev/null 2>&1; then
  COMMON_GIT_DIR="$(cd "$TARGET_ROOT" && cd "$(git rev-parse --git-common-dir)" && pwd)"
  MAIN_REPO_PARENT="$(cd "$COMMON_GIT_DIR/../.." && pwd)"
  if [[ -f "$MAIN_REPO_PARENT/delta/moon.mod" ]]; then
    DELTA_SRC="$MAIN_REPO_PARENT/delta"
  fi
fi

if [[ -z "$DELTA_SRC" ]]; then
  echo "error: cannot locate fluxionlab/delta checkout (set DELTA_DIR or clone fluxionlab/delta as ../delta)" >&2
  exit 1
fi

ln -sfn "$DELTA_SRC" "$TARGET_ROOT/.deps/delta"
