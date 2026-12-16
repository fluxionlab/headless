# headless-overlay-geom 设计文档

```text
status: 实现中
design-round: 0/3
cycle: 0/3
current-milestone: M-01
milestones: 0/3
risks: 0/2
progress: remaining-milestones(down): 3
reentries: 0
next-step: M-01-S1：竖切核心实现（src/overlay 零依赖值类型、12 方位翻转/最大空间择优/负坐标安全钳制/箭头定位、.mbti 生成与三后端核心单测，退休 R-01/R-02）
```

## 1. 背景与基线

- **任务定位**：在 `fluxionlab/headless` 的 `src/overlay/`（包 `fluxionlab/headless/overlay`，零外部包依赖）实现跨 Web（`facet`）、Desktop（`prism`）、Mobile（`basis`）三端 100% 同构的 12 方位锚定浮层视口翻转、非对称安全边距钳制、两侧溢出最大空间择优与指示箭头定位纯 `Double` 几何算法。
- **Git 基线**（证据：`docs/headless-overlay-geom/evidence/d0/baseline.txt`）：
  - 分支：`headless-overlay-geom`（隔离 worktree `/Users/draco/Work/fluxionlab/headless/headless-overlay-geom`）
  - 起点提交：`9849ed23b9c75a3a6da93eb817829e4e5a8b15cd`（与 `origin/main` 相同）
  - 初始工作树：无已跟踪文件修改；仅新增 `docs/headless-overlay-geom/`
  - 工具链：`moon 0.1.20261207 (454d7df 2026-12-07)`；`gh` 已登录账号 `sskyy`，`origin` 可达
- **基线切片运行与实测单位成本**（证据：`docs/headless-overlay-geom/evidence/d0/baseline.txt`）：
  - 首次全量 `bash scripts/ci.sh`：39/39 测试在 `native`、`js`、`wasm-gc` 三后端全部通过，0 警告、`.mbti` 零漂移、`.deps/delta` 零污染，耗时 `2496 ms`。
  - 连续 5 次暖缓存 `bash scripts/ci.sh` 耗时：`525 ms, 331 ms, 324 ms, 331 ms, 324 ms`，**中位耗时 331 ms**。
  - 零外部包依赖验证：既有子包 `src/utf16/moon.pkg` 无任何 `import`，被 `scripts/ci.sh` 的 `find ./src -name "moon.pkg"` 自动发现并在三后端 `--deny-warn` 全绿通过。
- **只读参考事实**：
  - `/Users/draco/Work/fluxionlab/prism/main/src/widgets/overlay.mbt`（L1–L389）包含基于 `@locus` 的早期 12 方位原型（均匀标量 `padding`、无 `FlipAxisPolicy`、无两侧溢出最大空间择优与 `max_size`、无指示箭头坐标）。本任务在 `src/overlay/` 中完全去耦外部依赖并补全上述全部能力。

## 2. 目标与完成定义

| 要求 | 对应核心目标 | 确立方式 |
|---|---|---|
| 核心目标 1 / `REQ-01` | 零依赖无 `NaN` 几何值类型体系（`OverlayRect`/`OverlaySize`/`OverlayEdges`/`OverlayPlacement`/`FlipAxisPolicy`/`OverlayLayoutResult`） | `bash scripts/ci.sh` 三后端 `--deny-warn` 编译与值类型构造/净化/自反性单测全绿；`src/overlay/moon.pkg` 无任何外部包依赖 |
| 核心目标 2 / `REQ-02` | 主轴碰撞翻转、策略控制与两侧空间均不足时的最大空间择优及 `max_size` 输出 | 三后端确定性单测覆盖全部 12 方位主轴翻转、`FlipAxisPolicy` 四种策略、两侧均溢出时严格大空间择优与平局保原侧、`max_size` 与钳制后 `rect` 尺寸精确一致 |
| 核心目标 2 / `REQ-03` | 交叉轴对齐/翻转、非对称 `OverlayEdges` 安全边距与多显示器负坐标视口精确钳制 | 三后端单测覆盖 `Start`/`Center`/`End` 交叉轴翻转、非对称安全边距与超量边距退化、`viewport = (-1920.0, -1080.0, 1920.0, 1080.0)` 与跨零点副屏零误拉回 `(0.0, 0.0)` |
| 核心目标 2 / `REQ-04` | 指示箭头局部坐标 `arrow_offset` 与重叠投影区间不变量 | 三后端单测覆盖垂直/水平主轴、居中对齐、偏移钳制、部分重叠、零宽点锚定、大 `arrow_padding` 与无重叠场景，断言有重叠时 `arrow_offset` 严格落在浮层与锚点的局部重叠投影区间内且在 `[0.0, cross_size]` 内 |
| 核心目标 1、2 / `REQ-05` | 全量 12 方位 × 四角/四边、极端数值与固定种子确定性随机模糊不变量测试矩阵 | `src/overlay/overlay_test.mbt` 与 `src/overlay/overlay_wbtest.mbt` 覆盖 12 方位四角四边穷举、2,000+ 组固定种子随机几何场景不变量（0 违反）及 `NaN`/`±Infinity`/负值/`-0.0`/亚正规数/`±1e308` 防御，三后端 100% 通过 |
| 核心目标 3 / `REQ-06` | 强隔离单向包边界、`pkg.generated.mbti` 零漂移与 PR+CI 合入 `main` | 目录边界命令确认仅触及 `src/overlay/` 与 `docs/headless-overlay-geom/`；`src/overlay/` 零 `extern` FFI 与零外部依赖；`bash scripts/ci.sh` 与 GitHub Actions（`ubuntu-latest` / `macos-latest`）全绿并经 `gh pr merge --merge` 合入 `main`；在 `origin/main` 干净克隆上通过 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` |

**完成定义**：核心目标 1、2、3 全部验收契约通过，风险清单 `R-01..R-02` 全部退休，里程碑 `M-01..M-03` 全部 `已完成`。

## 3. 决定登记

### D-01：零 `NaN` 值类型封装与数值净化规范
- **结论**：
  1. 公开净化辅助函数：
     - `pub fn sanitize_finite(value : Double, fallback~ : Double = 0.0) -> Double`：若 `value.is_nan() || value.is_inf()`，回退到经同一规则净化的 `fallback`（若 `fallback` 亦非有限则返回 `0.0`）；否则将 `-0.0` 归一化为 `+0.0` 并返回 `value`。
     - `pub fn sanitize_non_negative(value : Double) -> Double`：若 `value.is_nan() || value.is_inf() || value <= 0.0`，返回 `0.0`（同步消除 `-0.0`）；否则返回 `value`。
  2. `OverlayRect`、`OverlaySize`、`OverlayEdges` 均采用 `pub struct` + `priv` 字段（对外不可绕过构造器直接写字面量），派生 `#derive(Eq, Debug)`：
     - `OverlaySize::new(width : Double, height : Double)` 对两者执行 `sanitize_non_negative`。
     - `OverlayEdges::new(top~ : Double = 0.0, right~ : Double = 0.0, bottom~ : Double = 0.0, left~ : Double = 0.0)`、`OverlayEdges::all(value : Double)`、`OverlayEdges::symmetric(horizontal~ : Double = 0.0, vertical~ : Double = 0.0)`、`OverlayEdges::zero()` 对四边均执行 `sanitize_non_negative`。
     - `OverlayRect::new(x : Double, y : Double, width : Double, height : Double)` 对 `x, y` 执行 `sanitize_finite(..., fallback=0.0)`，对 `width, height` 执行 `sanitize_non_negative`；并做有限和防溢出保护（若 `x > 0.0 && (x + w).is_inf()` 则将 `w` 钳制为 `MAX_FINITE_DOUBLE - x`，`y + h` 同理，保证 `max_x()`、`max_y()`、`center_x()`、`center_y()` 恒有限无 `NaN`/`±Infinity`）。另提供 `OverlayRect::from_point(x : Double, y : Double)`、`OverlayRect::from_origin_size(x : Double, y : Double, size : OverlaySize)`、`OverlayRect::zero()`。
  3. 坐标系遵循 `docs/l2-architecture-and-seam-contract.md` §2：左上角原点 `(0.0, 0.0)`，`+X` 向右，`+Y` 向下；`center_x()` 用 `self.x + self.width * 0.5`（避免大坐标加法溢出），`OverlayLayoutResult` 所有 `Double` 字段均经有限值净化，结构上禁存 `NaN`/`±Infinity`/`-0.0`。
- **理由**：`priv` 字段 + 构造期净化从类型系统根源杜绝调用方注入 `NaN` 破坏 `Eq` 自反性与 `@delta` 相等性短路，且零运行时异常。
- **证据位置**：`docs/l2-architecture-and-seam-contract.md` §2、`src/fenwick/sanitize.mbt`。
- **被否替代方案**：`pub(all) struct` 暴露裸字段（允许外部构造 `{ x: 0.0 / 0.0, ... }` 违背「禁存 `NaN`」约束）；对非法数值调用 `abort`（违背 Q-04 非有限入参确定性防御要求）。
- **错了的返工后果**：低，仅限 `src/overlay/types.mbt` 与 `src/overlay/sanitize.mbt` 内部调整。

### D-02：`src/overlay/` 公开 API 命名与签名
- **结论**：
  - 枚举：
    - `#derive(Eq, Hash, Debug) pub(all) enum OverlayPlacement`：12 变体 `TopStart`、`TopCenter`、`TopEnd`、`BottomStart`、`BottomCenter`、`BottomEnd`、`LeftStart`、`LeftCenter`、`LeftEnd`、`RightStart`、`RightCenter`、`RightEnd`；方法 `flip_main(Self) -> Self`、`flip_cross(Self) -> Self`、`is_vertical_main(Self) -> Bool`、`is_horizontal_main(Self) -> Bool`、`OverlayPlacement::all() -> Array[OverlayPlacement]`。
    - `#derive(Eq, Hash, Debug) pub(all) enum FlipAxisPolicy`：4 变体 `None`、`MainOnly`、`CrossOnly`、`Both`；方法 `allows_main(Self) -> Bool`、`allows_cross(Self) -> Bool`。
  - 值类型：
    - `#derive(Eq, Debug) pub struct OverlaySize`：`new`、`zero`、`width`、`height`、`is_empty`。
    - `#derive(Eq, Debug) pub struct OverlayEdges`：`new`、`all`、`symmetric`、`zero`、`top`、`right`、`bottom`、`left`、`horizontal`、`vertical`。
    - `#derive(Eq, Debug) pub struct OverlayRect`：`new`、`from_point`、`from_origin_size`、`zero`、`x`、`y`、`width`、`height`、`size`、`min_x`、`min_y`、`max_x`、`max_y`、`center_x`、`center_y`、`is_empty`。
    - `#derive(Eq, Debug) pub struct OverlayLayoutResult`（只读公开字段，仅由包内求解器构造）：
      - `resolved_placement : OverlayPlacement`
      - `x : Double`（最终钳制后浮层左上角 X，与 `rect.x()` 一致）
      - `y : Double`（最终钳制后浮层左上角 Y，与 `rect.y()` 一致）
      - `rect : OverlayRect`（最终钳制后浮层矩形 `(x, y, clamped_w, clamped_h)`）
      - `max_size : OverlaySize`（所选主轴侧在安全视口内可用的最大宽高，供浮层内部滚动）
      - `flipped_main : Bool`
      - `flipped_cross : Bool`
      - `clamped_x : Bool`
      - `clamped_y : Bool`
      - `arrow_offset : Double`（相对浮层左上角在交叉轴上的局部坐标：垂直主轴为局部 X，水平主轴为局部 Y）
      - `arrow_in_overlap : Bool`（浮层与锚点在交叉轴是否存在非空重叠投影区间）
  - 求解入口：
    - `pub fn compute_overlay_layout(anchor : OverlayRect, overlay_size : OverlaySize, viewport : OverlayRect, placement~ : OverlayPlacement = BottomStart, main_offset~ : Double = 0.0, cross_offset~ : Double = 0.0, viewport_padding~ : OverlayEdges = OverlayEdges::zero(), flip~ : FlipAxisPolicy = Both, arrow_padding~ : Double = 0.0) -> OverlayLayoutResult`
    - `pub fn compute_overlay_layout_for_point(point_x : Double, point_y : Double, overlay_size : OverlaySize, viewport : OverlayRect, placement~ : OverlayPlacement = BottomStart, main_offset~ : Double = 0.0, cross_offset~ : Double = 0.0, viewport_padding~ : OverlayEdges = OverlayEdges::zero(), flip~ : FlipAxisPolicy = Both, arrow_padding~ : Double = 0.0) -> OverlayLayoutResult`（等价于 `anchor = OverlayRect::from_point(point_x, point_y)`，面向右键菜单等零面积点锚定）
- **理由**：与 Q-04 正文逐名对齐，同时兼容 `Q-05` 统一门面重导出；`pub struct`（非 `pub(all)`）让 `OverlayLayoutResult` 外部可直接只读访问字段（如 `res.resolved_placement`、`res.x`、`res.y`、`res.max_size`、`res.arrow_offset`）而不能绕过求解器伪造含 `NaN` 的结果；所有可选参数使用 MoonBit 1.0 `name~ : T = default` 具名默认语法，已在 `src/fenwick/scroll_anchor.mbt` 验证。
- **证据位置**：`docs/headless/headless.md` Q-04 正文、`src/fenwick/scroll_anchor.mbt` L30-L36、`src/undo/diagnostics.mbt` L8-L17。
- **被否替代方案**：引入配置结构体 `OverlayConfig` 强迫调用方多包一层构造（增加样板，且与 `prism` / `fenwick` 具名默认参数风格不一致）；省略 `rect` 或 `x`/`y` 之一（同时提供两者兼具直读坐标便利与矩形几何语义）。
- **错了的返工后果**：低，仅限 `src/overlay/` 及 `.mbti` 内部，在合入 `Q-05` 前零跨包影响。

### D-03：安全视口内缩、主轴翻转/最大空间择优与交叉轴钳制算法
- **结论**：
  1. **安全视口区间**（严格相对 `viewport.min/max`，全程不引用 `0.0` 原点，天然支持多显示器负坐标视口如 `(-1920.0, -1080.0, 1920.0, 1080.0)`）：
     - 水平方向：记 `vp_min_x = viewport.min_x()`、`vp_max_x = viewport.max_x()`、`vp_w = viewport.width()`；记 `pl = viewport_padding.left()`、`pr = viewport_padding.right()`。
       - 若 `pl + pr <= vp_w`（且 `pl + pr` 有限）：`safe_min_x = vp_min_x + pl`、`safe_max_x = vp_max_x - pr`、`safe_w = max(0.0, safe_max_x - safe_min_x)`。
       - 否则（安全边距超过视口宽度）：按比例缩放 `eff_left`（若 `pl + pr` 溢出 `+Inf`，取 `pl * 0.5 / (pl * 0.5 + pr * 0.5)`，否则 `pl / (pl + pr)`），令 `safe_min_x = vp_min_x + vp_w * ratio`、`safe_max_x = safe_min_x`、`safe_w = 0.0`。
     - 垂直方向 `[safe_min_y, safe_max_y]` 与 `safe_h` 完全对称。
  2. **主轴可用空间、翻转与最大空间择优**（以垂直主轴 `Top*`/`Bottom*` 为例，水平主轴 `Left*`/`Right*` 对称；`main_off = sanitize_finite(main_offset)`）：
     - 计算锚点两侧在安全视口内的可用主轴空间：
       - `avail_bottom = clamp(safe_max_y - (ay + ah + main_off), 0.0, safe_h)`（若减法溢出，按符号边界钳制至 `0.0` 或 `safe_h`）
       - `avail_top = clamp((ay - main_off) - safe_min_y, 0.0, safe_h)`
     - 首选侧为 `Bottom*` 时 `(avail_pref, avail_opp) = (avail_bottom, avail_top)`；为 `Top*` 时反之。
     - 翻转判定：当且仅当 `flip.allows_main() && avail_pref < req_h && avail_opp > avail_pref` 时翻转至对侧（`flipped_main = true`，`resolved = resolved.flip_main()`，`avail_chosen = avail_opp`）；否则保留首选侧（`flipped_main = false`，`avail_chosen = avail_pref`）。该单一规则同时满足：
       - 首选侧放得下（`avail_pref >= req_h`）→ 不翻转；
       - 首选侧放不下、对侧放得下（`avail_opp >= req_h > avail_pref`）→ 必然翻转；
       - 两侧均放不下（`avail_pref < req_h && avail_opp < req_h`）→ 择优选择可用空间严格更大的一侧，平局保留首选侧防止抖动。
     - 输出可用最大宽高与钳制后浮层尺寸：
       - 垂直主轴：`max_size = OverlaySize::new(safe_w, avail_chosen)`，`out_w = min(req_w, safe_w)`，`out_h = min(req_h, avail_chosen)`；
       - 水平主轴：`max_size = OverlaySize::new(avail_chosen, safe_h)`，`out_w = min(req_w, avail_chosen)`，`out_h = min(req_h, safe_h)`。
     - 理想主轴起点：
       - 最终为 `Bottom*`：`chosen_y = ay + ah + main_off`；最终为 `Top*`：`chosen_y = ay - main_off - out_h`；
       - 最终为 `Right*`：`chosen_x = ax + aw + main_off`；最终为 `Left*`：`chosen_x = ax - main_off - out_w`。
  3. **交叉轴对齐与翻转**（以垂直主轴的水平交叉轴 X 为例，水平主轴的 Y 对称；`cross_off = sanitize_finite(cross_offset)`）：
     - `*Start`：`pref = ax + cross_off`，`alt = ax + aw - out_w - cross_off`；
     - `*End`：`pref = ax + aw - out_w + cross_off`，`alt = ax - cross_off`；
     - `*Center`：`pref = ax + (aw - out_w) * 0.5 + cross_off`（居中不翻转）。
     - 对 `*Start`/`*End`：记 `overflow_1d(pos, len, lo, hi) = max(0.0, lo - pos) + max(0.0, pos + len - hi)`；当且仅当 `flip.allows_cross() && overflow_1d(pref, out_w, safe_min_x, safe_max_x) > 0.0 && overflow_1d(alt, out_w, safe_min_x, safe_max_x) < overflow_1d(pref, out_w, safe_min_x, safe_max_x)` 时翻转交叉轴（`flipped_cross = true`，`resolved = resolved.flip_cross()`，`chosen_x = alt`），否则取 `pref`。
  4. **最终安全视口钳制**：
     - `final_x = clamp(chosen_x, safe_min_x, max(safe_min_x, safe_max_x - out_w))`
     - `final_y = clamp(chosen_y, safe_min_y, max(safe_min_y, safe_max_y - out_h))`
     - `clamped_x = (final_x != chosen_x) || (out_w != req_w)`
     - `clamped_y = (final_y != chosen_y) || (out_h != req_h)`
- **理由**：统一用安全区间 `[safe_min, safe_max]` 表达，消除任何对 `(0.0, 0.0)` 的隐式假设；当两侧均不足时将 `out_main` 缩至 `avail_chosen` 并同步输出 `max_size`，既保证浮层贴近锚点不遮挡锚点、又不越出安全视口，还为调用端滚动容器提供精确最大高度/宽度。
- **证据位置**：`docs/headless/headless.md` Q-04 正文、`/Users/draco/Work/fluxionlab/prism/main/src/widgets/overlay.mbt` L150-L332。
- **被否替代方案**：仅按总视口高度 `safe_h`（而非锚点侧剩余空间 `avail_chosen`）作为 `max_size`（会导致两侧溢出时浮层盖住锚点且无法准确反映所选侧可滚动高度）；在 `padding` 超过视口时退化回未内缩的 `viewport`（会在超大浮层时无视安全边距侵入系统状态栏/刘海区）。
- **错了的返工后果**：中，需调整 `src/overlay/layout.mbt` 及对应测试预期，但局限在 `src/overlay/` 内部。

### D-04：指示箭头局部坐标 `arrow_offset` 计算规范
- **结论**：
  - 沿 `resolved_placement` 的交叉轴（垂直主轴取 X，水平主轴取 Y）：
    - 浮层区间 `[ov_min, ov_max] = [final_cross, final_cross + out_cross]`，锚点区间 `[an_min, an_max] = [anchor_cross_min, anchor_cross_max]`，锚点中心 `an_center = anchor_cross_min + anchor_cross_len * 0.5`。
    - 浮层内部圆角保护区间：`pad = sanitize_non_negative(arrow_padding)`，`half = out_cross * 0.5`，`inner_lo = min(pad, half)`，`inner_hi = max(out_cross - pad, half)`（满足 `0.0 <= inner_lo <= inner_hi <= out_cross`）。
    - 世界坐标重叠投影区间：`ovl_min = max(ov_min, an_min)`，`ovl_max = min(ov_max, an_max)`。
    - **情况 A（存在重叠投影，`ovl_min <= ovl_max`）**：
      - `arrow_in_overlap = true`。
      - 转为浮层局部重叠区间：`local_lo = clamp(ovl_min - ov_min, 0.0, out_cross)`，`local_hi = clamp(ovl_max - ov_min, local_lo, out_cross)`。
      - 目标点先对准锚点中心并限定于重叠区间：`target = clamp(an_center - ov_min, local_lo, local_hi)`。
      - 求 `[local_lo, local_hi]` 与 `[inner_lo, inner_hi]` 的交集 `[eff_lo, eff_hi] = [max(local_lo, inner_lo), min(local_hi, inner_hi)]`：
        - 若 `eff_lo <= eff_hi`：`arrow_offset = clamp(target, eff_lo, eff_hi)`（同时满足重叠投影与圆角内边距）；
        - 若 `eff_lo > eff_hi`（例如 `arrow_padding` 大于交叠区域）：`arrow_offset = clamp(clamp(target, inner_lo, inner_hi), local_lo, local_hi)`（在不违背「落在重叠投影区间内」硬不变量的前提下取距安全区最近的端点）。
    - **情况 B（无重叠投影，`ovl_min > ovl_max`，如锚点位于视口外而浮层被钳制在视口内）**：
      - `arrow_in_overlap = false`。
      - `arrow_offset = clamp(an_center - ov_min, inner_lo, inner_hi)`（有限、无 `NaN`，落在 `[0.0, out_cross]` 内并指向锚点方向）。
- **理由**：数学上严格保证 Q-04 验收不变量——只要浮层与锚点在交叉轴上存在非空重叠投影，不论 `arrow_padding` 取值如何、`viewport` 是否为负坐标、`anchor` 是否为零宽点，`arrow_offset` 恒满足 `local_lo <= arrow_offset <= local_hi` 且 `0.0 <= arrow_offset <= out_cross`。
- **证据位置**：`docs/headless/headless.md` Q-04 验收约束。
- **被否替代方案**：仅做 `clamp(an_center - ov_min, inner_lo, inner_hi)` 而不与重叠区间求交（当锚点很窄或靠近浮层角落且设置了 `arrow_padding` 时，箭头会越出锚点投影区间指向空白处）。
- **错了的返工后果**：低，仅局限在 `src/overlay/layout.mbt` 中 `compute_arrow_offset` 辅助函数。

### D-05：包布局、零依赖边界与白盒测试策略
- **结论**：
  - 仅在 `src/overlay/` 下新建：`moon.pkg`（零依赖，仅保留说明注释，参照 `src/utf16/moon.pkg`）、`sanitize.mbt`、`types.mbt`、`layout.mbt`、`overlay_wbtest.mbt`、`overlay_test.mbt`，以及 `bash scripts/update-mbti.sh` 自动生成的 `pkg.generated.mbti`。
  - 绝不修改 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包、队列文档或 `.deps/delta`。
  - 所有随机模糊测试使用包内确定性 PRNG（如 SplitMix64 / XorShift64* 固定种子 `0x5EED_0412`），禁止依赖系统时钟或非确定性随机源，确保三后端 100% 字节级一致复现。
- **理由**：严格满足队列「各项共同约定」强隔离单向包边界，与并发 worktree 零冲突；避免 MoonBit `--deny-warn` 的 `unused_value` 警告（白盒辅助只写在 `overlay_wbtest.mbt`）。
- **证据位置**：`docs/headless/headless.md` 各项共同约定 & Q-04 边界、`src/utf16/moon.pkg`、`docs/headless-fenwick-and-span/retro.md` 改进建议 1–2。
- **被否替代方案**：在 `src/overlay/moon.pkg` 导入 `fluxionlab/delta`（违背 Q-04「零外部包依赖」）。
- **错了的返工后果**：极低。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与预设分支 | 状态 |
|---|---|---|---|---|
| `R-01` | 多显示器负坐标视口、跨零点视口、超量非对称 `OverlayEdges` 与 `±1e308` 极端坐标在 `native`/`js`/`wasm-gc` 三后端浮点加减中是否存在溢出生成 `±Infinity`/`NaN` 或意外归零 | `D-01`、`D-03` | 在 `M-01` 实测实现并覆盖三后端单测（副屏 `(-1920, -1080, 1920, 1080)`、跨零点 `(-960, -540, 1920, 1080)`、超量边距、`±1e308` 与亚正规数）；若任一后端中间差值溢出，启用防溢出有序区间差值辅助函数分支并复测归零 | 开放（`M-01` 退休） |
| `R-02` | `arrow_offset` 在 `arrow_padding > overlap_width`、零面积点锚定、宽锚点部分重叠及无重叠退化场景下是否同时保持重叠投影不变量与无浮点舍入越界（如 `-1e-16`） | `D-04` | 在 `M-01` 实测实现并用精确上下界断言（无宽松 epsilon 越出 `[local_lo, local_hi]` 且 `>= 0.0 && <= out_cross`）在三后端验证；若出现浮点减法微小越界，使用显式区间边界钳制归一化 `-0.0` 并复测 | 开放（`M-01` 退休） |

> 返工检验核对：两项风险均局限在 `src/overlay/` 内部纯算法实现，证伪后不改变跨包接口、不重做已完成里程碑、不涉及不可逆操作或突破硬预算，不属于立项期阻塞义务，排入首个里程碑 `M-01` 退休。

## 5. 验收契约

本任务准入分类为 **A 类**，全部核心目标由三后端确定性单测、边界扫描与 `bash scripts/ci.sh` / GitHub Actions 客观判定。

### 契约 C-01（对应核心目标 1：零外部依赖的无 `NaN` 几何值类型体系）
- **适用条件与结束依据**：涵盖 `src/overlay/` 全部 6 个公开类型（`OverlayRect`、`OverlaySize`、`OverlayEdges`、`OverlayPlacement`、`FlipAxisPolicy`、`OverlayLayoutResult`）及净化函数；所有构造器、访问器与 `Eq` 自反性在 `native`/`js`/`wasm-gc` 三后端 100% 通过且 `src/overlay/moon.pkg` 零外部依赖时结束。
- **人口的权威来源**：`src/overlay/pkg.generated.mbti` 导出的全部公开类型与构造入口、`src/overlay/moon.pkg` 依赖声明。
- **信任基**：MoonBit 1.0 编译器（`moonc --deny-warn`）、`moon test` 三后端执行器、`scripts/ci.sh`。
- **未知即失败**：任何测试失败、编译警告、`.mbti` 漂移或出现非有限字段即失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正向验证 `bash scripts/ci.sh` 全绿；验收期负向资格化注入单处 `NaN` 漏净化或 `moon.pkg` 多余依赖变异，确认单测/门禁拒绝。
- **命令清单与预期**：
  - `bash scripts/ci.sh` → 退出码 `0`（`native`/`js`/`wasm-gc` 零警告全绿）
  - `grep -nE 'import|extern' src/overlay/moon.pkg src/overlay/*.mbt` → 0 匹配（无外部包导入与无 FFI）
- **立项切片实测**（证据：`docs/headless-overlay-geom/evidence/d0/baseline.txt`）：基线切片通过 `39` / 失败 `0` / 未知 `0`（39 项测试 × 3 后端）；5 次运行中位单位成本 **`331 ms`**（首次冷启动 `2496 ms`）。

### 契约 C-02（对应核心目标 2：12 方位翻转、最大空间择优、负坐标钳制与指示箭头定位）
- **适用条件与结束依据**：涵盖全部 12 方位 × 4 角/4 边、全部 4 种 `FlipAxisPolicy`、两侧溢出择优与 `max_size`、负坐标/跨零点多屏视口、非对称与超量 `OverlayEdges`、箭头重叠投影不变量、2,000+ 组固定种子随机几何不变量与 `NaN`/`±Infinity`/负值/`±1e308` 防御；三后端 100% 通过且 0 违反时结束。
- **人口的权威来源**：`OverlayPlacement::all()`（12 方位全集）、`FlipAxisPolicy`（4 策略全集）、`src/overlay/overlay_test.mbt` 与 `src/overlay/overlay_wbtest.mbt` 确定性测试与固定种子随机测试矩阵。
- **信任基**：MoonBit 1.0 编译器、`moon test` 三后端执行器、`scripts/ci.sh`。
- **未知即失败**：任一场景不变量违反、断言失败或非有限输出即失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正向运行三后端全量测试；验收期负向资格化至少检验 3 类变异（如负坐标归零 bug、两侧溢出不选较大侧 bug、箭头越出重叠投影区间 bug），确认三后端单测均能捕获失败。
- **命令清单与预期**：
  - `bash scripts/ci.sh` → 退出码 `0`，`src/overlay` 黑盒与白盒测试在 `native`/`js`/`wasm-gc` 100% 通过。
- **立项切片实测**（证据：`docs/headless-overlay-geom/evidence/d0/baseline.txt`）：复用 `bash scripts/ci.sh` 基线实测中位单位成本 **`331 ms`**（5 次样本：`525, 331, 324, 331, 324 ms`）。

### 契约 C-03（对应核心目标 3：包边界隔离与 PR+CI 合入 `main`）
- **适用条件与结束依据**：分支仅新建/修改 `src/overlay/` 与 `docs/headless-overlay-geom/`；PR 经 GitHub Actions（`ubuntu-latest` + `macos-latest`）全绿并通过 `gh pr merge headless-overlay-geom --merge` 合入 `main`；在 `origin/main` 独立干净克隆上执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 退出码 `0` 时结束。
- **人口的权威来源**：`git diff --name-only $(git merge-base origin/main HEAD)...HEAD` 变更文件全集、GitHub PR checks 状态、`origin/main` 干净克隆全量 CI。
- **信任基**：Git、GitHub Actions（`.github/workflows/ci.yml`）、`gh` CLI、`scripts/ensure-deps.sh`、`scripts/ci.sh`。
- **未知即失败**：任一越界文件（修改 `src/moon.pkg`/`src/headless.mbt`/`README.mbt.md`/其它子包/队列文档/`.deps/delta`）、任一远端 check 失败或未注册、或干净克隆失败均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正向执行边界扫描、`gh pr view`/`gh pr checks` 与 `origin/main` 干净克隆 CI。
- **命令清单与预期**：
  - `git diff --name-only $(git merge-base origin/main HEAD)...HEAD | grep -vE '^(src/overlay/|docs/headless-overlay-geom/)'` → 空输出（0 越界）
  - `gh pr view headless-overlay-geom --json state,mergeCommit` → `state == "MERGED"`
  - `gh pr checks headless-overlay-geom` → `CI/check (ubuntu-latest)` 与 `CI/check (macos-latest)` 均通过
  - 独立临时目录干净克隆 `origin/main` 后 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` → 退出码 `0`
- **立项切片实测**（证据：`docs/headless-overlay-geom/evidence/d0/baseline.txt`）：基线边界越界文件数 `0`、`gh auth status` 已认证。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量 | 预计圈数及依据 |
|---|---|---|---|---|---|---|
| `M-01` | 待审 | 无 | `REQ-01`、`REQ-02`、`REQ-03`、`REQ-04`（竖切核心） | `R-01`、`R-02` | `remaining-milestones(down)` | 1 圈（参考前序同仓任务 `headless-fenwick-and-span` 实测每步 ~4 分钟、验收 ~2 分钟） |
| `M-02` | 开放 | `M-01` | `REQ-05`（全量 12 方位矩阵、随机模糊不变量与极端数值防御） | 无 | `remaining-milestones(down)` | 1 圈（同上实测基准） |
| `M-03` | 开放 | `M-02` | `REQ-06`（合并 `origin/main`、PR+GitHub Actions 双平台全绿合入 `main` 与干净克隆终验） | 无 | `remaining-milestones(down)` | 1 圈（含远端 CI 约 1–2 分钟，参考 `headless-fenwick-and-span` M-03 实测 3 分钟） |

### M-01：竖切核心（零依赖值类型 + 12 方位翻转/最大空间择优/负坐标钳制/箭头定位核心实现与单测）
- **可观察结果**：`src/overlay/` 建立零依赖纯 MoonBit 包，导出 `OverlayRect`、`OverlaySize`、`OverlayEdges`、`OverlayPlacement`、`FlipAxisPolicy`、`OverlayLayoutResult`、`sanitize_finite`、`sanitize_non_negative`、`compute_overlay_layout`、`compute_overlay_layout_for_point`；通过 `bash scripts/update-mbti.sh` 生成并跟踪 `src/overlay/pkg.generated.mbti`；核心单测覆盖全部值类型净化、12 方位基础与四角翻转、两侧溢出最大空间择优与 `max_size`、负坐标副屏与超量非对称边距、箭头投影区间与 `arrow_padding` 边界，三后端 `bash scripts/ci.sh` 全绿并退休 `R-01`、`R-02`。
- **验收命令**：`bash scripts/ci.sh`；目录边界与零依赖/`extern` 扫描命令。
- **量反映不了的完成条件**：
  1. `src/overlay/moon.pkg` 无任何外部包依赖，源码零 `extern` FFI。
  2. `R-01` 与 `R-02` 均有明确三后端实测通过证据。
  3. 目录变更严格限定在 `src/overlay/` 与 `docs/headless-overlay-geom/`。
- **初始步划分**：
  - `M-01-S1`：创建 `src/overlay/{moon.pkg,sanitize.mbt,types.mbt,layout.mbt,overlay_test.mbt,overlay_wbtest.mbt}`，实现全部值类型与求解算法、核心竖切单测（含 `R-01`/`R-02` 证据用例），运行 `bash scripts/update-mbti.sh`、`git add src/overlay/pkg.generated.mbti`、`bash scripts/ci.sh` 全绿并提交推送检查点。

### M-02：全量测试矩阵、固定种子随机模糊不变量与极端对抗防御
- **可观察结果**：在 `src/overlay/overlay_test.mbt` 与 `src/overlay/overlay_wbtest.mbt` 补齐 `REQ-05` 全部覆盖：12 方位 × 四角 × 四边穷举碰撞翻转、全部 4 种 `FlipAxisPolicy` 对照、两侧溢出最大空间择优与平局保原侧、`max_size` 与钳制尺寸一致性、多显示器负坐标与跨零点多屏场景、非对称与超量 `OverlayEdges`、零面积点锚定与带符号 `main_offset`/`cross_offset`、箭头投影区间全分支、2,000+ 组固定种子确定性随机模糊几何不变量（0 违反）以及 `NaN`/`±Infinity`/负值/`-0.0`/亚正规数/`±1e308` 防御；`bash scripts/ci.sh` 在 `native`/`js`/`wasm-gc` 三后端 100% 全绿。
- **验收命令**：`bash scripts/ci.sh`；目录边界与零依赖扫描命令。
- **量反映不了的完成条件**：
  1. 12 方位 × 四角/四边、4 种 `FlipAxisPolicy`、2,000+ 确定性随机场景与极端数值防御全部由三后端自动单测覆盖且无跳测。
  2. `M-01` 全部既有行为无回归。
- **初始步划分**：
  - `M-02-S1`：编写全量黑盒与白盒对抗/模糊测试矩阵，运行 `bash scripts/update-mbti.sh`（确认无意外公开签名变化）与 `bash scripts/ci.sh` 三后端全绿，归档证据并提交推送检查点。

### M-03：合入 `main`（合并最新 `origin/main`、PR+CI 双平台全绿与 `origin/main` 干净克隆终验）
- **可观察结果**：分支以常规合并（非 rebase）合入最新 `origin/main`，本地 `bash scripts/ci.sh` 与目录边界检查全绿，推送 `origin headless-overlay-geom`，创建 PR 待 GitHub Actions（`ubuntu-latest` & `macos-latest`）100% 全绿后经 `gh pr merge headless-overlay-geom --merge` 合入 `main`；独立验收者在 `origin/main` 干净克隆上运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿。
- **验收命令**：`git diff --name-only` 边界检查、`gh pr view headless-overlay-geom`、`gh pr checks headless-overlay-geom`、`origin/main` 干净克隆上 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`。
- **量反映不了的完成条件**：
  1. PR 状态为 `MERGED`，GitHub Actions 双平台均绿，合并方式为 `--merge`（非 rebase，未传 `--delete-branch`）。
  2. `origin/main` 干净克隆三后端全量 CI 退出码 `0` 且 `src/overlay/` 零越界、零外部依赖。
- **初始步划分**：
  - `M-03-S1`：执行 `git fetch origin && git merge --no-edit origin/main`，运行 `bash scripts/ci.sh` 与目录边界核验，推送 `origin headless-overlay-geom`，执行 `gh pr create --base main --head headless-overlay-geom --fill`，轮询并等待 `gh pr checks headless-overlay-geom --watch` 全绿后执行 `gh pr merge headless-overlay-geom --merge`，归档证据并提交推送检查点。

## 7. 估算与硬预算

- **预计总圈数**：`C = 3`（`M-01` 1 圈 + `M-02` 1 圈 + `M-03` 1 圈）。
- **单位成本依据**（取自本项目前序已完成任务 `docs/headless-fenwick-and-span/retro.md` 终态实测值 + 本任务 D0 实测）：
  - 本地 `bash scripts/ci.sh` 中位耗时：`331 ms`（暖缓存，5 次样本）；独立干净克隆首次 `ensure-deps.sh && ci.sh` 约 `2.3–2.5 s`。
  - 工作者每步墙钟：参考前序任务实测均值 **`3.7 分钟/步`**（`M-01-S1` 预计 4–5 分钟、`M-02-S1` 预计 3–4 分钟、`M-03-S1` 预计 2–4 分钟含远端 CI）。
  - 验收者每圈墙钟：参考前序任务实测均值 **`2.0 分钟/圈`**。
  - 运行期复评频率：参考前序任务实测 `0/3 = 0.0`（假设 0 次复评；若任一圈出现退回则由独立评审修正估算）。
  - 核对点：每圈结束由验收者核对实际墙钟与预期命中情况。
- **硬预算**（来自 Task「价值判断」）：
  - 付费验证上限：**`0 美元`**；当前已用量：**`0 美元`**。
  - 无外部时间或圈数硬上限（超过 `C` 不自动停止）。
