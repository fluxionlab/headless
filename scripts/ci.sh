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

echo "==> [0/6] Ensuring local workspace dependencies (.deps/delta)..."
bash scripts/ensure-deps.sh "$ROOT_DIR"

echo "==> [1/6] Checking formatting (moon fmt --check ./src)..."
moon fmt --check ./src

echo "==> [2/6] Updating & verifying package interfaces (.mbti)..."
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

echo "==> [3/6] Typechecking all packages & README doctests across targets..."
moon check --deny-warn --target native "${PKGS[@]}" README.mbt.md
moon check --deny-warn --target js "${PKGS[@]}" README.mbt.md
moon check --deny-warn --target wasm-gc "${PKGS[@]}" README.mbt.md

echo "==> [4/6] Running test suite on native backend..."
moon test --target native "${PKGS[@]}" README.mbt.md

echo "==> [5/6] Running test suite on js backend..."
moon test --target js "${PKGS[@]}" README.mbt.md

echo "==> [6/6] Running test suite on wasm-gc backend..."
moon test --target wasm-gc "${PKGS[@]}" README.mbt.md

if git -C .deps/delta rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  if ! git -C .deps/delta diff --exit-code >/dev/null 2>&1; then
    echo "error: upstream .deps/delta working tree was unexpectedly modified!" >&2
    exit 1
  fi
fi

echo "==> All CI gates passed."
