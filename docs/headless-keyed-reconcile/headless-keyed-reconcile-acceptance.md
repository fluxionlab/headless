# 验收记录：headless-keyed-reconcile

## 未闭合缺陷

（暂无阻塞性实现缺陷。圈 3 在提交 `2b9999a` / 代码 `91b5f6f` 的干净克隆上独立完成 `M-02.1` 复验：`DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 在 `native`/`js`/`wasm-gc` 三后端 17/17 全部通过、0 警告、`.mbti` 零漂移、`.deps/delta` 零污染、无任何 `extern` 声明；`git diff --name-only origin/main...HEAD` 严格仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`；逐行审查 `src/reconcile/tree_projection.mbt`（1,658 行）确认全树遍历 100% 显式栈无递归。独立核定 `m02_checks_passed = 4/7`（完整通过契约 `C-02` ①、③、⑤、⑥；校正工作者自报的 `5`，因 ④ 尚缺外部 `RxSet::delete` 直接驱动折叠及外部 `RxSet` 修改折叠子树内隐藏节点展开态的断言，纳入 `M-02.2` 补全）。另记一项非阻塞加固点交 `M-02.2` 顺带闭合：`apply_expanded_patches` 局部提交失败回滚分支目前仅还原 `to_expand`，需同步覆盖 `to_collapse`（或前置校验 `target` 可写性）以保证失败后 `nodes[k].expanded == visible_entries[k].rendered_expanded` 严格一致。）

## 根因与范围

（暂无实现缺陷卡片。）

## 下一步要达成的结果

- **归属**：`M-02` · 步 `M-02.2`（`TreeProjection[T, K]` 深树压测、高阶响应式 `RxSet` 同步、联合管线与随机参考模型全量收口，并标 `M-02` `待审`）
- **输入范围与适用条件**：
  - 仅在 `src/reconcile/`（包 `fluxionlab/headless/reconcile`，仅依赖 `fluxionlab/delta` 与 MoonBit 标准库，严禁任何 FFI/`extern`）与 `docs/headless-keyed-reconcile/` 内新增/修改文件；严禁修改 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包及只读上游 `.deps/delta`。
  - 严格对齐设计文档 `D-03`、`D-04`、`R-03(TreeProjection)`、`R-04` 与契约 `C-02` 全部 ①–⑦ 检查组；如修改源码须运行 `bash scripts/update-mbti.sh` 保持 `src/reconcile/pkg.generated.mbti` 零漂移。
- **必须成立的不变量与判定标准**：
  1. **`5,000+` 节点深链树与宽树非递归压测（闭合 `C-02` ②、退休 `R-04`）**：在 `native`、`js`、`wasm-gc` 三后端实跑 `5,000+` 深度单链树与宽树构造、逐级/根部展开与折叠及子树移除零爆栈；订阅目标 `RxList::on_change` 断言单次根/中段展开与折叠仅发 **1 条精确局部 `Splice`**（长度严格等于 `|Δ_visible|`），存活兄弟零 `SetAt`/`ReplaceAll` 且 `ScopeId` 不变；折叠后 `rt.diagnostics().active_scopes` 与 `active_atoms` 精确回落至折叠前基线。
  2. **响应式 `RxSet` 完整覆盖与局部失败不变量（闭合 `C-02` ④）**：补齐外部 `RxSet::delete` 直接驱动可见节点折叠（断言单条局部 `Splice` 与后代作用域即释）、外部 `RxSet::add`/`delete` 变更隐藏节点（折叠祖先之下）展开态（折叠期间 0 `Splice`，后续展开祖先时生效）、以及多键乱序混合折叠+展开 `RxSet::replace`/`clear`（含子键先于父键）的正确性断言；确保 `apply_expanded_patches` 在外部 `target` 中途销毁导致局部失败时，已未渲染的 `to_collapse` 与 `to_expand` 均保持 `nodes[k].expanded == visible_entries[k].rendered_expanded` 一致（或前置校验原子拒绝）。
  3. **`TreeProjection -> KeyedReconciler` 联合管线、随机参考模型与 Perceus RC 闭包环压测（闭合 `C-02` ⑦、退休 `R-03(TreeProjection)`）**：
     - 端到端连接 `TreeProjection.target()` 到 `KeyedReconciler`，验证展开/折叠/增删子树/原地 `update_data` 时存活兄弟节点在 `KeyedReconciler` 中 100% 保活 `ScopeId`（零 unmount+remount），隐藏后代批末精确一次 unmount，且组合销毁后 `reconciler.diagnostics().is_clean() && projection.diagnostics().is_clean() && rt.diagnostics().is_clean()`。
     - 编写独立朴素树参考模型（与 `TreeProjection` 内部增量状态独立实现），以固定确定性种子执行随机交错操作序列（`expand`、`collapse`、`toggle`、`RxSet` 的 `add`/`delete`/`replace`/`clear`、`insert_subtree`/`insert_subtree_with_accessor`、`remove_subtree`、`update_data` 与重复 key/缺失节点/越界索引非法操作），逐操作断言 `visible_keys`、`target` 内容、深度、父指针、`expanded`、`has_children` 及作用域计数 100% 一致。
     - 构造显式 Perceus RC 闭包环（`data_eq` / `on_error` 闭包捕获外部状态与对 `TreeProjection` 的 `Ref`）并验证显式 `dispose()` 与父作用域级联销毁两条路径及多轮创建/展开/折叠/销毁压测后，均满足 `projection.diagnostics().is_clean() && rt.diagnostics().is_clean()`。
  4. **三后端全量门禁与边界洁净（`R-01`、`R-08`、`R-09`）**：全量 `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端全部退出 `0`（0 警告、`.mbti` 零漂移、`.deps/delta` 零污染），`M-01` 既有 11 组与根包测试零退化，`git diff --name-only origin/main...HEAD` 严格仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`。
- **完成条件**：
  1. 契约 `C-02` 全部 `7/7` 检查组（①–⑦）及 `R-03(TreeProjection)`、`R-04` 消除证据全部落地并通过三后端全量 `bash scripts/ci.sh`，日志保存至 `docs/headless-keyed-reconcile/evidence/cycle-4/`。
  2. 完成交付前自查（含 `git diff --name-only origin/main...HEAD` 边界检查与零 `extern`/零递归复核），将设计文档 `M-02` 状态标为 `待审`（不标 `已完成`）。
  3. 提交检查点并推送至 `origin headless-keyed-reconcile`，在本文末尾填写「工作者提案」。
- **下一圈可二元判定的预期（供验收者核对）**：
  1. 在最后提交的干净克隆上执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 在 `native`/`js`/`wasm-gc` 三后端全部退出 `0`（0 警告、`.mbti` 零漂移、`.deps/delta` 零污染），`M-01` 既有 11 组与根包测试零退化，契约 `C-02` 全部 `7/7` 检查组获独立确认通过，`R-03` 与 `R-04` 可退休并可将 `M-02` 标为 `已完成`。
  2. `git diff --name-only origin/main...HEAD` 严格仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`，且 `src/reconcile/` 保持零 `extern` 与 `TreeProjection` 全路径零递归。
- **预计投入**：工作者墙钟 `4–8 分钟`，验收者墙钟 `2–4 分钟`。

## 门禁

- **当前应红 / 待补**：`M-02` 尚余 `C-02` 检查组 ②（`5,000+` 深链树与宽树压测）、④ 尾部场景（外部 `RxSet::delete` 直接折叠与隐藏节点展开态同步）与 ⑦（`TreeProjection -> KeyedReconciler` 联合管线 + 确定性随机参考模型对照），以及 `R-03(TreeProjection)` 显式闭包环压测与 `R-04` 消除验证（当前 `m02_checks_passed = 4/7`）。
- **完成应绿**：
  - `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`（格式、`.mbti` 零漂移、三后端 `--deny-warn` 检查与全量测试、`.deps/delta` 零污染）
  - `git diff --name-only origin/main...HEAD` 仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`
- **不得退化**：根包 `src/` 测试、已完成里程碑 `M-01` 的全部 11 组 `KeyedReconciler` 单测与 `M-02.1` 已有 5 组 `TreeProjection` 单测保持 100% 通过；`.deps/delta` 保持零污染。

## 工作者提案

- **检查点提交**：代码检查点 `7888a40013b7b51f54f552db673eaea1d0c4dcc1`（`test(reconcile): add M-02.2 deep/wide stress, RxSet, pipeline, random model, Perceus tests and harden apply_expanded_patches`），文档/证据提交同步推送至 `origin headless-keyed-reconcile`。
- **本步做了什么**：
  1. **闭合 `apply_expanded_patches` 局部失败一致性加固**（`src/reconcile/tree_projection.mbt`）：在 Phase 2 提交前对需写 `target` 的可见折叠/展开操作前置校验 `!self.target.is_alive() || self.target.is_readonly()` 并全量原子回滚 `changed_prev`；同时在 `apply_err` 的 `any_committed == true` 回滚分支对称还原 `to_collapse`（`if vis.rendered_expanded { rec.expanded = true }`）与 `to_expand`，保证任何失败路径后均严格满足 `nodes[k].expanded == visible_entries[k].rendered_expanded`。
     - **先红后绿证据**（`docs/headless-keyed-reconcile/evidence/cycle-4/m02-2-red-green.txt`）：在修复前代码上运行 `M-02.2 [G4]` 中 `Case B`（外部 `target` 销毁后 `apply_expanded_patches([Delete("leaf_c"), Delete("branch_c")])`），目标断言 `assert_eq(fail_proj.is_expanded("branch_c"), true)` 精确失败（`false != true`）；应用修复后同用例通过（1/1 passed）。
     - **同类范围排查**：检查 `TreeProjection` 全文件所有修改 `rec.expanded` 与写 `self.target` 的入口（`set_expanded`、`apply_expanded_patches`、`insert_subtree`/`insert_subtree_with_accessor`、`remove_subtree`、`update_data`），确认 `set_expanded`/`insert_*`/`remove_subtree` 均已前置校验或原子恢复，`apply_expanded_patches` 为唯一缺口并已闭合。
  2. **新增 5 组三后端高阶对抗与压测测试**（`src/reconcile/tree_projection_adversarial_test.mbt`），补全契约 `C-02` 全部 ①–⑦ 组并覆盖 `R-03(TreeProjection)` 与 `R-04`：
     - `M-02.2 [G2 / R-04]`：`5,005` 深度单链树（`try_new` 根/中段展开折叠与深子树移除、`try_new_with_accessor` 逐级 + 批量 5,000 节点展开折叠）及 `5,050` 节点宽树（50 分支 × 100 叶）三后端零爆栈；断言每次展开/折叠仅发出 strictly 1 条精确局部 `Splice`、存活兄弟零 `SetAt`/`ReplaceAll` 且 `ScopeId` 与 autorun 计数不变，折叠后 `rt.diagnostics().active_scopes` 与 `active_atoms` 严格回落至折叠前基线。
     - `M-02.2 [G4]`：外部 `RxSet::delete` 直接驱动可见折叠（单条 `Splice` + 作用域即时释放）、外部 `RxSet::add`/`delete` 变更折叠祖先下隐藏节点展开态（0 `Splice`，后续展开生效）、多键乱序（子键先于父键 + 幽灵键）混合折叠+展开 `RxSet::replace`/`clear`、预置外部 `RxSet` 键与懒加载子树联动，以及外部 `target` 中途销毁时 `replace` / 纯 collapse / 纯 expand 三类 `apply_expanded_patches` 失败原子回滚一致性断言。
     - `M-02.2 [G7a]`：`TreeProjection -> KeyedReconciler` 端到端联合管线，验证展开、原地 `update_data`（0 reconciler 批次/0 unmount）、增删子树、折叠与 `RxSet::replace` 混合切换期间存活兄弟在 `KeyedReconciler` 中 100% 保活 `ScopeId` 与 `generation`，隐藏后代批末精确 1 次 cleanup，显式与父级联销毁双路径均满足三层 `is_clean()`。
     - `M-02.2 [G7b]`：独立无缓存显式栈 `NaiveTreeRefModel`，以固定确定性种子（`2026121602U` 内部 `RxSet`、`2026121603U` 外部 `RxSet`）各运行 220 步（共 440 步）随机交错操作（覆盖 `expand`/`collapse`/`toggle`/`insert_subtree`/`insert_subtree_with_accessor`/`remove_subtree`/`update_data`/`RxSet` 四类操作及 `DuplicateKey`/`NodeNotFound`/`InvalidIndex` 非法操作，断言每类操作命中次数均 `> 0`），逐操作断言 `visible_keys`、`target` 全字段、`node_snapshot`、`proj.diagnostics()` 与 `rt.diagnostics()` 100% 一致，且单节点变更仅发至多 1 条 `Splice`。
     - `M-02.2 [G7c / R-03]`：构造 `data_eq` 与 `on_error` 显式捕获 `Ref[TreeProjection?]` 的直接 Perceus RC 闭包环，验证显式 `dispose()`（含幂等二次调用）、父作用域级联销毁两条路径及 200 轮创建/操作/销毁压测后 `retained_closures == 0` 且 `proj.diagnostics().is_clean() && rt.diagnostics().is_clean()`。
- **实际投入**：工作者墙钟约 `6 分钟`（符合预计 `4–8 分钟`）。
- **对照预期的完成情况**：
  - `M-02.2` 全部 4 项必须成立的不变量与 3 项完成条件已达成：`bash scripts/ci.sh` 在 `native`/`js`/`wasm-gc` 三后端 22/22 全部通过（0 警告、`.mbti` 零漂移、`.deps/delta` 零污染），根包 1 组、`M-01` 11 组与 `M-02.1` 5 组零退化；`git diff --name-only origin/main...HEAD` 严格仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`；静态复核 `src/reconcile/` 零 `extern`、`tree_projection.mbt` 零递归。已将设计文档 `M-02` 标为 `待审`。
- **进度量的本步值及来源**：提报 `m02_checks_passed = 7`（契约 `C-02` ①–⑦ 全部 7 项检查组已落地并在三后端通过，来源：`docs/headless-keyed-reconcile/evidence/cycle-4/m02-2-ci.txt` 与 `m02-2-red-green.txt`，最终数值由验收者独立核定）。
- **下一步提案及理由**：请验收者在最后提交的干净克隆上执行 `M-02` 全量验收；通过后将 `R-03`、`R-04` 标为 `已退休`、`M-02` 标为 `已完成`，进入 `M-03.1`（合并最新 `origin/main`、强隔离边界复核、`PR+CI` 合入 `main`）。
- **复评或换量提案**：无（进度正常，预计总圈数 `C = 5` 仍准确；若 `M-02` 验收通过，验收者按圈计划切入 `M-03` 并换量为 `m03_gates_passed(up)`）。
- **向主 agent 提过的问题及得到的回答**：无（Task、设计与验收记录定义清晰，无需额外澄清）。
