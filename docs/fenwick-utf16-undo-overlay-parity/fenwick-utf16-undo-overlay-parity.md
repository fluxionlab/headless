```text
status: 已完成
design-round: 0/3
cycle: 4/4
current-milestone: M-04
milestones: 4/4
risks: 4/4
progress: 未闭合编号要求数(down): 6, 3, 2, 1, 0
reentries: 0
next-step: 无（任务已完成，待主 agent 补充终态总结、同步终态文档并执行队列接力）
```

# 设计文档：四大纯算法子包行为兼容与边界缺陷修复（fenwick / undo / overlay / utf16）

## 1. 背景与基线

- **任务来源**：队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md` 之 `Q-02`（含「各项共同约定」），任务文件 `docs/fenwick-utf16-undo-overlay-parity/fenwick-utf16-undo-overlay-parity-task.md`。
- **工作区与基线 Revision**：
  - 隔离 worktree：`/Users/draco/Work/fluxionlab/headless/fenwick-utf16-undo-overlay-parity`
  - 分支：`fenwick-utf16-undo-overlay-parity`
  - 基线 Git revision：`7564b4cfe508df79eb37d23261ebf5d119c7f458`（来源：`evidence/d0/audit-check.log`）
  - 只读上游 `.deps/delta`：软链至 `/Users/draco/Work/fluxionlab/delta`（HEAD `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`）
  - 零 `extern` FFI 核验：`grep -rn 'extern "' src/` 输出为空（`evidence/d0/audit-check.log`）
  - GitHub CLI 认证：`gh auth status` 已登录且具备 `repo` 权限，可用于 PR 创建与双平台 CI 检查（`evidence/d0/audit-check.log`）
- **基线门禁实测**（`evidence/d0/baseline-ci.log` 与 `evidence/d0/slice-metrics.log`）：
  - 全量 `bash scripts/ci.sh`：通过（`native` / `js` / `wasm-gc` 三后端各 `95/95` 通过、零警告、`.mbti` 零漂移、`.deps/delta` 零污染；热缓存耗时 `0.65s`，冷启动 `3.78s`）。
  - 四目标子包基线单测数与单后端耗时：`src/fenwick` `18/18`（`0.04–0.07s`）、`src/undo` `12/12`（`0.03–0.05s`）、`src/overlay` `22/22`（`0.03–0.07s`）、`src/utf16` `10/10`（`0.03–0.05s`）。
- **已核实现状事实**：
  1. `src/fenwick/span_max_tree.mbt` 已实现 1-indexed 满二叉迭代线段树（`leaf_cap`、`tree`、`last_op_steps`），尚未提供 `query_max`；`src/fenwick/fenwick.mbt` 的 `set_size` 与 `swap` 均通过 `add_delta` 更新 BIT，无灾难性抵消或非有限溢出自动 `rebuild()` 机制。
  2. `src/undo/undo_stack.mbt` 的 `push` 在调用 `merge(top.entry, entry)` 前先 `drain_redo_entries()` 并在 `merge` 期间无重入互斥锁；若 `merge` 重入调用 `push`/`undo`/`redo`/`clear` 会破坏栈或漏调 `on_release`，若 `merge` 内调用 `dispose()` 更会因 `dispose_internal()` 已清空 `self.on_release = None` 而导致已排空的 `released` 重做条目漏调 `on_release`；同时 `undo_len`/`redo_len`/`can_undo`/`can_redo`/`peek_undo`/`peek_redo` 仅检查 `self.disposed` 而非 `self.is_active()`。
  3. `src/overlay/layout.mbt` 在主轴计算时直接 `min(req, avail_chosen)`，当单侧空间不足时压扁 `rect` 宽高（`FlipAxisPolicy::None` 贴底时可压成 `0.0`）；已核查 `src/headless_test.mbt`（L720–860, L1053–1088）与 `README.mbt.md`（L151–179），其中无任何断言依赖旧 `ShrinkToAvailable` 压扁行为，故新增默认 `MainAxisFitPolicy::Shift` 无需修改顶层测试与 README。
  4. `src/utf16/offset.mbt` 的 `slice_utf16` 目前使用 `snap_offset_down`/`snap_offset_up`；`src/utf16/grapheme.mbt` 尚无 `GB9a`/`GB9b`，且 `grapheme_count` 逐步调用 `next_grapheme_offset` -> `is_grapheme_boundary` 对连续 Regional Indicator 回退扫描至串首导致 `O(N^2)`；`src/utf16/` 尚缺 `slice_utf16_codepoints`、`replace_utf16_range`、`sanitize_single_line`、`cluster_column_on_line`、`offset_at_cluster_column`、`word_range_at`。

## 2. 目标与完成定义

### 目标与编号要求对应表

| Task 条目 | 承重核心目标 | 确立方式（A 类） | 归属里程碑 |
|---|---|---|---|
| 核心目标 1 | 核心目标 1 | 契约 `C-01`（`src/fenwick` 三后端单测 + 随机区间朴素对账 + 10 万规模 `O(log N)` 步数断言 + `1e18 -> 10.0` / `1e308` 精度单测） | `M-01` |
| 核心目标 2 | 核心目标 2 | 契约 `C-02`（`src/undo` 重入对抗与 `DISPOSING` 读查询一致单测 + `src/overlay` `Shift`/`ShrinkToAvailable` 几何单测 + 三后端 `ci.sh`） | `M-01`, `M-02` |
| 核心目标 3 | 核心目标 3 | 契约 `C-03`（`src/utf16` 字素簇切片、`GB9a`/`GB9b`、2,000 连续国旗线性化与 5 算子单测 + 并行边界检查 + PR 双平台 CI + `origin/main` 干净克隆 `ci.sh`） | `M-03`, `M-04` |
| REQ-1 | 核心目标 1 | `SpanMaxTree::query_max` 随机区间朴素对账 + 边界钳制 + 100k `last_op_steps` `O(log N)` 白盒测试 | `M-01` |
| REQ-2 | 核心目标 1 | `FenwickHeights::set_size`（及 `swap`）`1e18 -> 10.0`、`1e18 -> 0.0`、`1e308` 回落精度测试 + 常规尺寸 `last_op_steps` `O(log N)` 不退化测试 | `M-01` |
| REQ-3 | 核心目标 2 | `UndoStack::push` `coalesce` 重入拦截、`merge` 内 `dispose()` `on_release` 精确计数、`DISPOSING` 窗口 `can_undo`/`can_redo`/`peek_undo`/`peek_redo`/`undo_len`/`redo_len` 断言与四层零泄漏 | `M-01` |
| REQ-4 | 核心目标 2 | `MainAxisFitPolicy { Shift; ShrinkToAvailable }` 与 `compute_overlay_layout*` 默认 `Shift`、贴边保留完整尺寸、`max_size` 单侧真实报告、`ShrinkToAvailable` 裁剪与 `.mbti` 自动同步 | `M-02` |
| REQ-5 | 核心目标 3 | `slice_utf16` 字素簇对齐、`slice_utf16_codepoints`、`GB9a`/`GB9b` 断界对称性、2,000 连续国旗 `grapheme_count` 线性步数与耗时、5 个编辑器算子单测 | `M-03` |
| REQ-6 | 核心目标 1、2、3 | `git diff --name-only origin/main...HEAD` 文件边界零越界、零 `extern` FFI、`bash scripts/ci.sh` 三后端全绿、PR + GitHub Actions 双平台 CI 全绿合入 `main`、`origin/main` 干净克隆全绿 | `M-01`..`M-04` |

### 完成定义

全部三条核心目标的验收契约（`C-01`、`C-02`、`C-03`）通过，全部风险（`R-01`..`R-04`）状态为 `已退休`，全部里程碑（`M-01`..`M-04`）经独立验收者核验标为 `已完成`（含 `origin/main` 干净克隆复验全绿）。

## 3. 决定登记

### D-01：`SpanMaxTree::query_max` 的签名与迭代查询算法

- **结论**：在 `src/fenwick/span_max_tree.mbt` 新增 `pub fn SpanMaxTree::query_max(self : SpanMaxTree, start : Int32, end : Int32) -> Double`。空树或钳制到 `[0, self.n]` 后 `l >= r` 时置 `self.last_op_steps = 0` 并返回 `0.0`；否则执行标准 1-indexed 自底向上半开区间线段树查询（`l += leaf_cap; r += leaf_cap; while l < r { if (l & 1) == 1 { ...; l += 1 }; if (r & 1) == 1 { r -= 1; ... }; l >>= 1; r >>= 1; steps += 1 }`），更新 `self.last_op_steps = steps` 并返回最大值。
- **理由**：与 `src/fenwick/` 全包公开接口类型 `Int32`（MoonBit 1.0 中与 `Int` 同型）及 `/Users/draco/Work/fluxionlab/basis/main/src/ui/virtual_list.mbt` `MaxWidthTree::query_max` 完全一致；严格 `O(log N)`、零堆分配。
- **证据位置**：`src/fenwick/span_max_tree.mbt`（L24–58 满二叉布局）、`src/fenwick/pkg.generated.mbti`、`evidence/d0/slice-metrics.log`。
- **被否替代方案**：递归线段树查询（增加调用栈深度与闭包/递归开销，与现有迭代式实现风格不符）。
- **返工后果**：若签名参数类型或区间开闭语义不符，需改写 `SpanMaxTree::query_max` 及所有测试并在 `M-04` 前同步 `.mbti`。

### D-02：`FenwickHeights` 灾难性抵消与非有限溢出的触发条件与覆盖路径

- **结论**：抽离内部判定函数 `needs_precision_rebuild(old : Double, next : Double) -> Bool`：当 `(next > 0.0 && old > next * 1.0e12) || (next == 0.0 && old > 1.0e12)` 时判定为灾难性抵消风险；同时令 `add_delta` 在遍历更新 `self.bit[i]` 时检测 `!self.bit[i].is_finite()` 或 `!(self.bit[i] + delta).is_finite()` 并返回 `Bool`（是否发生非有限节点）。在 `FenwickHeights::set_size` 与 `FenwickHeights::swap` 中：若 `needs_precision_rebuild` 为真，或 `add_delta` 报告非有限节点，立即调用 `self.rebuild()` 恢复精确 BIT；常规尺寸更新（含常规 `old <= 1.0e12` 置为 `0.0`）走原有 `add_delta` 路径，零额外开销且维持严格 `O(log N)`。
- **理由**：单纯写 `old > next * 1.0e12` 会在常规 `set_size(i, 0.0)`（如 `40.0 -> 0.0`）时因 `40.0 > 0.0` 误触发 `O(N)` 重建；拆分为 `next > 0.0 && old > next * 1.0e12` 与 `next == 0.0 && old > 1.0e12`，既 100% 捕获 `1.0e18 -> 10.0`、`1.0e18 -> 0.0` 等 IEEE-754 尾数吞噬场景，又保证常规隐藏行（置 `0.0`）保持 `O(log N)`；同时覆盖 `swap` 路径防止同类抵消从 `swap` 逃逸。
- **证据位置**：`src/fenwick/fenwick.mbt`（L77–92, L162–212）、`src/fenwick/fenwick_wbtest.mbt`（`last_op_steps` 断言）。
- **被否替代方案**：每次负向更新都做 `rebuild()`（退化为 `O(N)`，违反技术目标 2）；仅在 `set_size` 中写 `old > next * 1.0e12` 而不处理 `next == 0.0` 与 `swap`（隐藏行退化为 `O(N)` 且 `swap` 漏防）。
- **返工后果**：若阈值误伤常规 `set_size(i, 0.0)` 会破坏 100k `O(log N)` 白盒断言，需调整判定并在 `M-01` 重验。

### D-03：`UndoStack::push` `coalesce` 重入互斥锁、`on_release` 零漏调与 `DISPOSING` 读查询一致

- **结论**：
  1. 在 `UndoStack[Entry]` 新增 `priv mut coalescing : Bool`（初始 `false`），并提供内部辅助 `is_callback_locked(self) -> Bool { self.replaying || self.coalescing }`。`push`、`undo`、`redo`、`clear`、`break_coalescing` 均在 `self.is_callback_locked()` 为真时立即拦截返回（`false` 或空操作）；`is_replaying()` 保持仅反映 `self.replaying`（不污染 `undo`/`redo` 回放语义）。
  2. 在 `UndoStack::push` 调用 `merge(top.entry, entry)` 时，使用局部闭包或直接作用域加锁 `self.coalescing = true; defer { self.coalescing = false }`；同时在调用 `merge` 前捕获 `let release_cb = self.on_release`（或在 `merge` 返回且确认存活后再排空 `redo`，确保若 `merge` 触发 `dispose()`，则 `dispose_internal()` 统一排空并释放全部 `undo` + `redo` 条目，绝不发生 `redo` 提前排空且 `self.on_release` 被置 `None` 导致漏调 `on_release`！）。**具体采用后者（先加锁调用 `merge`，待 `merge` 返回且 `self.is_active()` 后再执行 `drain_redo_entries()` 与入栈/合并替换）**：如此即使 `merge` 内部调用 `dispose()`，`dispose_internal()` 自动精确释放原有 `undo` + `redo` 全部条目各一次，且 `push` 直接返回 `false`，不复活任何已释放条目、不漏调也不双调 `on_release`。注：若 `merge` 期间外部查询 `redo_len()`，redo 尚未提交截断属于原子事务未提交语义；若 `max_entries <= 0` 则不进入 `merge` 直接排空 `redo` 并通知 `on_release`。
  3. `undo_len()`、`redo_len()`、`can_undo()`、`can_redo()`、`peek_undo()`、`peek_redo()` 全部改为以 `self.is_active()` 判定（不活跃时返回 `0`/`false`/`None`）；`diagnostics()` 使用物理驻留槽位计数（`if self.disposed { 0 } else { self.undo.length() - self.undo_head }` 与 `if self.disposed { 0 } else { self.redo.length() }`），保留 `DISPOSING` 期间真实的物理内存驻留诊断，待 `dispose_internal()` 执行后全部归零且 `is_clean() == true`。
- **理由**：延迟 `drain_redo_entries()` 至 `merge` 返回且 `is_active()` 之后，从结构上消除「提前排空 redo + `merge` 内触发 `dispose()` 清空 `self.on_release`」导致的 `on_release` 漏调根因；同时单独的 `coalescing` 标志既实现与 `undo`/`redo` 一致的 `defer` 互斥保护，又保持 `is_replaying()` 文档契约精准。
- **证据位置**：`src/undo/undo_stack.mbt`（L305–426, L526–630）、`src/undo/undo_test.mbt`（L996–1109）。
- **被否替代方案**：在 `push` 中复用 `self.replaying = true`（会导致 `is_replaying()` 在 `push` 合并时误报为 `true`）；在 `merge` 前先 `drain_redo_entries()`（若 `merge` 触发 `dispose()` 会因 `self.on_release = None` 丢弃 redo 条目的释放通知）。
- **返工后果**：若 `undo_test.mbt` 中有测试期望 `merge` 回调内 `redo_len() == 0`（已核实无此类断言），需在 `M-01` 确认并调整为「先捕获 `release_cb` 再通知」。

### D-04：`src/overlay/` `MainAxisFitPolicy` 策略设计与向后兼容

- **结论**：
  1. 在 `src/overlay/types.mbt` 新增 `#derive(Eq, Hash, Debug) pub(all) enum MainAxisFitPolicy { Shift; ShrinkToAvailable }`。
  2. 在 `src/overlay/layout.mbt` 为 `compute_overlay_layout` 与 `compute_overlay_layout_for_point` 新增末尾可选参数 `main_axis_fit~ : MainAxisFitPolicy = MainAxisFitPolicy::Shift`。
  3. 保持翻转逻辑（`avail_pref < req_main && avail_opp > avail_pref`）与 `max_size` 计算（垂直主轴 `OverlaySize::new(safe_x.len, avail_chosen)`，水平主轴 `OverlaySize::new(avail_chosen, safe_y.len)`）完全不变。
  4. 主轴输出尺寸 `out_main` 按策略计算：`Shift` 取 `min(req_main, safe_main.len)`，`ShrinkToAvailable` 取 `min(req_main, avail_chosen)`。随后按 `resolved` 方向计算未钳制主轴坐标并统一钳制至 `[safe_main.min, max(safe_main.min, safe_main.max - out_main)]`；`clamped_x` / `clamped_y` 保持 `final != chosen || out != req`。
  5. 运行 `bash scripts/update-mbti.sh` 同步 `src/overlay/pkg.generated.mbti` 与 `src/pkg.generated.mbti`（不修改 `src/headless.mbt`、`src/headless_test.mbt`、`README.mbt.md`）。
- **理由**：对齐 `/Users/draco/Work/fluxionlab/prism/main/src/widgets/overlay.mbt` 的平移保尺寸语义，同时通过 `max_size` 与 `ShrinkToAvailable` 保留可滚动下拉框所需单侧最大空间信息与显式裁剪能力；已核实 `src/headless_test.mbt` 与 `README.mbt.md` 零破坏。
- **证据位置**：`src/overlay/layout.mbt`（L220–350）、`src/headless_test.mbt`（L720–860, L1053–1088）、`README.mbt.md`（L151–179）、`/Users/draco/Work/fluxionlab/prism/main/src/widgets/overlay.mbt`（L172–331）。
- **被否替代方案**：将 `ShrinkToAvailable` 设为默认（违反 Q-02 明确要求默认 `Shift`）；在 `Shift` 下篡改 `max_size` 为 `safe_main.len`（违反 Q-02「`max_size` 字段仍如实报告所选单侧可用空间」）。
- **返工后果**：若 `src/pkg.generated.mbti` 未同步或签名不匹配，CI Step 2 `.mbti` 漂移检查立即拦截。

### D-05：`src/utf16/` `GB9a`/`GB9b`、线性 `O(N)` 扫描、`slice_utf16` 升级与 5 个编辑器算子

- **结论**：
  1. `slice_utf16(text, start, end)` 改为调用 `snap_grapheme_down(text, a)` 与 `snap_grapheme_up(text, b)`；新增 `slice_utf16_codepoints(text, start, end)` 保留原有 `snap_offset_down`/`snap_offset_up` 语义。
  2. 在 `src/utf16/grapheme.mbt` 补齐 `is_gcb_spacing_mark`（`GB9a`：`× SpacingMark`）与 `is_gcb_prepend`（`GB9b`：`Prepend ×`），覆盖 `/Users/draco/Work/fluxionlab/prism/main/src/editor/utf16.mbt` 中的全部 `SpacingMark` / `Prepend` 码位，并严格置于 `GB4`/`GB5` 之后、`GB11`/`GB12`/`GB13`/`GB999` 之前，确保与 `is_gcb_control`/`is_gcb_extend`/`is_extended_pictographic` 互斥。
  3. 在 `src/utf16/grapheme.mbt` 引入内部状态机 `scan_next_cluster_from_boundary(text : String, start : Int32) -> Int32`（从已知簇边界出发前向单遍推进，单次簇扫描严格 `O(cluster_len)`，对连续 Regional Indicator 无回退扫描），并与 `is_grapheme_boundary` 保持 100% 规则等价（白盒单测逐偏移交叉验证）；将 `grapheme_count`、`cluster_column_on_line`、`offset_at_cluster_column` 及正向簇遍历统一建立在 `scan_next_cluster_from_boundary` 上，使连续 2,000 国旗 `grapheme_count` 达到严格 `O(N)`。
  4. 新增 5 个纯算子（全包统一 `Int32`）：
     - `replace_utf16_range(text : String, start : Int32, end : Int32, replacement : String) -> String`（`a >= b` 时在 `snap_grapheme_down(text, a)` 处插入，否则替换 `[snap_grapheme_down(text, a), snap_grapheme_up(text, b))`）
     - `sanitize_single_line(text : String) -> String`（无 `\r`/`\n` 快路径原样返回，否则移除全部 `0x000A` 与 `0x000D`）
     - `cluster_column_on_line(text : String, offset : Int32) -> Int32`（以 `line_start_offset` 到 `snap_grapheme_down(text, offset)` 之间用 `scan_next_cluster_from_boundary` 计簇数）
     - `offset_at_cluster_column(text : String, line_start : Int32, line_end : Int32, target_col : Int32) -> Int32`（起止先 `snap_grapheme_down`，按 `scan_next_cluster_from_boundary` 推进至多 `target_col` 簇且不超过 `end`）
     - `word_range_at(text : String, offset : Int32) -> (Int32, Int32)`（对齐 `prism` `word_range_at` 语义、复用 `src/utf16/word.mbt` 的 `classify_grapheme_at` 覆盖完整 CJK/ASCII/空白/硬换行/标点与 Emoji，返回 `(start, end)` 元组，空串或空行返回 `(pos, pos)`）。
- **理由**：`src/utf16/` 是零外部依赖纯函数包且无 `TextRange` 结构体，返回 `(Int32, Int32)` 与 `FenwickHeights::visible_range` 风格一致，供 `prism` 零成本封装为 `TextRange::new(start, end)`；同时保留 `is_grapheme_boundary` 作为随机访问单点判定与 `scan_next_cluster_from_boundary` 作为线性前向扫描的等价双路径，彻底消除 2,000 国旗 `O(N^2)` 退化。
- **证据位置**：`src/utf16/{offset,grapheme,word}.mbt`、`/Users/draco/Work/fluxionlab/prism/main/src/editor/utf16.mbt`（L150–338, L486–846）。
- **被否替代方案**：在 `src/utf16/` 引入新结构体 `TextRange`（增加非 Q-02 指定的新公开类型，增大 `Q-03` 门面重导出负担）；修改 `grapheme_count` 仍调用 `next_grapheme_offset`（保留 `O(N^2)` 退化）。
- **返工后果**：若 `scan_next_cluster_from_boundary` 与 `is_grapheme_boundary` 在 `GB9a`/`GB9b`/`GB11`/`GB12`/`GB13` 存在任意一处分歧，白盒交叉验证会直接拦截并在 `M-03` 修正。

### D-06：并行文件边界与 `Q-02` 独立合入 `main` 流程

- **结论**：全程严格限定代码修改范围为 `src/fenwick/`、`src/undo/`、`src/overlay/`、`src/utf16/`、由 `bash scripts/update-mbti.sh` 自动同步的 `src/pkg.generated.mbti` 与 `docs/fenwick-utf16-undo-overlay-parity/`；在最后一个里程碑 `M-04` 合并最新 `origin/main`（`git merge --no-edit origin/main`，不用 rebase），通过 `bash scripts/ci.sh` 与 GitHub PR + 双平台 CI 后合入 `main`（不传 `--delete-branch`），并由验收者在 `origin/main` 干净克隆上复验。
- **理由**：遵守队列文档 `Q-01`/`Q-02` 零冲突文件边界与隔离 worktree 合入条款。
- **证据位置**：队列文档「各项共同约定」与 `Q-02` 正文、用户指令第 6 条。
- **被否替代方案**：提前修改 `src/headless.mbt` 重导出新增符号（违反与 `Q-01` 并行边界，该工作归属 `Q-03`）。
- **返工后果**：若误改禁止文件，需立即回退并重跑 `bash scripts/update-mbti.sh && bash scripts/ci.sh`。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 消除里程碑 | 状态 |
|---|---|---|---|---|---|
| R-01 | `FenwickHeights` 灾难性抵消阈值（`next == 0.0 && old > 1.0e12`）与 `add_delta` 非有限检测是否会破坏任何既有 `O(log N)` 步数断言或遗漏 `swap` / `1e308` 累加恢复场景 | `D-02` | 在 `M-01` 运行既有 `fenwick_wbtest.mbt` 100k `last_op_steps` 断言并新增 `1e18 -> 10.0`、`1e18 -> 0.0`、`1e308` 累加后回落与 `swap` 对抗测试；若发现新抵消模式（如多元素累加接近 `1e16`），在 `add_delta` 增加 `old_bit > next_bit * 1.0e12` 节点级检测 | `M-01` | 已退休 |
| R-02 | `UndoStack::push` 延迟 `drain_redo_entries()` 至 `merge` 返回后是否与所有既有 `undo_test.mbt` / `undo_wbtest.mbt` 用例兼容，以及 `DISPOSING` 窗口测试（原 `undo_test.mbt` L1096–1097）更新后是否无漏测 | `D-03` | 在 `M-01` 运行全量 `src/undo` 黑白盒测试并新增 `coalesce` 内重入 `push`/`undo`/`redo`/`clear`/`break_coalescing`/`dispose` 对抗测试与 `DISPOSING` 窗口全套读查询测试；若发现调用方依赖 `merge` 前截断 `redo`，改用「先捕获 `release_cb` 再通知」分支 | `M-01` | 已退休 |
| R-03 | `MainAxisFitPolicy::Shift` 成为 `compute_overlay_layout*` 默认值后，未修改的 `src/headless_test.mbt`、`README.mbt.md` 与 `src/pkg.generated.mbti` 是否三后端零警告全绿 | `D-04` | 在 `M-02` 运行 `bash scripts/update-mbti.sh && bash scripts/ci.sh`；若 `src/pkg.generated.mbti` 出现预期外符号变化或顶层测试失败，立即核查签名与行为（已立项核对顶层断言均兼容 `Shift`） | `M-02` | 已退休 |
| R-04 | `src/utf16/` 引入 `GB9a`/`GB9b` 与前向 `scan_next_cluster_from_boundary` 后，是否与 `is_grapheme_boundary` 100% 等价，且 2,000 连续国旗在 `native`/`js`/`wasm-gc` 三后端均为严格线性 `O(N)` 步数与低耗时 | `D-05` | 在 `M-03` 以 `verify_all_invariants` 覆盖 `GB9a`/`GB9b`/国旗/ZWJ/肤色/组合变音符全语料并增设白盒等价断言与 2,000 连续国旗步数上界断言（`steps <= 2 * code_point_count`）；若发现两路径分歧则统一状态机规则 | `M-03` | 已退休 |

注：立项期核验（`evidence/d0/audit-check.log`、`baseline-ci.log`、`slice-metrics.log`）已确认基线全绿、`src/headless_test.mbt`/`README.mbt.md` 断言不与 `Shift` 冲突、且 `gh` 权限与 `.deps/delta` 就绪；上述 4 项均属于实现期所在里程碑可闭环验证的风险，不存在未退休的立项期返工义务。

## 5. 验收契约

### 契约 C-01（对应核心目标 1：`src/fenwick/` 区间极值与浮点精度防御）

- **类型**：A 类（外部可执行确定性测试与门禁）
- **适用条件**：`src/fenwick/` 任意改动完成后
- **应有结果**：`SpanMaxTree::query_max` 随机区间与朴素扫描 100% 一致、边界钳制正确、100k 规模步数 `<= 2 * ceil(log2(N)) + 2`；`FenwickHeights::set_size` 与 `swap` 对 `1e18 -> 10.0`、`1e18 -> 0.0`、`1e308` 累加回落前缀和精确无漂移且常规尺寸更新保持 `O(log N)`；三后端零警告全绿。
- **结束依据**：命令清单全部退出 0 且新增断言全覆盖 `REQ-1`、`REQ-2`。
- **人口的权威来源**：`src/fenwick/` 全部公开符号（以 `src/fenwick/pkg.generated.mbti` 为准）与全仓 `src/**/moon.pkg` 测试集。
- **信任基**：MoonBit 1.0 工具链（`moon fmt` / `moon info` / `moon check --deny-warn` / `moon test`）、Node.js 运行时、`scripts/ci.sh`。
- **未知即失败**：任何测试失败、编译警告、`.mbti` 漂移或 `.deps/delta` 污染均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：修复/新增功能前先写回归/对抗用例确认在旧实现上失败或不可编译，实现后三后端全绿。
- **命令清单**：
  1. `moon test --target native ./src/fenwick`
  2. `moon test --target js ./src/fenwick`
  3. `moon test --target wasm-gc ./src/fenwick`
  4. `bash scripts/ci.sh`
- **立项切片运行记录**（`evidence/d0/slice-metrics.log`、`evidence/d0/baseline-ci.log`）：
  - 实际处理成员数：`18` 个 `src/fenwick` 测试用例 × 3 后端（全仓 `95` 用例 × 3 后端）
  - 计数：通过 `18` / 失败 `0` / 未知 `0`（清单：`evidence/d0/slice-metrics.log`）
  - 实测单位成本：单后端 `0.04–0.07s`（三后端合计 `0.16s`），全仓 `ci.sh` `0.65s`（热）/ `3.78s`（冷）。

### 契约 C-02（对应核心目标 2：`src/undo/` 重入与拆卸窗口一致 + `src/overlay/` 主轴平移策略）

- **类型**：A 类（外部可执行确定性测试与门禁）
- **适用条件**：`src/undo/` 或 `src/overlay/` 任意改动完成后
- **应有结果**：`UndoStack::push` `coalesce` 期间重入调用全部被拦截、`merge` 内触发 `dispose()` 时 `on_release` 精确一次且零复活、`DISPOSING` 窗口 `can_undo`/`can_redo`/`peek_undo`/`peek_redo`/`undo_len`/`redo_len` 均与 `is_alive()` 一致且四层零泄漏；`MainAxisFitPolicy::Shift`（默认）贴边保留完整请求尺寸并平移钳制至安全视口且 `max_size` 如实报告单侧可用空间、`ShrinkToAvailable` 裁剪至 `avail_chosen`；三后端零警告全绿且未改 `src/headless.mbt`/`src/headless_test.mbt`/`README.mbt.md`。
- **结束依据**：命令清单全部退出 0 且覆盖 `REQ-3`、`REQ-4`。
- **人口的权威来源**：`src/undo/pkg.generated.mbti`、`src/overlay/pkg.generated.mbti`、`src/pkg.generated.mbti` 全部公开符号与全仓测试集。
- **信任基**：MoonBit 1.0 工具链、Node.js 运行时、`scripts/ci.sh`。
- **未知即失败**：任何测试失败、编译警告、`.mbti` 漂移、泄漏诊断非清零或越界改文件均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：对抗测试先在旧实现上验证失败（重入漏调/复活、`DISPOSING` 窗口读查询返回非空、贴底 `rect.height() == 0.0`），修复后三后端全绿。
- **命令清单**：
  1. `moon test --target native ./src/undo ./src/overlay`
  2. `moon test --target js ./src/undo ./src/overlay`
  3. `moon test --target wasm-gc ./src/undo ./src/overlay`
  4. `bash scripts/ci.sh`
- **立项切片运行记录**（`evidence/d0/slice-metrics.log`、`evidence/d0/baseline-ci.log`）：
  - 实际处理成员数：`src/undo` `12` 用例 + `src/overlay` `22` 用例 = `34` 用例 × 3 后端
  - 计数：通过 `34` / 失败 `0` / 未知 `0`（清单：`evidence/d0/slice-metrics.log`）
  - 实测单位成本：`src/undo` `0.03–0.05s`/后端，`src/overlay` `0.03–0.07s`/后端，全仓 `ci.sh` `0.65s`（热）/ `3.78s`（冷）。

### 契约 C-03（对应核心目标 3：`src/utf16/` 扩展字素簇与编辑器算子完备 + 并行边界 + PR+CI 合入 `main`）

- **类型**：A 类（外部可执行确定性测试、文件边界检查与双平台 CI 门禁）
- **适用条件**：`src/utf16/` 改动完成后及最终合入 `main` 时
- **应有结果**：`slice_utf16` 保护组合变音符/国旗/肤色修饰符/ZWJ 家庭 Emoji 且 `slice_utf16_codepoints` 保留码点切片；`GB9a`/`GB9b` 断界对称且前向扫描与 `is_grapheme_boundary` 100% 一致；2,000 连续国旗 `grapheme_count` 线性步数与耗时通过；5 个新增算子全覆盖；`git diff --name-only` 严守并行文件边界；全仓零 `extern` FFI；PR 双平台 GitHub Actions CI 全绿合入 `main`；`origin/main` 干净克隆 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿。
- **结束依据**：本地三后端、边界检查、远端 PR CI 与 `origin/main` 干净克隆核验全部退出 0。
- **人口的权威来源**：`src/utf16/pkg.generated.mbti` 全部公开符号、`git diff --name-only` 全部改动文件集合、GitHub Actions `.github/workflows/ci.yml` 全矩阵。
- **信任基**：MoonBit 1.0 工具链、Node.js 运行时、`scripts/ci.sh`、GitHub Actions `ubuntu-latest` / `macos-latest`。
- **未知即失败**：任何测试失败、越界修改文件、CI 检查缺失或未绿均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：在修复前验证 `slice_utf16` 切碎国旗/ZWJ、`GB9a`/`GB9b` 误断与 2,000 国旗 `O(N^2)` 退化，修复后三后端全绿并通过双平台 CI。
- **命令清单**：
  1. `moon test --target native ./src/utf16`
  2. `moon test --target js ./src/utf16`
  3. `moon test --target wasm-gc ./src/utf16`
  4. `bash scripts/ci.sh`
  5. `git diff --name-only origin/main...HEAD`（仅含允许路径）与 `grep -rn 'extern "' src/`（空输出）
  6. `gh pr checks fenwick-utf16-undo-overlay-parity --watch` 与 `origin/main` 干净克隆 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`
- **立项切片运行记录**（`evidence/d0/slice-metrics.log`、`evidence/d0/audit-check.log`）：
  - 实际处理成员数：`src/utf16` `10` 用例 × 3 后端 + 边界/FFI 门禁
  - 计数：通过 `10` / 失败 `0` / 未知 `0`，零 `extern` FFI（清单：`evidence/d0/slice-metrics.log`、`evidence/d0/audit-check.log`）
  - 实测单位成本：`src/utf16` `0.03–0.05s`/后端，全仓 `ci.sh` `0.65s`（热）/ `3.78s`（冷）。

## 6. 圈计划

| 里程碑 | 状态 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 预计圈数 |
|---|---|---|---|---|---|---|
| M-01 | 已完成 | REQ-1, REQ-2, REQ-3, REQ-6(边界) | 无 | R-01, R-02 | `未闭合编号要求数(down)` (`6 -> 3`) | 1 |
| M-02 | 已完成 | REQ-4, REQ-6(边界) | M-01 | R-03 | `未闭合编号要求数(down)` (`3 -> 2`) | 1 |
| M-03 | 已完成 | REQ-5, REQ-6(边界) | M-02 | R-04 | `未闭合编号要求数(down)` (`2 -> 1`) | 1 |
| M-04 | 已完成 | REQ-6(合入 main 与干净克隆复验) | M-03 | 无 | `未闭合编号要求数(down)` (`1 -> 0`) | 1 |

### M-01（竖切首里程碑：`src/fenwick/` 与 `src/undo/` 行为补齐与重入/精度修复）

- **可观察结果**：`SpanMaxTree::query_max` 在三后端通过随机朴素对账与 100k `O(log N)` 步数测试；`FenwickHeights` 对 `1e18 -> 10.0`/`1e18 -> 0.0`/`1e308` 累加回落精度零中毒且常规更新保持 `O(log N)`；`UndoStack::push` `coalesce` 重入拦截与 `on_release` 计数精确、`DISPOSING` 窗口读查询一致且四层零泄漏。
- **覆盖要求**：REQ-1、REQ-2、REQ-3、REQ-6（文件边界与三后端零警告）。
- **前置里程碑**：无。
- **验收命令**：`bash scripts/ci.sh` + `git diff --name-only origin/main...HEAD` 边界检查 + 零 `extern` FFI 检查。
- **退休风险**：R-01、R-02。
- **进度量**：`未闭合编号要求数(down)`（初值 `6`，完成后降至 `3`）。
- **估算圈数及依据**：`1` 圈（两子包改动集中于 2 个核心 `.mbt` 文件及对应测试，本地 `ci.sh` 仅 `~1–4s`，单步实现 + 单圈干净克隆验收即可闭环）。
- **量反映不了的完成条件**：`src/fenwick/pkg.generated.mbti` 与 `src/undo/pkg.generated.mbti` 通过 `bash scripts/update-mbti.sh` 同步；改动仅限 `src/fenwick/`、`src/undo/`、`docs/fenwick-utf16-undo-overlay-parity/`；检查点已推送至 `origin fenwick-utf16-undo-overlay-parity`。
- **初始步划分**：
  - `M-01.1`：实现 `SpanMaxTree::query_max`、`FenwickHeights` 灾难性抵消与非有限溢出自动重建、`UndoStack::push` `coalesce` 重入互斥锁与 `DISPOSING` 窗口读查询统一；补齐黑白盒回归与对抗测试（先红后绿）；执行 `bash scripts/update-mbti.sh && bash scripts/ci.sh`；提交检查点并推送 `origin fenwick-utf16-undo-overlay-parity`。

### M-02（`src/overlay/` 主轴视口平移策略与可选裁剪模式）

- **可观察结果**：`MainAxisFitPolicy { Shift; ShrinkToAvailable }` 落地；`compute_overlay_layout` 与 `compute_overlay_layout_for_point` 默认 `Shift` 在贴边/单侧不足但安全视口足够时保留完整请求尺寸并平移钳制至安全视口、`max_size` 仍如实报告单侧可用空间，`ShrinkToAvailable` 裁剪至 `avail_chosen`；未改动的 `src/headless_test.mbt` 与 `README.mbt.md` 100% 通过。
- **覆盖要求**：REQ-4、REQ-6（文件边界与 `.mbti` 同步）。
- **前置里程碑**：M-01。
- **验收命令**：`bash scripts/ci.sh` + `git diff --name-only origin/main...HEAD` 边界检查（确认 `src/pkg.generated.mbti` 仅含 `@overlay.compute_overlay_layout*` 参数签名同步且未改 `src/headless.mbt`/`src/headless_test.mbt`/`README.mbt.md`）。
- **退休风险**：R-03。
- **进度量**：`未闭合编号要求数(down)`（完成后从 `3` 降至 `2`）。
- **估算圈数及依据**：`1` 圈（改动集中于 `src/overlay/{types,layout,overlay_test,overlay_wbtest}.mbt` 及自动生成的 `.mbti`）。
- **量反映不了的完成条件**：`src/overlay/pkg.generated.mbti` 与 `src/pkg.generated.mbti` 零漂移；未触碰禁止文件；检查点推送 `origin fenwick-utf16-undo-overlay-parity`。
- **初始步划分**：
  - `M-02.1`：新增 `MainAxisFitPolicy` 并在 `compute_overlay_layout` / `compute_overlay_layout_for_point` 实现 `Shift`（默认）与 `ShrinkToAvailable`；更新并扩充 `src/overlay` 黑白盒测试覆盖 12 方位 × 4 翻转策略 × 2 适配策略及负坐标多屏场景；执行 `bash scripts/update-mbti.sh && bash scripts/ci.sh`；提交检查点并推送 `origin fenwick-utf16-undo-overlay-parity`。

### M-03（`src/utf16/` 扩展字素簇切片、UAX #29 `GB9a`/`GB9b` 与线性化、5 个编辑器算子）

- **可观察结果**：`slice_utf16` 按扩展字素簇边界对齐保护组合变音符/国旗/肤色修饰符/ZWJ 家庭 Emoji，`slice_utf16_codepoints` 保留码点切片；`GB9a`/`GB9b` 断界对称且与前向线性状态机 100% 一致；2,000 连续国旗 `grapheme_count` 呈严格线性 `O(N)`；`replace_utf16_range`、`sanitize_single_line`、`cluster_column_on_line`、`offset_at_cluster_column`、`word_range_at` 全部落地并通过三后端单测。
- **覆盖要求**：REQ-5、REQ-6（文件边界与三后端零警告）。
- **前置里程碑**：M-02。
- **验收命令**：`bash scripts/ci.sh` + `git diff --name-only origin/main...HEAD` 边界检查 + 零 `extern` FFI 检查。
- **退休风险**：R-04。
- **进度量**：`未闭合编号要求数(down)`（完成后从 `2` 降至 `1`）。
- **估算圈数及依据**：`1` 圈（`src/utf16/` 三个源码文件加黑白盒测试，可一次会话完整闭环并提交检查点）。
- **量反映不了的完成条件**：`src/utf16/pkg.generated.mbti` 零漂移；前向线性扫描与 `is_grapheme_boundary` 在含 `GB9a`/`GB9b`/国旗/ZWJ 语料上逐偏移 100% 一致；检查点推送 `origin fenwick-utf16-undo-overlay-parity`。
- **初始步划分**：
  - `M-03.1`：升级 `slice_utf16` 并新增 `slice_utf16_codepoints`；在 `grapheme.mbt` 补齐 `GB9a`/`GB9b` 与 `scan_next_cluster_from_boundary` 线性化 `grapheme_count`；在 `offset.mbt`/`word.mbt` 补齐 5 个编辑器算子；补全黑白盒测试（含 2,000 连续国旗线性步数与耗时断言）；执行 `bash scripts/update-mbti.sh && bash scripts/ci.sh`；提交检查点并推送 `origin fenwick-utf16-undo-overlay-parity`。

### M-04（合入 `main` 与 `origin/main` 干净克隆最终核验）

- **可观察结果**：分支合并最新 `origin/main`（无 rebase）并通过 `bash scripts/ci.sh`；PR 在 GitHub Actions `ubuntu-latest` 与 `macos-latest` 全绿后以 `--merge`（不删分支）合入 `main`；验收者在 `origin/main` 的干净克隆上执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿，且本任务全部 3 条核心目标与 6 条编号要求全部闭合。
- **覆盖要求**：REQ-6（最终合入与全仓干净克隆复验）。
- **前置里程碑**：M-03。
- **验收命令**：
  - `git fetch origin && git merge-base --is-ancestor fenwick-utf16-undo-overlay-parity origin/main`（或合入提交祖先核验）
  - 干净克隆 `origin/main` 上执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`
  - `git diff --name-only 7564b4cfe508df79eb37d23261ebf5d119c7f458..HEAD` 边界检查（排除 `origin/main` 并入的 `Q-01` 改动，核验本分支提交仅改允许路径）
- **退休风险**：无。
- **进度量**：`未闭合编号要求数(down)`（完成后从 `1` 降至 `0`）。
- **估算圈数及依据**：`1` 圈（`git merge origin/main` + PR 创建 + GitHub Actions CI 等待约 1–3 分钟 + `gh pr merge` + 干净克隆验证）。
- **量反映不了的完成条件**：PR checks 全部绿色且已合并至 `main`；未传递 `--delete-branch`；队列文档未被本 worktree 触碰。
- **初始步划分**：
  - `M-04.1`：执行 `git fetch origin && git merge --no-edit origin/main`，核验文件边界并运行 `bash scripts/ci.sh`，`git push -u origin fenwick-utf16-undo-overlay-parity`，创建 PR 并轮询等待全部 GitHub Actions 检查全绿后执行 `gh pr merge fenwick-utf16-undo-overlay-parity --merge`（不传 `--delete-branch`），记录 PR 编号与合并 commit SHA 交验收者在 `origin/main` 干净克隆上复验。

## 7. 估算与硬预算

- **预计总圈数 `C`**：`4`（4 个里程碑各 1 圈；假设每步工作者约 3–8 分钟墙钟，每圈验收约 1–3 分钟墙钟，M-04 含远端 GitHub Actions 等待约 2–4 分钟；无历史任务实测单位成本可引用，以上为结合本地 `ci.sh` `0.65–3.78s` 实测速度给出的初始假设，下一次核对点为 `M-01` 验收完成即 `c = 1`）。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task「价值判断」；当前已用量：`0 美元`）。
  - 圈数或时间硬限额：未设置硬上限（仅首次立项设计修订 `design-round` 上限 `3` 由协议固定）。
