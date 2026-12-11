# AGENTS.md — `fluxionlab/headless`

Authoritative project profile, architectural invariants, whitelist/blacklist scope boundaries, package boundaries, and test gates live in [`docs/agent-project-profile.md`](docs/agent-project-profile.md) and the cross-repo L2/L3 seam specification [`docs/l2-architecture-and-seam-contract.md`](docs/l2-architecture-and-seam-contract.md). Read both first before making design or code changes.

## MoonBit 1.0 Conventions

- `moon.mod` sets `source = "src"`:
  - `src/` is the root facade package (`fluxionlab/headless`).
  - `src/<subpkg>/` defines sub-packages (`fluxionlab/headless/<subpkg>`), each containing its own `moon.pkg`, source `.mbt` files, blackbox tests (`*_test.mbt`), whitebox tests (`*_wbtest.mbt`), and generated interface `pkg.generated.mbti`.
- Separate top-level items with `///|` block markers.
- Never hand-edit `*.mbti` files; run `moon info -p fluxionlab/headless && moon fmt ./src` after code changes and verify `pkg.generated.mbti` diffs.
- Keep 100% pure MoonBit across all packages (only depend on `fluxionlab/delta`; zero DOM, layout, scene-graph, or OS FFI imports). Before finishing any step or milestone, run `bash scripts/ci.sh` (must pass across `native`, `js`, and `wasm-gc` with zero warnings).
- Upstream `../delta` (`/Users/draco/Work/fluxionlab/delta`) is **strictly read-only**; never modify files outside this repository.
