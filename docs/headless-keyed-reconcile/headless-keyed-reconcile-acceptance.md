# 验收记录：headless-keyed-reconcile

## 未闭合缺陷

（暂无阻塞性实现缺陷。圈 2 在提交 `fe3b2c7` / `af1877c` 的干净克隆上独立完成 `M-01` 全量复验：`DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 在 `native`/`js`/`wasm-gc` 三后端 12/12 全部通过、0 警告、`.mbti` 零漂移、`.deps/delta` 零污染、无任何 `extern` 声明；`git diff --name-only origin/main...HEAD` 严格仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`；契约 `C-01` 全部 `7/7` 检查组获独立确认通过，`R-02` 已退休、`R-03(KeyedReconciler)` 满足，`M-01` 已标为 `已完成`。）

## 根因与范围

（暂无实现缺陷卡片。）

## 下一步要达成的结果

- **归属**：`M-02` · 步 `M-02.1`（`TreeProjection[T, K]` 核心非递归层级树拍平投影、局部 `Splice` 展开/折叠与基础三后端验证）
- **输入范围与适用条件**：
  - 仅在 `src/reconcile/`（包 `fluxionlab/headless/reconcile`，仅依赖 `fluxionlab/delta` 与 MoonBit 标准库，严禁任何 FFI/`extern`）与 `docs/headless-keyed-reconcile/` 内新增/修改文件；严禁修改 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包及只读上游 `.deps/delta`。
  - 严格对齐设计文档 `D-03`、`D-04` 与任务要求 `R-01`、`R-06`、`R-07`、`R-08`、`R-09` 及评审注意事项 `N-03`；公开索引与计数统一使用 `Int32`，顶层项以 `///|` 分隔，接口通过 `bash scripts/update-mbti.sh` 同步至 `src/reconcile/pkg.generated.mbti`。
- **必须成立的不变量与判定标准**：
  1. **双入口构造与输入校验（覆盖 `C-02` ①、⑤ 基础）**：提供 `TreeProjection::try_new`（`Array[TreeNodeInput[T, K]]`）与 `TreeProjection::try_new_with_accessor`（`roots`, `key_of`, `children_of`）两个构造入口；全树范围（含折叠子树）存在重复 key 时原子返回 `Err(DuplicateKey(k))` 且零泄漏；父作用域已销毁或处于 `DISPOSING` 时经 `rt.try_create_child_scope(owner~)` 拒绝返回 `Err(ParentScopeDisposed)` 且零 Arena 分配；外部传入 `target` 若已销毁或只读时必须拒绝并返回结构化错误而不 abort（对应评审 `N-03`）。
  2. **100% 显式栈非递归遍历（对应 `R-06`）**：全模块内所有树解析、可见后代收集、子树移除与深度维护严禁使用任何递归函数调用。
  3. **精确局部 `Splice` 展开/折叠与兄弟零重建（覆盖 `C-02` ③ 核心）**：展开或折叠任意单个可见节点时，向目标 `@delta.RxList[FlattenedTreeNode[T, K]]` 仅发出 **1 条精确局部 `Splice`**（删除/插入长度严格等于实际变更的可见后代数量 `O(|Δ_visible|)`），不触发存活兄弟节点的 `SetAt` 或 `ReplaceAll`，存活兄弟的 `node_scope`（`ScopeId`）与实例保持不变。
  4. **响应式展开键与命令式操作一致（覆盖 `C-02` ④ 核心及 `N-03`）**：支持可选外部/内部 `@delta.RxSet[K]`（消费 `SetPatch` 之 `Add`/`Delete`/`Replace`）与显式展开/折叠/切换及树节点增删改操作；初始展开状态合并语义明确且命令式操作与外部 `RxSet` 同步防重入、幂等不重复插入或误删。
  5. **折叠即释与双层零泄漏（覆盖 `C-02` ⑥ 核心）**：每个当前可见节点持有独立子 `node_scope`；节点折叠时被隐藏后代的 `node_scope` 及挂在其上的 `Atom`/订阅立即释放（`rt.diagnostics().active_scopes` 与 `active_atoms` 精确回落）；显式 `dispose()` 与父作用域级联销毁两条路径均清零全部闭包槽位、订阅与映射，满足 `projection.diagnostics().is_clean() && rt.diagnostics().is_clean()`（外部 `target` 仅清空内容，不销毁外部 `target` 本身）。
- **完成条件**：
  1. 在 `src/reconcile/` 完成 `TreeNodeInput`、`FlattenedTreeNode`、`TreeProjectionStats`、`TreeProjection` 全部核心公开 API 及基础三后端单测（覆盖 `C-02` 至少 `4/7` 检查组，含双入口构造、局部 `Splice` 与存活兄弟零重建、响应式 `RxSet` 同步、全树重复 key 与 `DISPOSING`/非法外部 `target` 拦截、折叠即释与双销毁路径 `is_clean()`）。
  2. 运行 `bash scripts/update-mbti.sh` 同步 `src/reconcile/pkg.generated.mbti`，且 `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端全部退出 `0`（零警告、`.mbti` 零漂移、`.deps/delta` 零污染），日志保存至 `docs/headless-keyed-reconcile/evidence/cycle-3/`。
  3. `git diff --name-only origin/main...HEAD` 严格仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`。
  4. 保持 `M-02` 为 `开放`（`5,000` 深链树压测、多键乱序 `RxSet`、`TreeProjection -> KeyedReconciler` 联合管线及随机参考模型对照留待 `M-02.2`），提交检查点并推送至 `origin headless-keyed-reconcile`，在本文末尾填写「工作者提案」。
- **下一圈可二元判定的预期（供验收者核对）**：
  1. 在最后提交的干净克隆上执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 对 `native`/`js`/`wasm-gc` 三后端全部退出 `0`（0 警告、`.mbti` 零漂移、`.deps/delta` 零污染），`M-01` 既有 11 组 `KeyedReconciler` 测试与根包测试零退化，且 `TreeProjection` 核心单测核定 `m02_checks_passed >= 4`。
  2. `src/reconcile/` 内 `TreeProjection` 全部树遍历路径经源码审查确认 100% 显式栈无递归调用，且 `git diff --name-only origin/main...HEAD` 严格仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`。
- **预计投入**：工作者墙钟 `4–8 分钟`，验收者墙钟 `2–4 分钟`。

## 门禁

- **当前应红 / 待补**：`M-02` 尚未实现（`m02_checks_passed = 0/7`），`src/reconcile/` 尚无 `TreeProjection`、`FlattenedTreeNode`、`TreeNodeInput` 及相关三后端测试。
- **完成应绿**：
  - `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`（格式、`.mbti` 零漂移、三后端 `--deny-warn` 检查与全量测试、`.deps/delta` 零污染）
  - `git diff --name-only origin/main...HEAD` 仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`
- **不得退化**：根包 `src/` 测试与已完成里程碑 `M-01` 的全部 11 组 `KeyedReconciler` 单测保持 100% 通过；`.deps/delta` 保持零污染。

## 工作者提案

- **步编号与归属**：`M-02.1`（`M-02` 保持 `开放`；`5,000` 深链树/宽树压测、多键乱序 `RxSet` 高阶场景、`TreeProjection -> KeyedReconciler` 联合管线及确定性随机参考模型对照留待 `M-02.2`）
- **代码检查点提交**：`91b5f6f`（`feat(reconcile): implement TreeProjection explicit-stack core and M-02.1 tests`）
- **本步完成了什么**：
  1. 在 `src/reconcile/types.mbt` 新增 `TreeNodeInput[T, K]`（含 `TreeNodeInput::new`）、`FlattenedTreeNode[T, K]`（暴露只读 `key`、`parent`、`depth`、`scope_id` 及细粒度 `data` / `expanded` / `has_children` `@delta.Atom`）、`TreeNodeSnapshot[T, K]` 与 `TreeProjectionStats`；全部索引与计数采用 `Int32`，顶层项以 `///|` 分隔。
  2. 在 `src/reconcile/tree_projection.mbt` 实现 100% 显式栈无递归的 `TreeProjection[T, K]`：
     - **双入口构造**：`TreeProjection::try_new` 与 `TreeProjection::try_new_with_accessor`（单遍显式栈解析，每个节点严格调用一次 `key_of` / `children_of`）；
     - **全树唯一性与生命周期守卫**：在分配任何 `OwnerScope` 前原子校验外部 `target`（`is_alive() && !is_readonly()`）、外部 `expanded_keys`（`is_alive()`）及全树（含折叠子树）key 唯一性；所有 `projection_scope` 与每可见节点独立 `node_scope` 均经 `rt.try_create_child_scope` 分配，拒绝已销毁与 `DISPOSING` 父作用域且零 Arena 分配；
     - **精确局部 `Splice` 与存活兄弟零重建**：单节点展开/折叠、`insert_subtree` / `insert_subtree_with_accessor` 与 `remove_subtree` 均向目标 `RxList` 仅发出单条精确局部 `Splice`（`O(|Δ_visible|)`），`update_data` 与 `expanded` / `has_children` 通过细粒度 `Atom` 原地更新，零 `SetAt` / `ReplaceAll` 退化；
     - **对齐 `N-03` 的初始合并与防重入同步**：传入外部 `expanded_keys : @delta.RxSet[K]` 时以其为初始及响应式单一权威；未传时由节点输入初始化内部 owned `RxSet[K]`；命令式 `expand` / `collapse` / `toggle` / `set_expanded` 与外部可写 `RxSet` 经 `syncing_expanded_set` 守卫 + `rendered_expanded` 幂等差量同步防重入（兼顾 `SyncScheduler`、`QueueScheduler` 与 `rt.batch`），并对只读派生 `RxSet` 允许响应式同步而安全拒绝命令式写回；
     - **折叠即释与 Perceus RC 零泄漏**：折叠节点时立即释放全部被隐藏后代的 `node_scope` 与 `Atom`；显式 `dispose()` 与父作用域级联销毁两条路径幂等清零 `data_eq`、`on_error`、`expanded_sub`、`owner` 与全内部容器，对外部 `target` 仅清空内容不销毁外部列表本身，销毁后 `projection.diagnostics().is_clean() && rt.diagnostics().is_clean()`。
  3. 在 `src/reconcile/tree_projection_test.mbt` 新增 5 组三后端单测（`M-02.1 [G1]`、`[G3]`、`[G4]`、`[G5]`、`[G6]`），覆盖 `C-02` 检查组 ①、③、④、⑤、⑥ 核心场景；运行 `bash scripts/update-mbti.sh` 同步 `src/reconcile/pkg.generated.mbti` 并通过全量 `bash scripts/ci.sh`（日志见 `docs/headless-keyed-reconcile/evidence/cycle-3/m02-1-ci.txt`）。
- **实际投入**：工作者墙钟 ~9 分钟；本步未向主 agent 提问（全部语义由 `D-03`、`D-04` 与 `N-03` 充分界定）。
- **对照预期的完成情况**：
  - 全量门禁 `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端全部退出 `0`（17/17 通过：1 根包 + 11 既有 `KeyedReconciler` 零退化 + 5 新增 `TreeProjection` 核心检查组），0 警告，`.mbti` 零漂移，`.deps/delta` 零污染。
  - `src/reconcile/` 无任何 `extern` 声明，全 `tree_projection.mbt` 100% 显式栈无递归调用；`git diff --name-only origin/main...HEAD` 严格仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`（格式化时曾误触 `moon.mod`，已在提交前还原确认无越界变更）。
- **进度量本步值及来源**：建议验收者核定 `m02_checks_passed = 5`（对应 `C-02` 检查组 ①、③、④、⑤、⑥ 已由 `M-02.1 [G1/G3/G4/G5/G6]` 在三后端验证通过；证据：`docs/headless-keyed-reconcile/evidence/cycle-3/m02-1-ci.txt`）。
- **下一步提案及理由**：提案在圈 3 验收通过后进入 **`M-02.2`**，补齐契约 `C-02` 剩余 ②（`5,000` 节点深链树与宽树三后端零爆栈压测）与 ⑦（`TreeProjection -> KeyedReconciler` 联合管线 + 确定性种子随机树操作参考模型对照 + 多键乱序 `RxSet` 高阶组合 + Perceus 闭包环压测），退休风险 `R-03(TreeProjection)` 与 `R-04` 并将 `M-02` 标为 `待审`。
- **复评或换量提案**：无（进展与 `C = 5` 估算一致）。
- **向主 agent 提过的问题及回答**：无。
