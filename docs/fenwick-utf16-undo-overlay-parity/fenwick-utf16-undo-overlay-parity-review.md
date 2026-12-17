# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | M-02 | src/overlay/overlay_test.mbt 的 assert_result_clean(L31-32) 当前断言 rect <= max_size，该不变量仅适用于 ShrinkToAvailable；M-02.1 更新包内测试时需区分 Shift(rect <= safe_main.len) 与 ShrinkToAvailable(rect <= max_size)，保持 src/headless_test.mbt 零改动。 | note | |
| N-02 | d0 | note | M-01 | D-02 伪代码写作 !self.bit[i].is_finite()；M-01.1 实现时按当前 MoonBit 工具链实际方法（如 !v.is_nan() && !v.is_inf()）编写，确保三后端 --deny-warn 零警告。 | note | |
| N-03 | d0 | note | M-04 | M-04 合并 origin/main 后核验并行文件边界时，优先使用三点范围 git diff --name-only origin/main...HEAD 自动排除并行任务 Q-01 并入 origin/main 的改动，与 C-03 命令清单一致。 | note | |


## d0 · 独立评审结论：通过

- **进入方式**：首次立项的评审（`design-round: 0/3`）
- **独立核验结果**：
  1. **基线与门禁复验**：亲自在当前 worktree（HEAD `7564b4cfe508df79eb37d23261ebf5d119c7f458`，`.deps/delta` HEAD `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`）执行 `bash scripts/ci.sh`（耗时 `0.85s`，`native`/`js`/`wasm-gc` 三后端各 `95/95` 通过、零警告、`.mbti` 零漂移、`.deps/delta` 零污染）与 `grep -rn 'extern "' src/`（零命中），与 `evidence/d0/` 完全一致。
  2. **源码与参考实现交叉核验**：
     - `D-01`：核验 `src/fenwick/span_max_tree.mbt` 1-indexed 满二叉线段树布局及 `basis/main/src/ui/virtual_list.mbt` `MaxWidthTree::query_max`，半开区间 `[start, end)` 钳制与 `O(log N)` 步数界设计成立。
     - `D-02`：核验 `src/fenwick/fenwick.mbt` 与 `src/fenwick/fenwick_wbtest.mbt`（L78 常规 `set_size(idx, 0.0)` 100k `O(log N)` 步数断言），拆分为 `(next > 0.0 && old > next * 1.0e12) || (next == 0.0 && old > 1.0e12)` 与 `add_delta` 非有限检测并覆盖 `swap`，既消除抵消/溢出中毒又不伤常规隐藏行 `O(log N)`。
     - `D-03`：核验 `src/undo/undo_stack.mbt`（L305–426, L526–630）与 `src/undo/undo_test.mbt`（L996–1109），独立 `coalescing` 锁 + 延迟 `drain_redo_entries()` 至 `merge` 返回且存活后执行，结构性消除 `merge` 内触发 `dispose()` 导致 `on_release` 漏调与复活风险；`is_active()` 统一 6 项读查询且 `diagnostics()` 保留物理驻留计数，并与 `R-02` 对旧单测 L1096–1097 的识别一致。
     - `D-04`：核验 `src/overlay/{types,layout,overlay_test}.mbt`、`src/headless_test.mbt`（L718–860, L1053–1088）、`README.mbt.md`（L151–179）、`src/pkg.generated.mbti` 与 `prism/main/src/widgets/overlay.mbt`，确认默认 `MainAxisFitPolicy::Shift` 零破坏顶层测试与 README，且交叉轴 `arrow_offset` 不变量不受影响（包内旧测试断言见 `N-01`）。
     - `D-05`：核验 `src/utf16/{offset,grapheme,word,utf16_test,utf16_wbtest}.mbt` 与 `prism/main/src/editor/utf16.mbt`，确认 `GB9a`/`GB9b` 码位集合与 `Control`/`Extend`/`Extended_Pictographic` 严格互斥，前向状态机 `scan_next_cluster_from_boundary` 与 `is_grapheme_boundary` 在 `Prepend + RI + RI`、`Prepend + ExtPict + ZWJ + ExtPict`、`ExtPict + SpacingMark + ZWJ + ExtPict` 等边界规则一致，且现有 `src/headless_test.mbt` 与 `README.mbt.md` 中所有 `slice_utf16` 调用均在簇边界上，零回归风险。
     - `D-06`：核验并行文件边界、禁止触碰文件清单及隔离 worktree PR+CI 合入流程与 Task 明文约束完全一致。
- **四条评审条件核验**：
  1. 无未反驳的阻塞问题（`blocking: 0`，`note: 3`：`N-01`..`N-03`，不阻塞通过）。
  2. 三条核心目标均有对应契约（`C-01`..`C-03`），字段齐全，残余容忍为 `0`（与 Task 一致）；`REQ-1`..`REQ-6`（含文件边界、零 `extern` FFI、三后端零警告等全称要求）均写明确立方式。
  3. 每份契约均已在真实切片上运行并有计数与实测单位成本，未验证部分列入 `R-01`..`R-04`，圈数估算 `C = 4` 基于实测速度并标明假设，硬预算（`0 美元`）与估算分开。
  4. `R-01`..`R-04` 均有消除方式与分支，按返工检验均无未退休的立项期返工义务；`M-01` 为端到端可运行、可验收的竖切片并退休 `R-01`、`R-02`。
- **最终结论**：**通过**（已将状态头置为 `status: 实现中`，`next-step` 指向 `M-01.1`，并初始化验收记录「下一步要达成的结果」）。
