# fluxionlab/headless

Platform-agnostic headless UI projections and reversible transaction models for MoonBit 1.0. Built strictly on `fluxionlab/delta` (`@delta`) as part of the FluxionLab **L2 cross-platform core**, providing `O(|Δ|)` `Virtualizer`, `TreeProjection`, `TableModel`, inverse-patch `HistoryStack`, and fine-grained `FormModel` across Web (`fluxionlab/facet`), Desktop (`macOS` + `Windows`), and Mobile (`fluxionlab/basis`).

- **Project Profile, Scope Whitelist/Blacklist & Milestones**: [`docs/agent-project-profile.md`](docs/agent-project-profile.md)
- **Cross-Repo L2/L3 Seam Contract**: [`docs/l2-architecture-and-seam-contract.md`](docs/l2-architecture-and-seam-contract.md)

## Quick Contract Check

```mbt check
///|
test "readme: virtual range and dual zero-leak diagnostics" {
  let range = @headless.compute_fixed_virtual_range(10_000, 32.0, 320.0, 160.0)
  assert_eq(range.start_index, 8)
  assert_eq(range.end_index, 17)
  let rt = @delta.Runtime::new()
  let tracker = @headless.new_tracker()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let email = @headless.new_field(
      rt,
      "",
      s => if s.is_empty() { Some("empty") } else { None },
      tracker~,
    )
    assert_eq(email.error.peek(), Some("empty"))
    email.value.set("dev@fluxionlab.io")
    assert_true(email.dirty.peek())
    email.commit_initial()
    assert_false(email.dirty.peek())
  })
  scope.dispose()
  assert_true(tracker.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
```
