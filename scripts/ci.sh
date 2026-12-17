#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.moon/bin:$PATH"
if ! command -v node >/dev/null 2>&1 && [[ -d "$HOME/.nvm/versions/node" ]]; then
  LATEST_NODE_DIR="$(find "$HOME/.nvm/versions/node" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
  if [[ -n "$LATEST_NODE_DIR" ]]; then
    export PATH="$LATEST_NODE_DIR/bin:$PATH"
  fi
fi

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$ROOT_DIR"

PKGS=()
while IFS= read -r pkg_file; do
  PKGS+=("$(dirname "$pkg_file")")
done < <(find ./src -name "moon.pkg" | sort)

echo "==> [0/7] Ensuring local workspace dependencies (.deps/delta)..."
bash scripts/ensure-deps.sh "$ROOT_DIR"

echo "==> [1/7] Checking src/README.mbt.md consistency with README.mbt.md..."
if [[ ! -f README.mbt.md || ! -r README.mbt.md ]]; then
  echo "error: README.mbt.md is missing or unreadable." >&2
  exit 1
fi
if [[ ! -L src/README.mbt.md ]]; then
  if [[ -e src/README.mbt.md ]]; then
    echo "error: src/README.mbt.md must be a symlink to ../README.mbt.md (found non-symlink). Fix with: ln -sfn ../README.mbt.md src/README.mbt.md" >&2
  else
    echo "error: src/README.mbt.md is missing. Fix with: ln -sfn ../README.mbt.md src/README.mbt.md" >&2
  fi
  exit 1
fi
README_LINK_TARGET="$(readlink src/README.mbt.md || true)"
if [[ "$README_LINK_TARGET" != "../README.mbt.md" ]]; then
  echo "error: src/README.mbt.md symlink target must be '../README.mbt.md' (got '${README_LINK_TARGET}'). Fix with: ln -sfn ../README.mbt.md src/README.mbt.md" >&2
  exit 1
fi
if [[ ! -f src/README.mbt.md || ! -r src/README.mbt.md ]] || ! cmp -s README.mbt.md src/README.mbt.md; then
  echo "error: src/README.mbt.md is broken or drifted from README.mbt.md. Fix with: ln -sfn ../README.mbt.md src/README.mbt.md" >&2
  exit 1
fi

echo "==> [2/7] Checking formatting (moon fmt --check ./src README.mbt.md)..."
moon fmt --check ./src README.mbt.md

echo "==> [3/7] Updating & verifying package interfaces (.mbti)..."
moon info "${PKGS[@]}"
UNTRACKED_MBTI="$(git ls-files --others --exclude-standard -- 'src/*.mbti' 'src/**/*.mbti')"
if ! git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti' || [[ -n "$UNTRACKED_MBTI" ]]; then
  echo "error: .mbti interface files under src/ are out of date or untracked. Run 'bash scripts/update-mbti.sh' and commit the updated .mbti files." >&2
  if [[ -n "$UNTRACKED_MBTI" ]]; then
    echo "untracked .mbti files:" >&2
    echo "$UNTRACKED_MBTI" >&2
  fi
  exit 1
fi

echo "==> [4/7] Typechecking all packages & README doctests across targets..."
moon check --deny-warn --target native "${PKGS[@]}" README.mbt.md
moon check --deny-warn --target js "${PKGS[@]}" README.mbt.md
moon check --deny-warn --target wasm-gc "${PKGS[@]}" README.mbt.md

echo "==> [5/7] Running test suite on native backend..."
moon test --target native "${PKGS[@]}" README.mbt.md

echo "==> [6/7] Running test suite on js backend..."
moon test --target js "${PKGS[@]}" README.mbt.md

echo "==> [7/7] Running test suite on wasm-gc backend..."
moon test --target wasm-gc "${PKGS[@]}" README.mbt.md

if git -C .deps/delta rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  if ! git -C .deps/delta diff --exit-code >/dev/null 2>&1; then
    echo "error: upstream .deps/delta working tree was unexpectedly modified!" >&2
    exit 1
  fi
fi

echo "==> All CI gates passed."
