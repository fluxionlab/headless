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

CANDIDATES=(
  "$TARGET_ROOT/../delta"
  "$TARGET_ROOT/../delta/main"
  "$TARGET_ROOT/../../delta"
  "$TARGET_ROOT/../../delta/main"
)

if git -C "$TARGET_ROOT" rev-parse --git-common-dir >/dev/null 2>&1; then
  COMMON_GIT_DIR="$(cd "$TARGET_ROOT" && cd "$(git rev-parse --git-common-dir)" && pwd)"
  HUB_OR_REPO_PARENT="$(cd "$COMMON_GIT_DIR/../.." && pwd)"
  CANDIDATES+=(
    "$HUB_OR_REPO_PARENT/delta"
    "$HUB_OR_REPO_PARENT/delta/main"
  )
fi

DELTA_SRC=""
for candidate in "${CANDIDATES[@]}"; do
  if [[ -f "$candidate/moon.mod" ]]; then
    DELTA_SRC="$(cd "$candidate" && pwd)"
    break
  fi
done

if [[ -z "$DELTA_SRC" ]]; then
  echo "error: cannot locate fluxionlab/delta checkout (set DELTA_DIR or place delta as sibling in workspace/hub)" >&2
  exit 1
fi

ln -sfn "$DELTA_SRC" "$TARGET_ROOT/.deps/delta"
