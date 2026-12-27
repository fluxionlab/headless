<h1 align="center">headless</h1>

<p align="center"><strong>The hard parts of a UI, without the UI.</strong></p>

<p align="center">
  Huge lists, trees, text editing, undo and popovers for MoonBit.<br>
  You bring the look. headless brings the logic.
</p>

<p align="center">
  <a href="#see-it-work">See it work</a> ·
  <a href="#get-started">Get started</a> ·
  <a href="src/guide.mbt.md">Guide</a>
</p>

---

Some parts of an interface look simple and eat weeks. A long list whose rows have different heights. A cursor that must not land in the middle of an emoji. A menu that opens off the edge of the screen. An undo that takes back one letter at a time.

headless solves those once, as plain functions and data structures. It renders nothing, so it fits whatever you already draw with.

## See it work

```mbt check
///|
test "readme: long lists, real text, and popovers that fit" {
  // Which rows are on screen? 100,000 rows, any of which can change height.
  let rows = @headless.FenwickSizes::from_sizes(Array::make(100000, 24.0))
  assert_true(rows.set_size(0, 80.0))
  let (first, last) = rows.visible_range(50000.0, 600.0)
  assert_true(last - first < 30)

  // A family emoji is one character to a person, so it is one step here.
  assert_eq(@headless.grapheme_count("Hi 👩‍👩‍👧‍👦"), 4)

  // No room below the button? The menu opens above it.
  let menu = @headless.compute_overlay_layout(
    @headless.OverlayRect::new(20.0, 270.0, 80.0, 24.0),
    @headless.OverlaySize::new(140.0, 80.0),
    @headless.OverlayRect::new(0.0, 0.0, 400.0, 300.0),
    placement=@headless.OverlayPlacement::BottomStart,
  )
  assert_eq(menu.resolved_placement, @headless.OverlayPlacement::TopStart)
}
```

## What's in the box

| You're building | headless gives you |
| --- | --- |
| **A long list or table** | Which rows are visible, fast, even when every row has its own height. The view doesn't jump when a row above it grows. |
| **A list that changes** | What to add, move and remove, matched by key, so rows keep their state when they are reordered. |
| **A file tree or outline** | Expand and collapse as a flat list of visible rows, updated in place. |
| **A text field or editor** | Cursor movement, word selection and safe edits for emoji, accents, and Chinese, Japanese and Korean text. |
| **Undo and redo** | A history that groups fast typing into one step and lets go of its memory when the view closes. |
| **Menus, tooltips, popovers** | Twelve placements that flip, shift or shrink to stay on screen, including on a second monitor. |

Take the whole box, or import only the piece you need.

## Why you'll like it

- **Fits any renderer.** No DOM, no widgets, no platform code. The same logic runs in native, JavaScript and WebAssembly builds.
- **Proven in real apps.** These pieces came out of [prism](https://github.com/fluxionlab/prism) on the desktop and [basis](https://github.com/fluxionlab/basis) on mobile, and both run on them today.
- **Easy to test.** Numbers in, numbers out. No screen required.

## Get started

You need the [MoonBit toolchain](https://www.moonbitlang.com/download/). headless is not on mooncakes.io yet, so add it and its state library, [delta](https://github.com/fluxionlab/delta), to your project as local checkouts:

```bash
git clone https://github.com/fluxionlab/headless deps/headless
git clone https://github.com/fluxionlab/delta deps/delta
```

Create `moon.work` next to your `moon.mod`:

```text
members = [
  ".",
  "deps/headless",
  "deps/delta",
]
```

Add the dependencies to `moon.mod`, and `"fluxionlab/headless"` and `"fluxionlab/delta"` to the imports in your `moon.pkg`:

```text
import {
  "fluxionlab/headless@0.1.0",
  "fluxionlab/delta@0.1.0",
}
```

The [guide](src/guide.mbt.md) lists every module and shows all of them working together.

## Good to know

There is no form-validation module, on purpose: a MoonBit struct with [delta](https://github.com/fluxionlab/delta) values already does that job. Version 0.1.0, so the API can still change before 1.0. [Issues](https://github.com/fluxionlab/headless/issues) are welcome.

## Part of FluxionLab

One language, [MoonBit](https://www.moonbitlang.com), from the database to the screen. Each project works on its own.

| Project | What it gives you |
| --- | --- |
| [delta](https://github.com/fluxionlab/delta) | State that updates itself, for values and collections |
| [facet](https://github.com/fluxionlab/facet) | Web apps, without a virtual DOM |
| [basis](https://github.com/fluxionlab/basis) | iOS and Android apps with real native views |
| [prism](https://github.com/fluxionlab/prism) | macOS and Windows desktop apps |
| [axiom](https://github.com/fluxionlab/axiom) | Backends: declare the business rules, keep the data right |
| [layout](https://github.com/fluxionlab/layout) | Flexbox and Grid anywhere, no browser needed |
| [locus](https://github.com/fluxionlab/locus) | 2D scenes that redraw only what changed |
| **headless** (you are here) | The hard logic behind lists, trees, text and popovers |
| [facet-benchmark](https://github.com/fluxionlab/facet-benchmark) | facet measured against Solid, Vue and Svelte |

## License

Apache-2.0
