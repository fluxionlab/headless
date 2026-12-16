```text
status: 已完成
design-round: 0/3
cycle: 5/5
current-milestone: M-03
milestones: 3/3
risks: 4/4
progress: m03_gates_passed(up): 0, 4, 7 || 0, 4, 7 || 0, 4
reentries: 0
next-step: 无（任务已完成）
```

# 设计文档：键控 RxList 批处理作用域对账器与非递归层级树增量拍平投影

## 1. 背景与基线

- **任务来源**：队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md` 之 `Q-02`（优先级 `P0`，slug `headless-keyed-reconcile`），属于 `fluxionlab/headless` 五大跨端同构纯算法子包之 `src/reconcile/`（包名 `fluxionlab/headless/reconcile`）。
- **仓库基线**：
  - Git revision：`5138cd5e0d6f5d15d7e96ff7af51efb8cc19d7f8`（分支 `headless-keyed-reconcile`，隔离 worktree `/Users/draco/Work/fluxionlab/headless/headless-keyed-reconcile`，工作树干净）。
  - 既有包结构：仅含根包 `src/`（`headless.mbt`、`headless_test.mbt`、`moon.pkg`、`pkg.generated.mbti`），`src/reconcile/` 尚未创建。
  - 基线 CI 实测（证据：`docs/headless-keyed-reconcile/evidence/d0/baseline-ci.txt`）：`bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 全绿，1/1 测试通过，总耗时 **1s**，`.deps/delta` 零污染。
  - GitHub CLI 认证状态：`gh auth status` 已登录 `sskyy`（SSH 协议），具备 PR 创建与合入条件。
- **只读上游 `@delta` 基线核验**：
  - `.deps/delta/src/core/scope.mbt:33-52` 与 `.deps/delta/src/core/runtime.mbt:2021-2028`：`Runtime::try_create_child_scope(owner?)` 在父作用域缺失、外源、已销毁或处于 `DISPOSING` 时直接返回 `None` 且零 Arena 槽位分配；`dispose_scope` 在执行任何用户 `on_cleanup` 回调前先预解除整个子树武装。
  - `.deps/delta/src/patch/types.mbt` 与 `.deps/delta/src/patch/channel.mbt:223-254`：`ListPatch[T]` 精确包含 5 种变体（`Splice`、`SetAt`、`ReplaceAll`、`Clear`、`Reorder(ReorderInfo)`）；`RxList::on_change` 在 `rt.batch(...)` 内将同批次全部补丁合并为一个 `Array[ListPatch[T]]` 一次性交付给订阅回调；`SetPatch[T]` 精确包含 3 种变体（`Add`、`Delete`、`Replace`）。

## 2. 目标与完成定义

### 核心目标与编号要求映射

| 编号 | 对应目标 | 确立方式 |
|---|---|---|
| 核心目标 1 | `KeyedReconciler[T, K : Hash + Eq]` 批处理对账、批末延迟销毁、重复 key/`DISPOSING` 拦截与双诊断归零 | A 类契约 `C-01`（三后端全量单测 + 确定性随机参考模型 + `O(\|Δ\|)` 断言 + 双重 `is_clean()`） |
| 核心目标 2 | `TreeProjection[T, K : Hash + Eq]` 显式栈非递归拍平、局部 `Splice` 展开/折叠与零泄漏 | A 类契约 `C-02`（三后端全量单测 + 5,000+ 深链树压测 + `RxList::on_change` 补丁断言 + 双重 `is_clean()`） |
| 核心目标 3 | 强隔离包边界、三后端零警告门禁与 `PR+CI` 合入 `main` | A 类契约 `C-03`（边界 diff 检查 + `bash scripts/ci.sh` + GitHub PR Checks 全绿 + `origin/main` 干净克隆复验） |
| R-01 | `src/reconcile/` 仅依赖 `fluxionlab/delta`，零越界修改 | `src/reconcile/moon.pkg` 核查 + `git diff --name-only origin/main...HEAD` 断言 |
| R-02 | 完整消费 5 类 `ListPatch` 及非法/越界/`ReorderInfo` 校验 | `M-01` 单元测试覆盖 5 类单/多补丁与非法补丁原子拒绝 |
| R-03 | 初始化与运行时强制重复 key 原子拦截 | `M-01` 单测验证初始化/运行期重复 key 返回 `DuplicateKey(k)` 且既有映射与作用域无损 |
| R-04 | 批末延迟销毁（先删后插/先插后删/Clear恢复/`Reorder`/`SetAt` 同 key 保活 `ScopeId`）与 `O(\|Δ\|)` | `M-01` 单测验证 `ScopeId` 不变、零 unmount+remount、批末精确一次 `dispose()` 及 10,000 项局部操作回调计数 |
| R-05 | `try_create_child_scope` 挂靠、`DISPOSING` 晚到拒绝、Perceus 闭包清零与双 `is_clean()` | `M-01` 单测模拟 `DISPOSING` sibling cleanup 触发晚到回调与外部计数闭包环清零 |
| R-06 | `TreeProjection` 显式栈非递归拍平（5,000+ 深链树）、支持树输入/访问器及全树重复 key 拦截 | `M-02` 单测验证 5,000+ 深链树三后端零爆栈、访问器构造与重复 key/缺失节点/越界索引错误 |
| R-07 | 局部 `Splice` 展开/折叠、存活兄弟零 `SetAt`、折叠即释 `node_scope` 与双 `is_clean()` | `M-02` 单测订阅目标 `RxList` 断言仅收单条局部 `Splice`、存活兄弟引用与 `ScopeId` 不变、折叠后活跃 Atom/Scope 归落 |
| R-08 | `RetainedDiagnostics::is_clean()`、`Int32` 索引计数、`///\|` 与 `pkg.generated.mbti` 同步 | `bash scripts/ci.sh` 校验 `.mbti` 零漂移 + 公开 API 审查 |
| R-09 | 三后端全量测试 + 确定性种子随机交错参考模型对照 | `bash scripts/ci.sh` 在 `native`/`js`/`wasm-gc` 100% 通过 |
| R-10 | 合并最新 `origin/main`、`PR+CI` 合入 `main` 与干净克隆复验 | `M-03` PR 检查全绿合并 + 验收者在 `origin/main` 干净克隆上运行 `ensure-deps.sh && ci.sh` |

### 完成定义

全部 3 条核心目标的验收契约（`C-01`、`C-02`、`C-03`）通过，全部 4 条风险（`R-01..R-04`）状态为 `已退休`，全部 3 个里程碑（`M-01..M-03`）状态为 `已完成`。

## 3. 决定登记

### D-01：公开类型签名与 Run-Once 挂载句柄模型
- **结论**：
  - `KeyedReconciler[T, K]` 采用两泛型参数（方法约束 `K : Hash + Eq`，对 `T` 不施加 `Eq` 强制约束，可选 `item_eq? : (T, T) -> Bool`），与 Q-02 正文签名及 L2 接缝契约 3.1 对齐。
  - 每个存活 key 在其独立子 `@delta.OwnerScope`（由 `rt.try_create_child_scope(owner=reconciler_scope)` 创建）中挂载，调用 `mount(ctx : KeyedMountCtx[T, K])`；`KeyedMountCtx[T, K]` 暴露 `key : K`、`scope : @delta.OwnerScope`、`item : @delta.Atom[T]`、`index : @delta.Atom[Int32]`、`runtime : @delta.Runtime`。
  - 同时提供只读句柄快照 `MountedEntry`（`scope_id : @delta.ScopeId`、`index : Int32`、`generation : Int32`、`is_alive : Bool`）及可选生命周期钩子 `on_update? : (K, T, Int32) -> Unit`、`on_move? : (K, Int32, Int32) -> Unit`、`on_unmount? : (K, @delta.ScopeId) -> Unit`、`on_error? : (ReconcileError[K]) -> Unit`。
- **理由**：与下游 `prism` Run-Once 挂载实践同构，无需引入第三个泛型句柄参数即可支持宿主在 `child_scope` 内挂载任意子状态/资源并通过 `scope.on_cleanup` 自动释放，同时对外部查询提供可断言的 `MountedEntry`（含 `ScopeId`）。
- **证据位置**：`/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md` Q-02 正文；`docs/l2-architecture-and-seam-contract.md` §3.1；`/Users/draco/Work/fluxionlab/prism/main/src/virtual/virtual_list.mbt:65-88`。
- **被否替代方案**：`KeyedReconciler[T, K, H]` 三泛型参数设计（违背 Q-02 明确给出的 `KeyedReconciler[T, K : Hash + Eq]` 签名，且迫使不需要外部句柄对象的调用方传递冗余 `Unit`）。
- **返工后果**：若下游签名期望变化需改 `KeyedReconciler` 公开方法与 `pkg.generated.mbti`（仅限 `src/reconcile/` 内部）。

### D-02：`KeyedReconciler` 三阶段增量原子批处理与批末延迟销毁算法
- **结论**：每次消费 `Array[@delta.ListPatch[T]]` 执行严格三阶段：
  1. **Phase 1（零副作用结构演练与原子校验）**：在 `keys : Array[K]` 上依次演练补丁并记录可逆 `undo_ops`（`Splice`/`SetAt`/`Reorder`/`ReplaceAll`/`Clear` 均可逆）以及仅覆盖本批触及键的局部增量映射（`key_delta : Map[K, Int32]`、`latest_val : Map[K, T]`、`touched_keys`）。对 `Splice`/`SetAt` 校验索引范围；对 `Reorder` 调用 `validate_reorder_info(info, cur_len)` 校验双射；全部补丁演练完毕后检查每个被触及 key 的最终净计数（旧存在为 1 否则 0 + `key_delta`）：若任一 key 最终计数 `> 1` 则立即逆序回滚 `undo_ops` 并返回 `Err(DuplicateKey(k))`。
  2. **Phase 2（原子作用域分配）**：先校验 `reconciler_scope` 活性（若已销毁或 `DISPOSING` 立即回滚返回 `Err(ParentScopeDisposed)`）；对最终净计数 `== 1` 且原本不在 `entries` 中的真正新增 key 逐一调用 `rt.try_create_child_scope(owner=reconciler_scope)`，任一返回 `None` 时立刻销毁本阶段刚分配的临时子 scopes、回滚 `undo_ops` 并返回 `Err(ParentScopeDisposed)`。
  3. **Phase 3（批内提交与批末延迟销毁）**：在 `rt.batch(...)` 内：① 挂载新 key（在 `child_scope.with_scope` 创建 `item_atom`/`index_atom` 并调用 `mount`）；② 对原本在 `entries` 且最终净计数仍为 `1` 的 key（涵盖先删后插、先插后删、`Clear`/`ReplaceAll` 恢复、`SetAt` 同 key 更新）100% 保活既有 `OwnerScope`（`ScopeId` 不变），原地更新 `item_atom` 并触发可选 `on_update`；③ 仅对索引实际发生变化的存活 key 更新 `index_atom` 与 `entry.index` 并触发可选 `on_move`；④ **批末延迟销毁**：对原本在 `entries` 且最终净计数 `== 0` 的 key 从 `entries` 移除、触发 `on_unmount` 并精确执行一次 `entry.scope.dispose()`。
  - 同时提供 `resync()` 供调用方在源 `RxList` 经历重复 key 被拒后修正源数据时按 `ReplaceAll` 语义无损重新对齐。
- **理由**：同时满足「全部 5 类补丁任意组合同批保活」「任意重复 key/越界/`DISPOSING` 原子零破坏回滚」「零半分配泄漏」及「键集合校验与挂载/更新/销毁严格 `O(|Δ|)`」。
- **证据位置**：`.deps/delta/src/patch/types.mbt:1-200`；`.deps/delta/src/patch/channel.mbt:223-254`。
- **被否替代方案**：每条 patch 立即 `dispose()` 再重新 `mount()`（破坏同批删插保活要求）；或每批全量拷贝 `keys` 与 `entries`（大列表下退化为 `O(N)`）。
- **返工后果**：若回滚逻辑有缺口需修正 `KeyedReconciler` 内部事务引擎（局限于 `M-01`）。

### D-03：`TreeProjection[T, K]` 显式栈架构、响应式展开状态与可见节点作用域生命周期
- **结论**：
  - 提供两种统一构造入口：
    1. `TreeProjection::try_new(rt, owner~, roots~ : Array[TreeNodeInput[T, K]], expanded_keys? : @delta.RxSet[K], target? : @delta.RxList[FlattenedTreeNode[T, K]], scheduler? : &@delta.Scheduler, on_error? : (ReconcileError[K]) -> Unit)`
    2. `TreeProjection::try_new_with_accessor(rt, owner~, roots~ : Array[T], key_of~ : (T) -> K, children_of~ : (T) -> Array[T], expanded_keys? : @delta.RxSet[K], target? : @delta.RxList[FlattenedTreeNode[T, K]], scheduler? : &@delta.Scheduler, on_error? : (ReconcileError[K]) -> Unit)`
  - 内部维护权威全树表 `nodes : Map[K, TreeNodeRecord[T, K]]`、`root_keys : Array[K]` 与可见投影表 `visible_keys : Array[K]` / `visible_entries : Map[K, VisibleNodeRecord[T, K]]`。全树范围（含折叠子树）强制拦截重复 key。
  - 所有树解析、可见后代收集、子树移除、节点深度更新均采用**显式栈（`Array`）迭代实现，严禁任何递归函数调用**。
  - 每个当前可见节点持有由 `rt.try_create_child_scope(owner=projection_scope)` 创建的独立 `node_scope`，其 `FlattenedTreeNode[T, K]` 中的 `data : @delta.Atom[T]`、`expanded : @delta.Atom[Bool]`、`has_children : @delta.Atom[Bool]` 均创建在 `node_scope.with_scope` 内；同时 `VisibleNodeRecord` 记录 `rendered_expanded : Bool`。
  - **局部 `Splice` 展开/折叠**：
    - 展开可见节点 `k`（`rendered_expanded: false -> true`）：更新 `expanded.set(true)`，显式栈收集 `k` 当前应可见的全部后代并为每个后代分配 `node_scope`，向目标 `RxList` 发出**单条** `target.splice(pos + 1, 0, inserted=new_nodes)`。
    - 折叠可见节点 `k`（`rendered_expanded: true -> false`）：更新 `expanded.set(false)`，从 `pos + 1` 起扫描连续满足 `depth > node.depth` 的可见切片长度 `desc_count`（严格 `O(|Δ_visible|)`），逐一释放这 `desc_count` 个后代的 `node_scope`（连同其所有 `Atom` 和订阅），向目标 `RxList` 发出**单条** `target.splice(pos + 1, desc_count, inserted=[])`。
    - 响应式 `expanded_keys : @delta.RxSet[K]` 变更（`SetPatch::Add`/`Delete`/`Replace`）先更新节点权威 `expanded` 态，再借助 `rendered_expanded` 按可见态幂等差量同步，确保多键乱序 `Replace`/`Clear` 不重复插入或误删。
  - 若 `target` 由内部创建，挂载在 `projection_scope` 下随销毁一并释放；若 `target` 由外部传入，销毁 `TreeProjection` 时清空 `target` 并释放所有 `node_scope`，不销毁外部 `target` 本身。
- **理由**：彻底杜绝深树爆栈、杜绝折叠后订阅/Atom 泄漏、杜绝兄弟节点 `SetAt` 重建，同时完美兼容静态 `TreeNodeInput`、领域对象访问器与响应式 `@delta.RxSet[K]`。
- **证据位置**：`/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md` Q-02 正文；`docs/l2-architecture-and-seam-contract.md` §3.1 & §3.5；`/Users/draco/Work/fluxionlab/prism/main/src/virtual/virtual_tree.mbt:229-286`。
- **被否替代方案**：将所有可见节点 `Atom` 挂在共享 `projection_scope` 上（折叠后隐藏节点的 `Atom` 无法及时释放，违反折叠即释零泄漏要求）；或仅支持纯命令式展开而不接 `@delta.RxSet[K]`（弱化响应式展开键状态要求）。
- **返工后果**：若 `FlattenedTreeNode` 字段调整需同步更新 `TreeProjection` 内部及测试（局限于 `M-02`）。

### D-04：Perceus RC 无环所有权与统一 `RetainedDiagnostics`
- **结论**：
  - 包内定义统一的 `#derive(Eq, Debug) pub(all) struct RetainedDiagnostics`（含 `active_scopes : Int32`、`active_entries : Int32`、`active_subscriptions : Int32`、`retained_closures : Int32` 及 `pub fn RetainedDiagnostics::is_clean(Self) -> Bool` — 四项全为 `0` 时返回 `true`）。
  - `KeyedReconciler` 与 `TreeProjection` 均将内部可变状态封装在可清零字段中，并在 `reconciler_scope.on_cleanup(...)` / `projection_scope.on_cleanup(...)` 中把所有用户闭包槽位（`key_of`、`item_eq`、`mount`、`on_update`、`on_move`、`on_unmount`、`on_error`）、`entries`/`visible_entries`/`nodes` 容器以及订阅句柄全部显式置 `None`/清空，同时通过局部 `Ref[Bool]` 状态守卫避免 `on_change` 回调在释放期间重入。
  - 公开错误类型统一为 `#derive(Eq, Debug) pub(all) enum ReconcileError[K]`：`ParentScopeDisposed`、`DuplicateKey(K)`、`InvalidPatch(String)`、`NodeNotFound(K)`、`InvalidIndex(Int32)`。
- **理由**：符合 L2 接缝契约 3.5 与项目画像 3.1，消除 Perceus RC 闭包引用环，且使单测与下游 Q-05 能用同一 `RetainedDiagnostics::is_clean()` 断言双层归零。
- **证据位置**：`docs/agent-project-profile.md` §3.1；`docs/l2-architecture-and-seam-contract.md` §3.5。
- **被否替代方案**：让订阅闭包直接持有包含闭包引用的外层 struct 且不置空字段（在 Perceus RC 下导致闭包与外层对象形成强引用环而内存滞留）。
- **返工后果**：若泄漏检测失败需重构内部状态持有关系（`M-01` 早期验证即可发现）。

### D-05：包边界与 `ReorderInfo` 校验自包含
- **结论**：`src/reconcile/` 严格仅导入 `fluxionlab/delta`（及测试所需的 `moonbitlang/core/debug` 等标准库），**不依赖** `src/fenwick/` 或其它 L2 子包；`KeyedReconciler` 所需的 `ReorderInfo` 合法性校验作为包内自包含函数实现（校验全部 4 类 `ReorderKind`、越界下标、源/目标重复与双射性）。
- **理由**：遵守队列「强隔离单向包边界」与项目画像「各领域子包彼此独立，仅依赖 `fluxionlab/delta`」，确保与并行执行的 Q-01 (`src/fenwick/`) 零耦合、零合并冲突。
- **证据位置**：`docs/agent-project-profile.md` §4；`/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md` 「各项共同约定」。
- **被否替代方案**：跨包引用 `src/fenwick/validate_reorder_info`（违反子包独立原则且制造对 Q-01 的编译依赖）。
- **返工后果**：无（自包含零外部风险）。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| R-01 | `@delta` 父作用域处于 `DISPOSING` 期间 `rt.try_create_child_scope(owner=...)` 是否 100% 拒绝且零 Arena 分配 | D-02, D-04 | 立项期已核查 `.deps/delta/src/core/scope.mbt:33-52`、`runtime.mbt:2021-2028` 与 `core_wbtest.mbt:2350-2371`，确认 `dispose_scope` 预解除整个子树武装且 `try_create_child_scope` 对 `DISPOSING` 返回 `None` 且零分配。 | 已退休 |
| R-02 | 多条 `ListPatch` 同批次任意交错（先删后插、先插后删、`Clear` 后恢复、含重复 key 原子回滚）时，三阶段增量回滚算法是否 100% 与朴素参考模型一致且不破坏既有 `OwnerScope` | D-02 | 安排在 `M-01`：已在 `M-01.2` 通过 `M-01.2 [G6 / R-02]`（确定性种子 `20261216U`、550 复合批次含 5 类 `ListPatch`、4 类 `ReorderKind`、全部 `UndoOp` 回滚与 `resync()` 恢复）与独立朴素参考模型逐批 100% 一致，并在圈 2 干净克隆三后端全绿复验（`evidence/cycle-2/acceptance-clean-ci.txt`）。 | 已退休 |
| R-03 | Perceus RC 下 `RxList::on_change` / `RxSet::on_change` 订阅与用户回调闭包在显式 `dispose()` 与父作用域级联销毁两条路径下是否零闭包滞留 | D-04 | 已全部完成验证：`KeyedReconciler` 侧已在圈 2 通过 `M-01.2 [G7 / R-03]` 全部 7 闭包直接 RC 环与 200 轮压测双 `is_clean()` 复验（`evidence/cycle-2/acceptance-clean-ci.txt`）；`TreeProjection` 侧已在圈 4 通过 `M-02.2 [G7c / R-03]`（`data_eq` 与 `on_error` 直接 RC 环在显式 `dispose()` 与父作用域级联销毁双路径下 `retained_closures == 0` 及 200 轮创建/操作/销毁压测三后端双 `is_clean()`，证据：`evidence/cycle-4/acceptance-clean-ci.txt`）。 | 已退休 |
| R-04 | `5,000+` 深度链树在 `native`/`js`/`wasm-gc` 三后端下显式栈拍平、局部展开/折叠与 `RxSet::replace` 多键乱序同步是否零爆栈、零 `SetAt` 退化且折叠即释 `node_scope` | D-03 | 已在圈 4 干净克隆三后端全绿复验通过 `M-02.2 [G2 / R-04]`（`5,005` 深度单链树双入口与 `5,050` 节点宽树零爆栈，单次展开/折叠仅发 1 条精确局部 `Splice`、存活兄弟零重建、折叠后 `active_scopes` 与 `active_atoms` 精确回落）与 `M-02.2 [G4]`（多键乱序 `RxSet::replace`/`clear`、隐藏节点展开态与 `apply_expanded_patches` 局部失败回滚一致性，证据：`evidence/cycle-4/acceptance-clean-ci.txt`）。 | 已退休 |

## 5. 验收契约

本任务准入分类为 **A 类**，残余容忍为 **0**，抽样策略为 **三后端 100% 全量执行 + 固定确定性种子随机交错回放**，付费上限 **0 美元**。

### 契约 C-01（对应核心目标 1：`KeyedReconciler`）
- **适用条件与结束依据**：针对 `src/reconcile/` 下 `KeyedReconciler` 及相关类型；当全部承重要求 R-01..R-05、R-08、R-09 的单测与对照测试在三后端 100% 通过且无未决阻塞缺陷时结束。
- **人口的权威来源**：`src/reconcile/` 包内全部公开 API、5 种 `@delta.ListPatch` 变体、4 种 `@delta.ReorderKind` 变体、以及由 `bash scripts/ci.sh` 自动发现并执行的全部黑盒/白盒测试集。
- **信任基**：MoonBit 1.0 编译器与三后端运行时（`native`、`js`、`wasm-gc`）、仓库门禁 `bash scripts/ci.sh`、只读上游 `@delta.Runtime::diagnostics()`。
- **未知即失败**：任何测试失败、编译警告（`--deny-warn`）、`.mbti` 漂移、非零诊断计数或未识别补丁变体均判失败。
- **残余容忍**：`0`（重复 key 漏拦、同批删插误杀存活 `OwnerScope`、Perceus 闭包滞留、退化全量重建或编译警告容忍度均为 `0`）。
- **资格化方式**：`bash scripts/ci.sh` 退出 0，且测试覆盖：① 5 类 `ListPatch` 单条与同批组合；② 先删后插/先插后删/`Clear`后恢复/`ReplaceAll`/`Reorder`/`SetAt`同key 100% 保活 `ScopeId` 且批末精确一次 `dispose()`；③ 初始化与运行期重复 key、越界补丁、非法 `ReorderInfo` 原子拒绝不破坏既有映射；④ 父作用域已销毁与 `DISPOSING` sibling cleanup 期间晚到回调拒绝分配零泄漏；⑤ 10,000 项列表局部插入/重排/更新回调计数 `O(|Δ|)`；⑥ 确定性种子随机交错序列与朴素参考模型 100% 一致；⑦ 显式与级联销毁后 `reconciler.diagnostics().is_clean() && rt.diagnostics().is_clean()`。
- **立项真实切片运行**：`docs/headless-keyed-reconcile/evidence/d0/baseline-ci.txt` — 当前基线 1 项通过、0 项失败、0 项未知；单位成本：单次全量 `bash scripts/ci.sh` 实测 `1s`（基线 1 个测试；扩展后估算 `3–10s`/次）。

### 契约 C-02（对应核心目标 2：`TreeProjection`）
- **适用条件与结束依据**：针对 `src/reconcile/` 下 `TreeProjection`、`FlattenedTreeNode` 及相关类型；当承重要求 R-01、R-06..R-09 的三后端测试 100% 通过且无未决阻塞缺陷时结束。
- **人口的权威来源**：`src/reconcile/` 中 `TreeProjection` 全部公开构造与操作、3 种 `@delta.SetPatch` 变体，及 `bash scripts/ci.sh` 执行的全部三后端测试集。
- **信任基**：同 C-01。
- **未知即失败**：同 C-01（栈溢出、发出非局部 `Splice` 如 `SetAt`/`ReplaceAll`、折叠后作用域/Atom 残留均判失败）。
- **残余容忍**：`0`。
- **资格化方式**：`bash scripts/ci.sh` 退出 0，且测试覆盖：① `TreeNodeInput` 与 `try_new_with_accessor` 双构造入口；② `5,000` 节点深层链树与宽树非递归拍平零爆栈；③ 单个父节点展开/折叠仅向目标 `RxList` 发出 1 条精确局部 `Splice`（`O(|Δ_visible|)`），存活兄弟零 `SetAt` 重建、零 `ReplaceAll`；④ 响应式 `RxSet`（`Add`/`Delete`/`Replace`/`Clear` 含多键乱序与隐藏节点展开标记）同步正确；⑤ 全树重复 key（含折叠子树）、缺失节点、越界索引与 `DISPOSING` 父作用域拒绝；⑥ 折叠子树即时释放被隐藏后代 `node_scope` 与 `Atom`，销毁后 `projection.diagnostics().is_clean() && rt.diagnostics().is_clean()`；⑦ `TreeProjection -> KeyedReconciler` 组合管线端到端验证与确定性种子随机树操作对照测试。
- **立项真实切片运行**：同 `docs/headless-keyed-reconcile/evidence/d0/baseline-ci.txt`（基线门禁管道已验证通过，`1s`/次）。

### 契约 C-03（对应核心目标 3：强隔离边界与 `PR+CI` 合入 `main`）
- **适用条件与结束依据**：当本分支合并最新 `origin/main` 后边界检查通过、本地 `bash scripts/ci.sh` 全绿、GitHub PR Checks 全绿合入 `main`，且验收者在 `origin/main` 干净克隆上复验全绿时结束。
- **人口的权威来源**：`git diff --name-only origin/main...HEAD` 全部变更路径、仓库 `bash scripts/ci.sh`、GitHub Actions PR Checks、`origin/main` 干净克隆检出。
- **信任基**：Git、`gh` CLI、GitHub Actions CI、`scripts/ensure-deps.sh` 与 `scripts/ci.sh`。
- **未知即失败**：任何越界文件改动（改动 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包或 `.deps/delta`）、任一 PR Check 未通过或干净克隆失败均判失败。
- **残余容忍**：`0`。
- **资格化方式**：
  1. `git diff --name-only origin/main...HEAD` 仅包含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`；
  2. 合并最新 `origin/main` 后 `bash scripts/ci.sh` 退出 0；
  3. `gh pr checks headless-keyed-reconcile --watch` 全绿并 `gh pr merge headless-keyed-reconcile --merge` 成功；
  4. 验收者在 `origin/main` 干净克隆上执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 退出 0。
- **立项真实切片运行**：基线 `git status --porcelain` 为空，`gh auth status` 已认证，`bash scripts/ci.sh` 退出 0（`1s`）。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|
| M-01 | 已完成 | 无 | R-01, R-02, R-03, R-04, R-05, R-08, R-09 | R-02, R-03(KeyedReconciler) | `m01_checks_passed(up)`（目标 `7` 项契约检查组全绿） | 2 |
| M-02 | 已完成 | M-01 | R-01, R-06, R-07, R-08, R-09 | R-03(TreeProjection), R-04 | `m02_checks_passed(up)`（目标 `7` 项契约检查组全绿） | 2 |
| M-03 | 已完成 | M-02 | R-01, R-10 | 无（终态合入收口） | `m03_gates_passed(up)`（目标 `4` 项合入与干净克隆门禁全绿） | 1 |

### M-01：`KeyedReconciler[T, K]` 竖切、批末延迟销毁与全量对账验证
- **可观察结果**：`src/reconcile/` 包建成并可三后端编译测试；`KeyedReconciler[T, K]` 完整支持 5 类 `ListPatch`、同批删插/重排/更新 100% 保活 `ScopeId`、批末精确一次 `dispose()`、重复 key 与 `DISPOSING` 原子拒绝、Perceus 闭包清零与双 `is_clean()`，`pkg.generated.mbti` 同步无漂移，`bash scripts/ci.sh` 全绿。
- **验收命令**：`bash scripts/ci.sh` 及 `git diff --name-only origin/main...HEAD` 边界检查。
- **量反映不了的完成条件**：代码无越界修改、公开 API 符合 D-01/D-04 且带 `///|` 分隔、无任何编译器警告或 `.deps/delta` 污染、随机参考模型测试种子固定可复现。
- **初始步划分**：
  - `M-01.1`：建立 `src/reconcile/moon.pkg` 与核心类型（`ReconcileError`、`RetainedDiagnostics`、`ReconcilerStats`、`MountedEntry`、`KeyedMountCtx`、`validate_reorder_info`、`KeyedReconciler` 完整三阶段批处理实现），编写覆盖 5 类 `ListPatch`、同批删插保活、重复 key 拦截、父作用域销毁/`DISPOSING` 拒绝与基础 `is_clean()` 的单测，运行 `bash scripts/update-mbti.sh` 与 `bash scripts/ci.sh` 全绿并提交检查点。
  - `M-01.2`：补全 `KeyedReconciler` 高阶对抗测试（`DISPOSING` sibling cleanup 晚到回调拒绝、`Clear`/`ReplaceAll` 同批复活、先插后删保活、`QueueScheduler` 批处理、10,000 项局部 `O(|Δ|)` 回调计数、500+ 批确定性随机交错与朴素参考模型 100% 一致、Perceus 闭包捕获计数环清零、200 轮挂载销毁归零），运行 `bash scripts/ci.sh` 全绿、自查无缺陷后提交检查点并标 `待审`。

### M-02：`TreeProjection[T, K]` 显式栈非递归拍平投影与全量验证
- **可观察结果**：`TreeProjection[T, K]` 与 `FlattenedTreeNode[T, K]` 在 `src/reconcile/` 建成，支持 `TreeNodeInput` 与 `try_new_with_accessor` 双构造、响应式 `@delta.RxSet[K]` 同步与显式展开/折叠/增删改 API；`5,000+` 深链树三后端零爆栈；单节点展开/折叠仅发出 1 条局部 `Splice` 且存活兄弟零 `SetAt` 重建；折叠与销毁后 `projection.diagnostics().is_clean() && rt.diagnostics().is_clean()`；`pkg.generated.mbti` 同步且 `bash scripts/ci.sh` 全绿。
- **验收命令**：`bash scripts/ci.sh` 及 `git diff --name-only origin/main...HEAD` 边界检查。
- **量反映不了的完成条件**：全文件零递归遍历函数（显式栈）、折叠即时释放隐藏后代 `node_scope`、`TreeProjection -> KeyedReconciler` 组合零泄漏且无越界文件改动。
- **初始步划分**：
  - `M-02.1`：实现 `TreeNodeInput`、`FlattenedTreeNode`、`TreeProjectionStats`、`TreeProjection`（全显式栈解析/展开/折叠/子树增删、`rendered_expanded` 差量同步、外部/内部 `RxSet` 与 `target` `RxList`、全树重复 key 拦截、可见节点独立 `node_scope` 折叠即释与 Perceus 闭包清零），编写核心功能单测，运行 `bash scripts/update-mbti.sh` 与 `bash scripts/ci.sh` 全绿并提交检查点。
  - `M-02.2`：补全 `5,000` 深度链树与宽树三后端零爆栈压测、目标 `RxList::on_change` 严格单条局部 `Splice` 与存活兄弟零重建断言、`RxSet::replace`/`clear` 多键乱序同步、隐藏节点展开态记忆、缺失节点/越界索引/`DISPOSING` 拒绝、`TreeProjection -> KeyedReconciler` 联合管线与确定性种子随机树操作参考模型对照，运行 `bash scripts/ci.sh` 全绿、自查无缺陷后提交检查点并标 `待审`。

### M-03：强隔离边界复核与 `PR+CI` 合入 `main`
- **可观察结果**：分支合并最新 `origin/main` 无冲突、强隔离边界 100% 干净、`bash scripts/ci.sh` 全绿、PR 创建且 GitHub Actions Checks 全绿并 `--merge` 合入 `main`、验收者在 `origin/main` 干净克隆上运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿。
- **验收命令**：
  - 工作者：`git fetch origin && git merge --no-edit origin/main && bash scripts/ci.sh && git push -u origin headless-keyed-reconcile && gh pr create --base main --head headless-keyed-reconcile --fill && until gh pr checks headless-keyed-reconcile >/dev/null 2>&1; do sleep 3; done && gh pr checks headless-keyed-reconcile --watch && gh pr merge headless-keyed-reconcile --merge`
  - 验收者：在 `origin/main` 干净克隆目录运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 及 `git log -1 --stat` 边界核验。
- **量反映不了的完成条件**：不使用 `--delete-branch`、不直接推送未验收代码至 `main`、不修改主仓库队列文档。
- **初始步划分**：
  - `M-03.1`：完成 `origin/main` 合并、边界检查、`bash scripts/ci.sh`、推送、PR 创建、CI 等待全绿与 `--merge` 合入 `main`，标 `待审`。

## 7. 估算与硬预算

- **预计总圈数 `C = 5`**（M-01 2 圈 + M-02 2 圈 + M-03 1 圈）。
- **估算依据与假设**：
  - 本仓库尚无历史任务终止总结的实测单位成本，因此以下为立项假设并附基线测量：
    - 实测基线门禁耗时：`bash scripts/ci.sh`（1 个测试）= `1s`（证据：`evidence/d0/baseline-ci.txt`）。预计完整测试集下每圈 `bash scripts/ci.sh` 耗时 `5–15s`。
    - 假设单步工作者墙钟 `3–8 分钟`，单圈验收者（含干净克隆与三后端门禁）墙钟 `2–4 分钟`，每里程碑一次收口验收、零退回。
  - **下一次核对点**：`M-01.1` 验收结束时，对照实测墙钟与缺陷数校验 `C = 5` 是否合理。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task「价值判断」；当前已用量：`0 美元`）。
  - 无额外时间或圈数硬限额（超过 `C` 不自动触发停止）。
