```text
status: 已完成
design-round: 1/3
cycle: 4/4
current-milestone: M-04
milestones: 4/4
risks: 4/4
progress: open-milestones(down): 4, 3, 2, 1, 0
reentries: 0
next-step: 无（全部里程碑已完成、全部风险已退休，移交主 agent 写入终态总结、提交并合入推送终态记录至 main 后启动队列接力）
```

# 设计文档：reconcile-cursor-and-tree-keys

## 1. 背景与基线

- **基线 Git Revision**：`7564b4cfe508df79eb37d23261ebf5d119c7f458`（分支 `reconcile-cursor-and-tree-keys`，独立 worktree `/Users/draco/Work/fluxionlab/headless/reconcile-cursor-and-tree-keys`）。
- **基线门禁实测**（证据：`docs/reconcile-cursor-and-tree-keys/evidence/d0/baseline-ci.txt`）：
  - `moon test --target native ./src/reconcile`：27/27 通过，0.11s。
  - `moon test --target js ./src/reconcile`：27/27 通过，0.30s。
  - `moon test --target wasm-gc ./src/reconcile`：27/27 通过，0.14s。
  - `bash scripts/ci.sh`：全仓 95/95 通过（`native`/`js`/`wasm-gc` `--deny-warn` 零警告、`.mbti` 零漂移、`.deps/delta` 零污染），0.60s。
- **三个缺陷与缺口的源码定位**（证据：`docs/reconcile-cursor-and-tree-keys/evidence/d0/static-audit.txt`）：
  1. **`[Headless-P0-1]`**：`src/reconcile/keyed_reconciler.mbt` L48-51、L679-705 在 `DuplicateKey` 拒批时回滚 `self.keys`/`self.items`，没有独立 `cursor` 镜像跟踪上游 `source` 真实下标布局；`src/reconcile/keyed_reconciler_adversarial_test.mbt` L821-827 已显式记录“修复补丁被拒为 `InvalidPatch`、必须手工 `resync()`”的失步缺陷。
  2. **`[Headless-P1-7]`**：`src/reconcile/tree_projection.mbt` L1136-1142、L1176-1182、L1644-1648、L1862-1870 在 `self.rt.batch(...)` 内部将 `self.syncing_expanded_set` 置 `true` 后立即复位 `false`，而 `.deps/delta/src/patch/channel.mbt` L233-251 在 `exit_batch` 或 `QueueScheduler::flush` 才触发 `on_change`，导致自产 `SetPatch` 从未被过滤。
  3. **`[Seam-P1-2d]`**：`src/reconcile/tree_projection.mbt` 为每个可见节点创建 1 个 `OwnerScope` + 3 个 `Atom`，缺少只输出 `RxList[K]` 键序列且零逐行作用域开销的 `TreeKeyProjection[T, K]`。

## 2. 目标与完成定义

| Task 条目 | 确立方式 | 覆盖里程碑 |
|---|---|---|
| 核心目标 1 / REQ-01（`KeyedReconciler` 游标镜像与拒批自愈） | 契约 `C-01`（三后端确定性单测 + 多批非法→修复对抗测试 + `OwnerScope` 零误杀与双重 `RetainedDiagnostics::is_clean()`） | `M-01` |
| 核心目标 2 / REQ-02（`TreeProjection` 自发补丁精确过滤） | 契约 `C-02`（三后端白盒冗余重跑计数 `== 0` 断言 + `rt.batch`/`QueueScheduler` 混合交错与 DFS 对照） | `M-02` |
| 核心目标 3 / REQ-03（轻量 `TreeKeyProjection[T, K]`） | 契约 `C-03`（100,000 节点 `expand_all()` 子 `OwnerScope` 增量 `== 0`、全部 `O(1)` 查询与增删展折 DFS 对账、既有 `TreeProjection` 零回归） | `M-03` |
| REQ-04（并行零冲突文件边界） | `git diff --name-only origin/main...HEAD` 仅含 `src/reconcile/` 与 `docs/reconcile-cursor-and-tree-keys/`；`git diff -- src/pkg.generated.mbti` 严格为空 | `M-01..M-04` |
| REQ-05（三后端门禁、零泄漏与 PR 合入） | `bash scripts/ci.sh` 全绿 + GitHub PR 双平台 CI 全绿 + `gh pr merge --merge` + `origin/main` 干净克隆验收通过 | `M-04` |

**完成定义**：契约 `C-01`、`C-02`、`C-03` 全部通过；风险 `R-01..R-04` 全部退休；里程碑 `M-01..M-04` 全部 `已完成`；`origin/main` 干净克隆上 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿且双重诊断干净。

## 3. 决定登记

- **D-01：`KeyedReconciler` 采用「惰性分叉双序列（Lazy Copy-on-Diverge Cursor）」与 `diverge_base_epoch` 更新判定**
  - 结论：在 `KeyedReconciler[T, K]` 内新增 `cursor_in_sync : Bool`（初值 `true`）、`cursor_keys : Array[K]`、`cursor_items : Array[T]`、`cursor_epochs : Array[Int32]` 与 `diverge_base_epoch : Int32`（`0`）。
    - **同轨快路径（`cursor_in_sync == true`）**：`cursor` 与 `accepted`（`keys`/`items`/`slot_epoch`）合一，保持既有 `O(|Δ|)` 零额外复制干跑与提交。遇到 `InvalidPatch` 或 Phase 2 `ParentScopeDisposed` 时完整 `rollback(undo_ops)` 且保持 `cursor_in_sync = true`。遇到 `DuplicateKey(k)` 时，在 `rollback(undo_ops)` 之前将批末合法变换后的 `(self.keys, self.items, self.slot_epoch)` 复制进 `(cursor_keys, cursor_items, cursor_epochs)`，记录 `diverge_base_epoch = epoch - 1` 并设 `cursor_in_sync = false`，随后 `rollback(undo_ops)` 恢复 `accepted`，保持全部存活 `OwnerScope` 零误杀，返回 `Err(DuplicateKey(k))`。
    - **分叉态路径（`cursor_in_sync == false`）**：`apply_patches` 将新批次可逆地施加在 `(cursor_keys, cursor_items, cursor_epochs)` 上（与同轨共用 `UndoOp` 逻辑）：若结构非法（`InvalidPatch`）则回滚 `cursor` 并返回 `Err(InvalidPatch)`；若结构合法但 `cursor_keys` 仍含重复键则保留 `cursor` 更新并返回 `Err(DuplicateKey(k))`；若 `cursor_keys` 全部唯一，则进入 Phase 2 原子分配新增键子作用域（失败则回滚 `cursor` 返回 `Err(ParentScopeDisposed)`），随后将 `cursor` 切换为新 `accepted`、清空 `cursor_*`、设 `cursor_in_sync = true`，按 `slot_epoch[idx] > diverge_base_epoch` 精确触发存活键 `on_update`（避免未改动存活键在 `item_eq == None` 时产生伪 `on_update`）、按 `rec.index != idx` 触发 `on_move`、批末延迟销毁 `removed_keys`。
    - `batch_seq` 溢出归零时同步归一化 `cursor_epochs` 与 `diverge_base_epoch`；`resync()` 走 `ReplaceAll` 自动覆盖 `cursor` 并尝试自愈；`cleanup_resources()` 清空 `cursor_keys`/`cursor_items`/`cursor_epochs` 防止 Perceus RC 残留。另暴露只读查询 `KeyedReconciler::is_cursor_in_sync(self) -> Bool` 供测试与诊断观测。
  - 理由：兼顾正常唯一键路径零开销 `O(|Δ|)` 与拒批分叉后的精确位置跟踪及零伪更新自愈。
  - 证据位置：`src/reconcile/keyed_reconciler.mbt` L48-920；只读参考 `/Users/draco/Work/fluxionlab/basis/main/src/ui/virtual_list.mbt` L285-683。
  - 被否替代方案：每批双写 `cursor` 与 `accepted`（增加正常 100k 行批次的 `O(|Δ|)` 常数与内存双倍开销）；或在愈合时对全部存活键无条件 `on_update`（`item_eq == None` 时对未改动行产生伪更新）。
  - 错的返工后果：需重做 `M-01` 内 `KeyedReconciler` 补丁状态机与测试，不影响 `M-02`/`M-03`。

- **D-02：对齐既有对抗测试 `keyed_reconciler_adversarial_test.mbt` 至游标自愈契约**
  - 结论：更新 `src/reconcile/keyed_reconciler_adversarial_test.mbt` L821-827（`mode == 10`）从断言旧失步 `InvalidPatch` 改为断言尾项修复自动平滑自愈（0 错误、`OwnerScope` 保活、`resync()` 仍幂等 `Ok(())`）；在 `mode == 8 || mode == 9` 中将 `inv_kind == 0` 合成重复键测试改为在独立测试或经 `resync()` 对齐后执行，避免无 `source` 变动的合成 `DuplicateKey` 人为偏离 `source` 流。`src/headless_test.mbt` 与 `src/reconcile/keyed_reconciler_test.mbt` 保持原语义 100% 通过。
  - 理由：L821-827 明确注释并锁定了旧缺陷行为（`SetAt at old_len is rejected as InvalidPatch because rec did not grow`），而 `src/headless_test.mbt` L478-495 无需改动即可直接通过。
  - 证据位置：`src/reconcile/keyed_reconciler_adversarial_test.mbt` L808-954、`src/headless_test.mbt` L478-495。
  - 被否替代方案：区分 `source` 订阅回调与公开 `apply_patches` 的不同游标语义（违反 Q-01 原文「以及手动传入补丁流」要求且引入双套状态机）。
  - 错的返工后果：仅限 `M-01` 测试调整。

- **D-03：`TreeProjection` 与 `TreeKeyProjection` 共用「自发 `SetPatch` 精确计数快路径 + 混合批时序净差过滤」机制**
  - 结论：移除 `TreeProjection` 的 `syncing_expanded_set : Bool`；新增包内共享结构 `SelfExpandedPatch[K]`（`SelfAdd(K) | SelfDelete(K) | SelfReplace(added~ : Array[K], deleted~ : Array[K])`）及共享过滤逻辑。
    - 所有自发写 `expanded_set` 均经单一权威入口：写入前先检查 `expanded_set` 存活/可写性及有效 diff（`!peek_has(k)` 才 `add`、`peek_has(k)` 才 `delete`、非空 `added`/`deleted` 才 `replace`），仅当 `RxSet` 确定会发射 1 条 `SetPatch` 时先将对应 `SelfExpandedPatch` 压入 `self.self_emitted` 再执行写操作。
    - `expanded_set.on_change` 回调开头取出 `expected = self.self_emitted; self.self_emitted = []`（天然支持重入安全），按以下三分支处理交付批次 `patches`：
      1. **纯外部路径（`expected.is_empty()`）**：零额外开销直传 `apply_expanded_patches(patches)`；
      2. **纯自发精确快路径（`patches.length() == expected.length()` 且逐项匹配，`SelfReplace` 按无序集合相等比对 `added`/`deleted`）**：因 `PatchChannel.pending` 为严格追加队列且每次有效自发写恰好发射 1 条 `SetPatch`、每次有效外部写至少发射 1 条 `SetPatch`，长度相等且逐项匹配充要保证本波次 0 条外部补丁；直接返回，**0 次**进入 `apply_expanded_patches`（覆盖同步 `rt.batch` 与 `QueueScheduler` 全部纯程序化路径）；
      3. **混合批时序净差路径（其它情况，即含至少 1 条外部补丁或 `queue.clear()` 等长度不一致情形）**：不再做带歧义的贪心子序列匹配，而是按 `patches` 的严格发射时序（`0 .. patches.length() - 1`）将所有 `Add`/`Delete`/`Replace` 折叠为每个触及键的最终净目标态 `net_desired[k]`，仅保留 `self.nodes.get(k)` 存在且 `rec.expanded != net_desired[k]` 的键生成最小有效补丁序列（`Add(k)`/`Delete(k)`）；若有效补丁为空则直接返回（0 次进入 `apply_expanded_patches`），否则仅将有效补丁交给 `apply_expanded_patches`。
    - 公开方法 `apply_expanded_patches(patches)` 不触碰 `self_emitted`，手动传入补丁永不被误滤；`cleanup_resources()` 清空 `self_emitted`；在 `TreeProjection` 保留包内白盒计数 `expanded_patch_apply_runs : Int32`（用于白盒测试客观断言冗余重跑计数严格为 `0`）。
  - 理由：彻底消除 `rt.batch` 提前复位与 `QueueScheduler` 延迟刷新下的自产补丁重入；且通过“精确计数快路径 + 混合批时序净差折叠”消除逆序贪心匹配在 `proj.expand(a) -> ext.delete(a) -> proj.collapse(a) -> ext.add(a) -> flush`（`B-01` 反例）中误配末尾外部补丁导致永久失步的漏洞，同时正确收敛 `tree_projection_test.mbt` L447（外部先删后程序化展开）与 `Replace` 混合批。
  - 证据位置：`.deps/delta/src/patch/channel.mbt` L233-251、`.deps/delta/src/set/set.mbt` L467-634、`src/reconcile/tree_projection_test.mbt` L420-453、`reconcile-cursor-and-tree-keys-review.md` `B-01`。
  - 被否替代方案：简单计数器 `ignore_count`（混合批无法区分外部与自发）；逆序贪心子序列匹配（已被 `B-01` 反例证伪）。
  - 错的返工后果：仅限 `M-02`（及 `M-03` 复用入口），范围可控。

- **D-04：在 `src/reconcile/tree_key_projection.mbt` 新增零逐行作用域轻量投影器 `TreeKeyProjection[T, K]`**
  - 结论：复用 `src/reconcile/tree_projection.mbt` 内已验证的非递归 `TreeNodeRecord[T, K]`、`parse_tree_inputs`、`parse_tree_with_accessor`、`tree_array_insert_at`、`tree_array_remove_first` 及 `D-03` 的自发补丁过滤器，新增 `pub struct TreeKeyProjection[T, K]`：
    - 生命周期：自身仅创建 1 个 `OwnerScope`（`rt.try_create_child_scope(owner~)`）+ 1 个 `ScopedAction` 哨兵；输出目标为 `target : @delta.RxList[K]`（可选外部传入或内部在 `projection_scope` 内创建 1 个）；可选绑定外部 `expanded_keys? : @delta.RxSet[K]`（不传时零 `RxSet` 分配与零额外订阅开销）；严禁为任何树节点创建子 `OwnerScope` 或逐行 `Atom`。
    - `O(1)` 查询接口：`depth(k) -> Int32?`、`has_children(k) -> Bool`、`is_expanded(k) -> Bool`、`parent_key(k) -> K?`、`data(k) -> T?`、`visible_index_of(k) -> Int32?`（基于 `visible_indices : Map[K, Int32]` + 惰性后缀同步 `dirty_index_from`，并在 `expand_all`/`collapse_all`/`replace_roots` 中单趟同步填充做到立即 `O(1)` 0 重标）、`contains_key`、`is_visible`、`node_count`、`visible_count`、`visible_keys`、`visible_key_at`、`child_count`、`children_of`、`node_snapshot`（`scope_id: None`）。
    - 变更接口（全部显式栈无递归）：`try_new`、`try_new_with_accessor`、`set_expanded`、`expand`、`collapse`、`toggle`、`expand_all`、`collapse_all`、`apply_expanded_patches`、`insert_subtree`、`insert_subtree_with_accessor`、`remove_subtree`、`update_data`、`replace_roots`、`dispose`、`is_alive`、`scope`、`target`、`expanded_keys`、`last_error`、`clear_error`、`stats`、`diagnostics`。
    - 诊断语义：`diagnostics().active_scopes` 存活时恒为 `1`（仅自身归属作用域，零逐行子作用域）、销毁后恒为 `0`；`active_entries` 为 `self.nodes.length()`（销毁后清零）；`dispose()` 后 `diagnostics().is_clean()` 与 `rt.diagnostics().is_clean()` 均为真。
  - 理由：直接对齐 `prism/main/src/virtual/virtual_tree.mbt` 的消费形态，使 100,000 节点 `expand_all()` 新增子 `OwnerScope` 数为 `0`，并保留既有 `TreeProjection` API 100% 不变。
  - 证据位置：`/Users/draco/Work/fluxionlab/prism/main/src/virtual/virtual_tree.mbt` L299-1136、`src/reconcile/tree_projection.mbt`。
  - 被否替代方案：修改既有 `TreeProjection` 去掉逐行 `Atom`/`OwnerScope`（会破坏既有公开类型 `FlattenedTreeNode` 兼容）。
  - 错的返工后果：仅限 `M-03` 内部实现与 `src/reconcile/pkg.generated.mbti`。

- **D-05：严格并行零冲突文件边界与 `.mbti` 校验**
  - 结论：所有代码与测试改动严格限定在 `src/reconcile/` 下，每次修改后运行 `bash scripts/update-mbti.sh` 且验证 `git diff -- src/pkg.generated.mbti` 为空；文档与证据严格限定在 `docs/reconcile-cursor-and-tree-keys/`。
  - 理由：与并行运行的 `Q-02`（`fenwick-utf16-undo-overlay-parity`）保持零文件交集，确保最终合并 `origin/main` 零冲突。
  - 证据位置：`docs/reconcile-cursor-and-tree-keys/evidence/d0/static-audit.txt`（`src/headless.mbt` 仅 `pub using` 类型，不展开方法签名）。
  - 被否替代方案：在 `src/headless.mbt` 提前重导出 `TreeKeyProjection`（违反 `Q-01` 边界并与 `Q-03` 职责重叠）。
  - 错的返工后果：导致与 `Q-02` 产生 `src/pkg.generated.mbti` 合并冲突。

- **D-06：四里程碑竖切推进（`M-01` → `M-02` → `M-03` → `M-04`）**
  - 结论：按优先级与返工风险排序，`M-01` 先关闭 `P0` 缺陷 `[Headless-P0-1]`，`M-02` 关闭 `[Headless-P1-7]` 并沉淀共享自发补丁过滤器，`M-03` 复用共享基础设施交付 `TreeKeyProjection[T, K]` 与 100k 压测，`M-04` 合并 `origin/main`、走 GitHub PR 双平台 CI 合入 `main` 并在 `origin/main` 干净克隆验收。
  - 理由：每个里程碑均为可独立运行验证的竖切片，消除跨里程碑返工（`M-02` 的过滤器直接供 `M-03` 复用）。
  - 证据位置：队列文档 `Q-01` 正文。
  - 被否替代方案：单个大步一次性改完三项并提 PR（失败定位与返工成本高）。
  - 错的返工后果：几乎无返工风险。

- **D-07：`TreeKeyProjection::replace_roots` 在绑定外部 `expanded_keys` 时采用「输入 `input.expanded` 为新树展开态并经 `RxSet::replace` 同步外部集合（保留集合中非本树无关外键）」**
  - 结论：
    1. 当 `TreeKeyProjection` 绑定外部 `expanded_keys = Some(ext_set)` 时，`replace_roots(roots)` 与 `expand_all()` / `collapse_all()` 一致：先校验父作用域存活、外部 `target` 存活可写、外部 `ext_set` 存活可写（只读/已销毁直接原子返回 `Err(InvalidPatch(...))`）及 `roots` 全树键唯一性；通过后以 `roots` 各节点的 `input.expanded` 为新树权威展开态，并将 `ext_set` 中属于旧树或新树的键增量同步为新树的展开键集合（保留 `ext_set` 中既不在旧树也不在新树的无关外部键），经 `SelfExpandedPatchFilter` 配合 `RxSet::replace`（或无 diff 时跳过）发射并过滤自产 `SetPatch`。
    2. `expand_all()` 与 `collapse_all()` 绑定外部 `ext_set` 时遵循同一共享集合保护原则：只增删属于当前 `self.nodes` 的键，不误清 `ext_set` 中不属于本树的无关外部键。
    3. 确认接口签名：`expanded_keys(self) -> @delta.RxSet[K]?`、`child_count(self, key : K) -> Int32`（缺失返 `0`）、`children_of(self, key : K) -> Array[K]`（缺失返 `[]`，存在返副本）、`expand_all`/`collapse_all`/`replace_roots` 均返回 `Result[Unit, ReconcileError[K]]`。
  - 理由：与 `prism/main/src/virtual/virtual_tree.mbt::replace_roots` 的全树替换语义、`expand_all`/`collapse_all` 的命令式覆盖语义及验收记录 `M-03.1` 第 5 条（`N-02`）完全一致，同时避免共享 `RxSet` 被误清空无关外部键。
  - 证据位置：`M-03.1` 工作者提问与主 agent 回答（`retro.md`）、`/Users/draco/Work/fluxionlab/prism/main/src/virtual/virtual_tree.mbt` L1045-1136。
  - 被否替代方案：在 `replace_roots` 中忽略 `input.expanded` 改由 `ext_set` 覆盖（违背命令式整树替换直觉，且与只读拒绝规则语义割裂）。
  - 错的返工后果：仅限 `M-03` 内 `replace_roots` 语义微调。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖决定 | 消除方式与分支 |
|---|---|---|---|---|
| R-01 | 已退休 | 在 `src/reconcile/` 新增 `TreeKeyProjection` 或方法是否会触发 `src/pkg.generated.mbti` 变化导致与 `Q-02` 冲突 | D-05 | 立项期已验证：`src/headless.mbt` L21-33 仅 `pub using` 类型名，不展开方法签名，新增类型或方法不触碰 `src/pkg.generated.mbti`（证据：`evidence/d0/static-audit.txt`）；每步 CI 额外断言 `git diff -- src/pkg.generated.mbti` 为空。 |
| R-02 | 已退休 | `KeyedReconciler` 分叉自愈时与既有 `keyed_reconciler_adversarial_test.mbt` 的兼容及 `item_eq == None` 下存活键是否出现伪 `on_update` | D-01, D-02 | `cycle 1` 已在 `M-01` 验证退休：提交 `5c15944` 通过 `diverge_base_epoch` 与溢出归一化消除 `item_eq == None` 伪 `on_update`，覆盖头插删旧、尾插 `pop`/`set`、多批非法→合法、240 步双轨随机状态机与 `batch_seq` 溢出白盒测试，干净克隆三后端 `./src/reconcile` 33/33 与全仓 CI 101/101 全绿（证据：`evidence/cycle-1/acceptance-clean-clone.txt`）。 |
| R-03 | 已退休 | `TreeProjection` 在 `QueueScheduler` 与外部 `RxSet` 混合交错（含 `B-01` 反例 `proj.expand -> ext.delete -> proj.collapse -> ext.add`、先外部删后自发加、先自发加后外部删、`Replace` 混合自发删）下是否发生误滤或漏滤 | D-03 | `cycle 2` 已在 `M-02` 验证退休：提交 `3417830` 新建共享 `SelfExpandedPatchFilter` 并移除 `syncing_expanded_set`，修复前先红 `6 != 0`（`evidence/cycle-2/red-before-fix.txt`），修复后覆盖 `rt.batch`/`QueueScheduler` 纯程序化 0 次冗余重跑、`B-01` 标准/反转/手工变体与 2×120 波次随机混合交错状态机，干净克隆三后端 `./src/reconcile` 38/38 与全仓 CI 106/106 全绿（证据：`evidence/cycle-2/acceptance-clean-clone.txt`）。 |
| R-04 | 已退休 | 100,000 节点 `TreeKeyProjection::expand_all()` 在 `js` / `wasm-gc` / `native` 三后端的栈安全性、执行耗时与 `OwnerScope` 增量严格为 `0` | D-04 | `cycle 3` 已在 `M-03` 验证退休：提交 `cb79006` 落地非递归显式栈 `TreeKeyProjection[T, K]` 与 100,000 节点（10,000 深度链 + 90,000 宽分支）`expand_all`/`collapse_all` 压测，干净克隆三后端 `./src/reconcile` 47/47（`native` 1.74s / `js` 0.69s / `wasm-gc` 0.69s）与全仓 CI 115/115（3.12s）全绿，无栈溢出且 `active_scopes`/`created_scopes` 增量严格为 `0`（证据：`evidence/cycle-3/acceptance-clean-clone.txt`）。 |

## 5. 验收契约

### C-01（核心目标 1：`KeyedReconciler` 游标镜像与拒批自愈 — A 类）

- **适用条件、应有结果与结束依据**：涵盖绑定 `source : @delta.RxList[T]` 与手动 `apply_patches` 的全部 5 类 `ListPatch` 合法/重复键/越界/非双射组合及 `DISPOSING` 场景；`DuplicateKey` 拒批保活 `accepted` 且推进 `cursor`，后续消除重复键后自动平滑对齐 `source`，`InvalidPatch` 回滚 `cursor`；三后端全部单测通过且双重 `RetainedDiagnostics::is_clean()` 为真即结束。
- **人口权威来源**：`src/reconcile/keyed_reconciler_test.mbt`、`src/reconcile/keyed_reconciler_adversarial_test.mbt` 及 `src/headless_test.mbt` 中全部 `KeyedReconciler` 用例。
- **信任基**：MoonBit 1.0 工具链、`@delta`（`.deps/delta`）只读上游语义、`scripts/ci.sh` 三后端门禁。
- **未知即失败**：任何未通过断言、编译警告、`.mbti` 漂移或诊断非零均判失败。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：修复前编写/确认先红后绿回归（头插重复键后 `splice(1, 1)` 误删存活项、尾插重复键后 `pop()` 报伪越界 `InvalidPatch` 在修复前必红，修复后三后端全绿）。
- **立项真实切片运行**：`moon test --target {native,js,wasm-gc} ./src/reconcile`（27/27 通过，0 失败，0 未知；证据 `evidence/d0/baseline-ci.txt`），单位成本：单后端 0.11s–0.30s，全仓 CI 0.60s。

### C-02（核心目标 2：`TreeProjection` 自发补丁精确过滤 — A 类）

- **适用条件、应有结果与结束依据**：涵盖同步 `rt.batch`、外部嵌套 `rt.batch`、`QueueScheduler` 延迟刷新下的 `set_expanded`/`expand`/`collapse`/`toggle`/`insert_subtree`/`remove_subtree` 及外部 `RxSet` 混合交错操作；纯程序化操作 `apply_expanded_patches` 冗余重跑计数严格为 `0`，混合批与 DFS 参考模型和 `expanded_set` 100% 一致；三后端全部单测通过且双重 `RetainedDiagnostics::is_clean()` 为真即结束。
- **人口权威来源**：`src/reconcile/tree_projection_test.mbt`、`src/reconcile/tree_projection_adversarial_test.mbt`、`src/reconcile/tree_projection_wbtest.mbt` 中全部 `TreeProjection` 用例。
- **信任基**：同 `C-01`。
- **未知即失败**：同 `C-01`。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：先在基线验证白盒冗余重跑断言在 `rt.batch` 与 `QueueScheduler` 下必红（当前 `syncing_expanded_set` 提前复位会触发冗余重跑），修复后严格为 `0` 且三后端全绿。
- **立项真实切片运行**：同 `evidence/d0/baseline-ci.txt`（27/27 通过，0 失败，0 未知；单后端 0.11s–0.30s）。

### C-03（核心目标 3：`TreeKeyProjection[T, K]` 与 PR+CI 合入 — A 类）

- **适用条件、应有结果与结束依据**：涵盖 `TreeKeyProjection[T, K]` 全部构造、查询（`depth`/`has_children`/`is_expanded`/`parent_key`/`data`/`visible_index_of` 等）、增删展折（含 `expand_all`/`collapse_all`/`replace_roots`、外部 `target` / `expanded_keys` + `QueueScheduler`、`DISPOSING` 防御）及 100,000 节点 `expand_all()` 显式栈无递归且新增子 `OwnerScope` 数为 `0`，既有 `TreeProjection` 零破坏，最终通过 PR + GitHub Actions 双平台 CI 合入 `main` 并在 `origin/main` 干净克隆上通过 `bash scripts/ci.sh`。
- **人口权威来源**：新增 `src/reconcile/tree_key_projection_test.mbt`（及必要白盒测试）、全仓 `bash scripts/ci.sh`（三后端 + `README.mbt.md` doctests）与 GitHub Actions `.github/workflows/ci.yml`。
- **信任基**：MoonBit 工具链、`@delta` 只读上游、`scripts/ci.sh`、GitHub Actions `ubuntu-latest` + `macos-latest`。
- **未知即失败**：同 `C-01`。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：正向覆盖 100k 节点 `expand_all()` 0 子作用域增量 + 随机操作流对照 DFS 参考模型；负向覆盖重复键（含折叠子树）、缺失父节点、越界索引、已销毁/DISPOSING 父作用域、只读外部 `target`/`expanded_keys` 返回对应 `Err(ReconcileError)` 且 0 泄漏。
- **立项真实切片运行**：基线 `bash scripts/ci.sh` 95/95 通过（0 失败，0 未知，0.60s；证据 `evidence/d0/baseline-ci.txt`）。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 可观察结果 | 覆盖要求 | 退休风险 | 验收命令 | 进度量 | 估算圈数 | 初始步划分 |
|---|---|---|---|---|---|---|---|---|---|
| M-01 | 已完成 | 无 | `KeyedReconciler` 实现 `cursor`/`accepted` 双序列分离与拒批自愈，三后端单测覆盖头插删旧、尾插 `pop`、多批非法→合法、手动流、`InvalidPatch` 回滚与零泄漏，既有全仓 CI 全绿 | REQ-01, REQ-04 | R-02 | `bash scripts/ci.sh` + `git diff -- src/pkg.generated.mbti` 为空 | `open-milestones(down)` | 1（基线测试 0.6s，1 步可闭环） | `M-01.1`: 实现 `KeyedReconciler` 游标镜像与自愈、对齐对抗测试并新增全套回归测试、同步 `.mbti`、通过三后端 CI 并提交检查点 |
| M-02 | 已完成 | M-01 | `TreeProjection` 移除 `syncing_expanded_set`，落地共享自发 `SetPatch` 因果过滤器，`rt.batch` 与 `QueueScheduler` 下纯程序化操作 0 次冗余重跑、混合交错 100% 正确收敛 | REQ-02, REQ-04 | R-03 | `bash scripts/ci.sh` + `git diff -- src/pkg.generated.mbti` 为空 | `open-milestones(down)` | 1（单文件改动 + 白盒/黑盒回归） | `M-02.1`: 实现共享自发 `SetPatch` 过滤器并重构 `TreeProjection` 4 处写点、补齐 `rt.batch`/`QueueScheduler`/混合批白盒与黑盒测试、通过三后端 CI 并提交检查点 |
| M-03 | 已完成 | M-02 | 新增 `src/reconcile/tree_key_projection.mbt`（`TreeKeyProjection[T, K]`），支持全部 `O(1)` 查询与显式栈变更、100,000 节点 `expand_all()` 子作用域增量为 `0`，既有 `TreeProjection` 零破坏 | REQ-03, REQ-04 | R-04 | `bash scripts/ci.sh` + `git diff -- src/pkg.generated.mbti` 为空 | `open-milestones(down)` | 1（复用 `M-02` 解析与过滤基础设施） | `M-03.1`: 实现 `TreeKeyProjection[T, K]`、新增完整功能/对抗/100k 零子作用域压测、运行 `bash scripts/update-mbti.sh` 与 `bash scripts/ci.sh` 并提交检查点 |
| M-04 | 已完成 | M-03 | 合并最新 `origin/main`（无 rebase）、`bash scripts/ci.sh` 全绿、推送分支建 PR、GitHub Actions 双平台 CI 全绿后 `gh pr merge --merge` 合入 `main`，验收者在 `origin/main` 干净克隆上复验全绿 | REQ-04, REQ-05 | 无 | `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`（于 `origin/main` 干净克隆）+ `gh pr view --json state,mergedAt` | `open-milestones(down)` | 1（合并 + PR CI 等待与合入） | `M-04.1`: 合并 `origin/main`、通过本地 CI、推送分支创建 PR、等待双平台 CI 全绿并 `gh pr merge --merge`（不传 `--delete-branch`） |

- **量反映不了的完成条件（每圈由验收者核对）**：
  - `git diff --name-only origin/main...HEAD` 中代码路径仅限 `src/reconcile/`，不含 `src/pkg.generated.mbti`、`src/headless.mbt`、`src/moon.pkg`、`README.mbt.md`、`scripts/` 或其它子包；
  - `.deps/delta` 工作树零改动，全仓零 `extern` FFI；
  - 所有新增测试在 `native`/`js`/`wasm-gc` 三后端均实际执行且双重 `RetainedDiagnostics::is_clean()` 为真。

## 7. 估算与硬预算

- **预计总圈数**：`C = 4`（`M-01..M-04` 各 1 圈）。
  - 依据与假设：实测全仓三后端 `bash scripts/ci.sh` 仅耗时 0.60s（增量编译下 < 5s）；由于本项目无上一任务终止总结实测值，假设每步工作者耗时约 3–8 分钟、每圈验收者干净克隆核验耗时约 1–3 分钟、远端 PR CI 约 2–4 分钟，复评预期 0 次；下一次核对点为 `M-01` 验收完成后。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task 价值判断）；当前已用量：`0 美元`。
  - 无外部日历时间或圈数硬上限（受 `design-round <= 3` 协议上限约束）。
