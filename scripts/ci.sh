#!/usr/bin/env bash
set -euo pipefail

if [[ -d "$HOME/.nvm/versions/node" ]]; then
  LATEST_NODE_BIN="$HOME/.nvm/versions/node/$(ls "$HOME/.nvm/versions/node" | tail -n 1)/bin"
  export PATH="$HOME/.moon/bin:$LATEST_NODE_BIN:$PATH"
else
  export PATH="$HOME/.moon/bin:$PATH"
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
if ! git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'; then
  echo "error: .mbti interface files under src/ are out of date. Run 'moon info -p fluxionlab/headless && moon fmt ./src' and commit the updated .mbti files." >&2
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

echo "==> All headless CI gates passed."
