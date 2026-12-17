# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02 KeyedReconciler/TreeProjection DISPOSING 窗口期 record_error 口径 | 既有基线测试 src/reconcile/tree_projection_test.mbt:616-658 明确断言 DISPOSING 窗口期拒绝时经 record_error(ParentScopeDisposed) 触发 on_error(ParentScopeDisposed)；实现时应保留 record_error(ParentScopeDisposed) 错误通道语义，保证零数据/拓扑变更、零 mount/on_update/on_move/on_unmount/apply 回调触发与零子作用域分配，避免破坏既有测试 | note | |
| N-02 | d0 | note | D-02 diagnostics() 与构造期活性复核一致性 | KeyedReconciler::diagnostics()(line 355)、TreeProjection::diagnostics()(line 793) 及构造末段活性检查(keyed_reconciler.mbt:146,186; tree_projection.mbt:430) 建议同步复用 is_alive()/is_parent_active()，避免 DISPOSING 窗口期 diagnostics() 与 is_alive() 口径分歧并关闭构造期 mount 回调触发父级 DISPOSING 的窗口 | note | |
| N-03 | d0 | note | D-03 dirty_index_from 尾插公式与 Collapse 趟重入防越界 | 插入点位于 insert_pos 时若要尾部追加真正零重标，应使用 if insert_pos <= dirty_index_from { insert_pos + ins_len } else { dirty_index_from }（原 min(dirty_index_from, pos + ins_len) 对尾插仅停在 old_len）；collapse 后仅移位 pos + 1 之后，下界可紧缩为 pos + 1；且 apply_expanded_patches Collapse 趟内 removed_scopes[i].dispose() 会同步触发节点 on_cleanup，每次迭代宜先判 is_parent_active() 并校验 visible_keys[cur_pos] == k（异常重入时退回 visible_index_of(k)） | note | |
| N-04 | d0 | note | C-01 跨兄弟 DISPOSING 对抗用例须覆盖无子作用域分配的变更入口 | 既有基线 keyed_reconciler_test.mbt:589 仅测新增键 Splice（靠 Phase 2 分配拦截）；M-01 回归单测须覆盖不触发新作用域分配的变更（KeyedReconciler 的 SetAt/Reorder/纯删除 Splice/Clear/resync，TreeProjection 的 collapse/update_data/remove_subtree/叶子 expand/toggle，以及 UndoStack 的 push/undo/redo/break_coalescing/clear）以证明 ScopedAction 入口拦截先红后绿生效 | note | |


---

## d0 — 独立评审结论（首次立项的评审）

- **结论**：**`通过`**（四个评审条件全部成立；`0` 项阻塞问题、`4` 项非阻塞注意事项 `N-01..N-04`、`0` 项范围外条目）。
- **四条件独立核验**：
  1. **无未反驳阻塞问题（概念 6）**：逐一核查 `D-01..D-06` 对应真实源码与上游 `.deps/delta`（提交 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`）：
     - `D-01`：核实 `.github/workflows/ci.yml:28` 仍锁定 `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`、`moon.mod:14` 含 `TableModel`/`FormModel`，且远端 `7a803b7` 已存在。
     - `D-02`：核实 `.deps/delta/src/core/scoped.mbt`、`runtime.mbt:882-900,1859-1907`、`diagnostics.mbt:52-59` 与 `scoped_test.mbt:525-596`：`ScopedAction::empty(rt, owner=child_scope)` 不分配额外 Arena 节点，清理闭包仅捕获 `ScopedCellState`，`is_alive()` 通过位掩码同时检查 `SCOPE_FLAG_ALIVE` 与 `!SCOPE_FLAG_DISPOSING`。记 `N-01`、`N-02`、`N-04` 澄清局部实现与用例口径。
     - `D-03`：核实 `src/reconcile/tree_projection.mbt` 全部 `visible_keys` 变更点及 `apply_expanded_patches` 两趟拓扑不变量（可见 `!rendered_expanded` 节点两两严格不交）；记 `N-03` 提示尾插公式与 Collapse 趟重入保护。
     - `D-04`：核实 `src/fenwick/fenwick.mbt:447-550` 与 `scroll_anchor.mbt:5-13`，正总高与全零表下 `+Infinity` 均单调对齐 `index_at_offset(+Infinity)` 与 `clamp_scroll_offset(+Infinity)`，`NaN`/`-Infinity` 仍归一 `0.0`。
     - `D-05`：核实 `.deps/delta/src/patch/types.mbt:170-260`、`src/fenwick/fenwick.mbt:256-349`、`src/reconcile/reorder.mbt:6-79` 及 `src/fenwick/fenwick_test.mbt:328-344`，双包零互依赖且规则完全对齐。
     - `D-06`：核实 `src/utf16/grapheme.mbt:1-353` 实现的规则集合与 6 个公开函数文档范围一致。
  2. **验收契约与编号要求覆盖**：核心目标 1–3 对应 `C-01..C-03`，字段齐全，残余容忍与 Task「价值判断」一致均为 `0`；核对 `src/{undo,reconcile,utf16}/pkg.generated.mbti` 确认 `C-01`（3 类绑定 `OwnerScope` 类型共 16 个公开变更入口）、`C-02`（`TreeProjection` 全部拓扑入口）、`C-03`（`grapheme.mbt` 全部 6 个公开函数等）人口派生权威无遗漏；`REQ-01..REQ-08` 均有明确确立方式。
  3. **真实切片运行与估算**：独立复跑 `bash scripts/ci.sh`（热缓存 `0.96s`，`native`/`js`/`wasm-gc` 三后端 `86/86` 通过、`.deps/delta` 指向 `7a803b7` 且零污染），与 `evidence/d0/` 一致；`C = 3` 引用上一任务 `Q-05` 实测单位成本并标明假设，硬预算（`0 美元`）与估算分离。
  4. **风险清单与首里程碑竖切**：`R-01..R-03` 均有明确消除方式与分支；`M-01` 竖切 `[P2-5]` + `[P1-1]` 并退休最高风险 `R-01`。
- **状态头更新**：`status: 实现中`、`next-step: M-01-S1`；已初始化 `docs/headless-v1-hardening/headless-v1-hardening-acceptance.md`。
