# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02/R-05 | 上游 @delta 的 OwnerScope::is_alive() 在 DISPOSING 期间仍返回 true（见 .deps/delta/src/core/core_wbtest.mbt:2360），检测 DISPOSING 不可仅依赖 is_alive()，必须以 rt.try_create_child_scope(owner=...) is None 作为权威拦截信号，并辅以 on_cleanup 标志覆盖已销毁阶段。 | note | |
| N-02 | d0 | note | D-02 | 同批次复合补丁若先插入新槽 k(v1) 后又将该新槽 SetAt 改为 other（同时保留原位置已有 k(v0)），不可让临时 latest_val[k] 误覆写原存活槽的 item_atom；Phase 3 索引更新须基于受影响区间或 ReorderInfo::for_each_moved_dest，避免尾插/SetAt/局部 Swap 退化为 O(N) 扫描。 | note | |
| N-03 | d0 | note | D-03 | TreeProjection 同时接收 TreeNodeInput.expanded 与可选外部 expanded_keys: @delta.RxSet[K] 时，M-02.1 需明确初始权威合并策略及显式 expand/collapse 与外部 RxSet 的防重入同步语义；外部传入 target 时需校验 target.is_alive() && !target.is_readonly()，防止销毁顺序反转或只读列表触发 abort。 | note | |
| N-04 | d0 | note | C-01/R-02 | 测试非法 Splice/SetAt/非双射 ReorderInfo 时，可通过 @delta.RxList::patch_channel().emit_batch(...) 与 @delta.ReorderInfo::from_moves(...) 走真实订阅通道注入，并覆盖原子拒绝后调用 resync() 恢复一致的路径。 | note | |


## 评审结论（首次立项 d=0）

- **结论**：`通过`
- **四条件逐项核验**：
  1. **无未反驳阻塞问题**：逐条核验 `D-01..D-05` 与 Task 核心目标 1–3、`R-01..R-10`、L2 接缝契约 §3.1/§3.5、项目画像与队列 Q-02 共同约定，无架构/接口/范围/约束冲突；4 项实现期提醒已记为 `note`（`N-01..N-04`），不阻塞通过。
  2. **验收契约与编号要求确立方式齐全**：核心目标 1–3 对应 `C-01`、`C-02`、`C-03`，适用条件、人口权威来源、信任基、未知即失败、残余容忍（均为 `0`，与 Task「价值判断」一致）、资格化方式字段齐全；`R-01..R-10` 均写明确立方式。
  3. **真实切片运行、单位成本与估算/硬预算分离**：亲自复跑基线 `bash scripts/ci.sh`（1/1 测试在 `native`/`js`/`wasm-gc` 三后端 `--deny-warn` 全绿，`.deps/delta` 零污染，实测 ~1s），核实 `git rev-parse HEAD = 5138cd5e0d6f5d15d7e96ff7af51efb8cc19d7f8` 及 `gh auth status` 已认证；未验证项列为 `R-02..R-04`；估算 `C = 5` 标明假设与下一次核对点（`M-01.1` 验收结束），硬预算（`0 美元`）独立列出。
  4. **风险与竖切片**：亲自阅读 `.deps/delta/src/core/scope.mbt:33-52`、`runtime.mbt:2021-2028`、`core_wbtest.mbt:2350-2371` 与 `.deps/delta/src/patch/{types,channel}.mbt`，证实立项期义务 `R-01` 退休证据真实成立；`R-02..R-04` 均有明确消除方式与分支；`M-01` 为端到端竖切片（建包 `src/reconcile/` -> `KeyedReconciler` -> 三后端测试与 `ci.sh`）。
- **状态头更新**：`status: 实现中`，`next-step: M-01.1`。
