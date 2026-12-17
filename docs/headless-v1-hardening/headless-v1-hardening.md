```text
status: 已完成
design-round: 0/3
cycle: 3/3
current-milestone: M-03
milestones: 3/3
risks: 3/3
progress: remaining-milestones(down): 3, 2, 1, 0
reentries: 0
next-step: 无（全部里程碑已完成）
```

# 设计文档：`headless-v1-hardening`（v1 审计缺陷闭合与 `@delta` `ScopedAction` 活性加固）

## 1. 背景与基线

- **任务基线**：
  - Git 分支：`headless-v1-hardening`（从 `main` 切出的隔离 worktree `/Users/draco/Work/fluxionlab/headless/headless-v1-hardening`）
  - 基线提交：`b35a9227fa99c33e364830b4111e20a684422561`（`queue(headless): add and dispatch Q-06 headless-v1-hardening`）
  - 工作树状态：产品代码与配置相对 `origin/main` 零改动；仅含新建任务目录 `docs/headless-v1-hardening/`
  - 只读上游依赖：`.deps/delta -> /Users/draco/Work/fluxionlab/delta-scoped-rc`，提交 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`；经 `d0` 最小实验核验该提交已合入远端 GitHub `fluxionlab/delta`（`Merge pull request #16 from fluxionlab/fix/scoped-docs-and-ci-mbti`），导出 `pub using @core {type ScopedAction}`、`type ScopedCallback`、`type ScopedCell`（证据：`evidence/d0/audit-baseline-probes.txt`）。
- **基线测试与门禁实测**（证据：`evidence/d0/baseline-ci.txt`、`evidence/d0/baseline-slice-counts.txt`）：
  - `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端全部 `--deny-warn` 零警告通过：`86/86`（热缓存 `0.78s`，冷构建 `5.24s`）。
  - 分包单测基线计数（`native`）：`src/undo: 10`、`src/reconcile: 21`、`src/fenwick: 18`、`src/utf16: 10`、`src/overlay: 22`、`src: 5`（合计 `86`）。
- **待闭合 6 项独立审计问题基线核实**（证据：`evidence/d0/audit-baseline-probes.txt`）：
  1. `[P2-5]` `.github/workflows/ci.yml:28` 仍锁定旧提交 `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`；`moon.mod:14` 仍包含 `TableModel` 与 `FormModel`。
  2. `[P1-1]` `src/` 下 0 处使用 `ScopedAction`/`ScopedCell`；`UndoStack`、`KeyedReconciler`、`TreeProjection` 仅检查布尔标志与 `OwnerScope::is_alive()`，无法在父/祖父作用域 `dispose()` 预标记 `SCOPE_FLAG_DISPOSING` 后、自身 `on_cleanup` 尚未执行前的窗口期拒绝后注册兄弟 `on_cleanup` 的跨兄弟命令式调用。
  3. `[P1-3]` `TreeProjection::visible_index_of` 对 `self.visible_keys` 做 `O(V)` 线性扫描，且 `apply_expanded_patches` 在循环中逐节点调用 `collapse_visible_node`/`expand_visible_node` 导致 `O(M * V)` 扫描。
  4. `[P2-1]` `FenwickHeights::visible_range` 第 529 行调用 `sanitize_size(scroll_offset)` 将 `+Infinity` 归零为 `0.0`，`fenwick_test.mbt:236` 亦把 `visible_range(+Infinity, 10.0)` 错断为头部 `vr0`。
  5. `[P2-3]` `src/fenwick/fenwick.mbt::validate_reorder_info` 在退化 `EXPLICIT` 空移动分支未校验 `(info.kind, info.start, info.new_start, info.limit)` 与 `info.moved_count < 0`，导致对 `len = 3` 的 `ReorderInfo::from_swap(99, 99, 1)`、`limit < 0` 等放行返回 `Ok(())`，与 `src/reconcile/reorder.mbt::validate_reorder_info` 语义不一致。
  6. `[P2-2]` `src/utf16/grapheme.mbt:210` 注释笼统写为 `UAX #29 GB1–GB13`，未精确说明已实现规则集合及不包含 `GB9a`/`GB9b`/`GB9c` 数据表。

## 2. 目标与完成定义

| 核心目标 / 编号要求 | 承重映射 | 确立方式 | 所属里程碑 |
|---|---|---|---|
| **核心目标 1** | `REQ-01`、`REQ-02`、`REQ-07` | 契约 `C-01`（CI 配置/元数据核验 + 三组件跨兄弟 `DISPOSING` 窗口期对抗单测 + Perceus 零泄漏归零断言 + `bash scripts/ci.sh` 三后端全绿） | `M-01` |
| **核心目标 2** | `REQ-03`、`REQ-07` | 契约 `C-02`（`TreeProjection` 索引缓存 `O(1)` 步数断言 + 多节点同批 `apply_expanded_patches` 无 `O(M*V)` 扫描断言 + 全拓扑对账单测 + `bash scripts/ci.sh` 三后端全绿） | `M-02` |
| **核心目标 3** | `REQ-04`、`REQ-05`、`REQ-06`、`REQ-07`、`REQ-08` | 契约 `C-03`（`visible_range(+Infinity)` 对照单测 + 双包 `validate_reorder_info` 等价矩阵单测 + `grapheme.mbt` 文档核查 + 本地与远端 `PR+CI` 双平台全绿合入 `main` + `origin/main` 干净克隆复验） | `M-02`、`M-03` |
| `REQ-01` (`[P2-5]`) | 核心目标 1 | 核对 `.github/workflows/ci.yml` 默认 `ref == 7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e` 且 `moon.mod` `description` 不含 `TableModel`/`FormModel` 并准确涵盖 5 大子包 | `M-01` |
| `REQ-02` (`[P1-1]`) | 核心目标 1 | `UndoStack`/`KeyedReconciler`/`TreeProjection` 绑定 `@delta.ScopedAction` 哨兵并通过三后端跨兄弟 `DISPOSING` 回归单测与 `is_clean()` 断言 | `M-01` |
| `REQ-03` (`[P1-3]`) | 核心目标 2 | `TreeProjection` 白盒步数断言 + 黑盒 5,000+ 节点连续查询与多节点同批切换回归单测三后端全绿 | `M-02` |
| `REQ-04` (`[P2-1]`) | 核心目标 3 | `src/fenwick/fenwick_test.mbt` 覆盖正总高与全零表下 `+Infinity`/`-Infinity`/`NaN`/有限超界值与 `overscan` 边界对照 | `M-02` |
| `REQ-05` (`[P2-3]`) | 核心目标 3 | `src/fenwick/fenwick_test.mbt`、`src/reconcile/keyed_reconciler_test.mbt` 及 `src/headless_test.mbt` 双包等价矩阵覆盖全部退化与越界重排用例 | `M-02` |
| `REQ-06` (`[P2-2]`) | 核心目标 3 | `src/utf16/grapheme.mbt` 公开函数注释精确列出覆盖规则并明确排除 `GB9a`/`GB9b`/`GB9c` | `M-02` |
| `REQ-07`（范围与门禁） | 核心目标 1、2、3 | 白名单路径检查 + 零 FFI/零 `.deps/delta` 污染 + `bash scripts/update-mbti.sh` 零漂移 + `bash scripts/ci.sh` 三后端全绿 | `M-01`、`M-02`、`M-03` |
| `REQ-08`（合入与终验） | 核心目标 3 | 合并 `origin/main` -> `gh pr create` -> `gh pr checks --watch` 双平台全绿 -> `gh pr merge --merge` -> `origin/main` 干净克隆 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta-scoped-rc bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿 | `M-03` |

**完成定义**：契约 `C-01`、`C-02`、`C-03` 全部通过（残余容忍为 `0`），风险 `R-01..R-03` 全部退休，里程碑 `M-01..M-03` 全部经独立验收者判定为 `已完成`。

## 3. 决定登记

- **D-01（`[P2-5]` 上游 `@delta` 版本锁定与 `moon.mod` 元数据更新）**
  - **结论**：将 `.github/workflows/ci.yml` 第 28 行默认 `ref` 更新为 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`；将 `moon.mod` 的 `description` 改为准确概括 `fenwick`、`reconcile`、`utf16`、`undo`、`overlay` 五大纯算法与增量状态结构子包，移除 `TableModel` 与 `FormModel`。
  - **理由**：`.deps/delta` 当前本地与远端均已具备 `7a803b7`（含 `ScopedAction`/`ScopedCell`），CI 必须与本地锁定同一提交以保障 `PR+CI` 可编译通过；`TableModel`/`FormModel` 已明确移出项目画像范围。
  - **证据**：`evidence/d0/audit-baseline-probes.txt`（远端 `gh api repos/fluxionlab/delta/commits/7a803b7...` 返回有效提交）。
  - **被否替代方案**：在 CI 中使用浮动 `'main'` 分支（会破坏可复现构建与确定性门禁）。
  - **若错误的返工后果**：远端 GitHub Actions 拉取旧版 `@delta` 将因缺少 `ScopedAction` 编译失败，需修正 `ci.yml` 重跑 `PR+CI`。

- **D-02（`[P1-1]` 三类组件统一采用 `@delta.ScopedAction` 活性哨兵拦截 `SCOPE_FLAG_DISPOSING` 窗口期）**
  - **结论**：在 `UndoStack[Entry]`、`KeyedReconciler[T, K]`、`TreeProjection[T, K]` 内各增加私有字段 `priv mut liveness : @delta.ScopedAction?`，于各自 `try_new` / `finish_tree_projection_init` 成功创建自身子 `OwnerScope` 后立即绑定 `Some(@delta.ScopedAction::empty(rt, owner=child_scope))`，并在 `dispose_internal()` / `cleanup_resources()` 置为 `None`。
    - `UndoStack`：新增私有辅助 `fn is_active(self) -> Bool`（`!self.disposed && (self.liveness is Some(s) && s.is_alive())`）。`is_alive()` 复用 `is_active()`；`push`、`undo`、`redo`、`break_coalescing`、`clear` 入口及 `push` 合并回调后 / `redo` 淘汰回调后均以 `!self.is_active()` 拒绝（`push`/`undo`/`redo` 返回 `false`，`break_coalescing`/`clear` 静默无副作用）；只读查询 `can_undo`/`can_redo`/`peek_undo`/`peek_redo`/`undo_len`/`redo_len` 仍保持与既有销毁语义一致（销毁前仅拦截写/回放/变更与反映活性，进入 `dispose_internal` 后清零，且 `diagnostics()` 中 `alive` 与 `active_scope` 反映 `is_active()`；销毁完成后 `is_clean() == true`）。
    - `KeyedReconciler`：将 `is_parent_active()` 与 `is_alive()` 统一改为检查 `self.alive && !self.cleaned_up && (self.liveness is Some(s) && s.is_alive())`；`apply_patches`（入口、Phase 2 分配前及 Phase 3 批内各阶段检查）与 `resync` 在 `DISPOSING` 窗口期立即返回 `Err(ParentScopeDisposed)`，零状态修改、零子作用域分配、零回调触发。
    - `TreeProjection`：将 `is_parent_active()` 与 `is_alive()` 统一改为检查 `self.alive && !self.cleaned_up && (self.liveness is Some(s) && s.is_alive())`；覆盖全部公开变更入口 `set_expanded`、`expand`、`collapse`、`toggle`、`apply_expanded_patches`、`insert_subtree`、`insert_subtree_with_accessor`、`remove_subtree`、`update_data`，在 `DISPOSING` 窗口期立即返回 `Err(ParentScopeDisposed)`，零状态修改、零子作用域分配、零外部 `target`/`expanded_set` 写入。
  - **理由**：`.deps/delta/src/core/runtime.mbt` 的 `mark_subtree_disposing_raw` 在执行任何 `on_cleanup` 前就为整个待销毁子树打上 `SCOPE_FLAG_DISPOSING`，`ScopedAction::is_alive()` 直接调用 `rt.is_scope_active_raw` 做 `O(1)` 位掩码判断，且其内部 cleanup 闭包只捕获 `ScopedCellState` 值盒不持有 `Runtime` 或宿主对象引用，不会引入 Perceus RC 环；所有公开 `.mbti` 签名保持 100% 兼容。
  - **证据**：`.deps/delta/src/core/scoped.mbt:34-47,80-83,194-248`、`.deps/delta/src/core/runtime.mbt:885-895,1863-1910`。
  - **被否替代方案**：每次调用尝试 `rt.try_create_child_scope` 再立即 `dispose()` 做活性探针（会产生 Arena 槽位分配/递增 generation 与额外开销，违背零分配与 `O(1)` 要求）；或在 `parent` 上额外注册 cleanup 标志（无法在同父或祖父销毁时先于后注册兄弟执行）。
  - **若错误的返工后果**：若 `ScopedAction` 造成额外 cleanup 残留或 `diagnostics().is_clean()` 失败，将在 `M-01` 单测与 200 轮长稳回归立即暴露并需重构活性机制。

- **D-03（`[P1-3]` `TreeProjection` 可见索引缓存 `dirty_index_from` 与 `apply_expanded_patches` 去冗余扫描）**
  - **结论**：
    1. 在 `VisibleNodeRecord[T, K]` 中增加 `mut visible_index : Int32`；在 `TreeProjection[T, K]` 中增加 `priv mut dirty_index_from : Int32`（初始化为 `init_visible_keys.length()`，每次 `VisibleNodeRecord` 创建时赋予精确 `visible_index`）以及私有白盒观测计数器 `priv mut index_relabel_steps : Int32`（仅包内白盒测试断言，不改变公开 `.mbti`）。
    2. 不变量：对所有 `0 <= i < self.dirty_index_from`，`self.visible_entries[self.visible_keys[i]].visible_index == i`。`ensure_visible_indices_synced()` 仅在 `self.dirty_index_from < self.visible_keys.length()` 时将 `[dirty_index_from, visible_keys.length())` 的 `visible_index` 补齐并累加 `index_relabel_steps`，然后令 `dirty_index_from = self.visible_keys.length()`。
    3. `visible_index_of(key)` 先检查 `self.visible_entries.contains(key)`（不存在直接 `None`），再调用 `ensure_visible_indices_synced()` 并直接返回 `Some(vis.visible_index)`：无拓扑变动下 `dirty_index_from == visible_keys.length()`，连续查询严格 **`O(1)`（0 次数组扫描、0 次重标）**。
    4. 所有局部 `Splice` 点（`expand_visible_node_at`、`collapse_visible_node_at`、`commit_parsed_subtree_insert`、`remove_subtree`）：插入新节点时赋予 `visible_index = pos + j` 并令 `dirty_index_from = min(dirty_index_from, pos + ins_len)`（尾部追加直接保持满同步，零重标）；删除时令 `dirty_index_from = min(dirty_index_from, pos)`；`cleanup_resources()` 置 `dirty_index_from = 0`。
    5. `apply_expanded_patches` 多节点批量切换：
       - Phase 2 进入前调用一次 `ensure_visible_indices_synced()`。
       - **Collapse 趟**：将 `to_collapse` 中处于 `visible_entries` 且 `rendered_expanded == true` 的候选按初始缓存位置 `init_pos` 升序排序（不可见节点直接计数 `collapse_ops += 1`）；单趟维护 `pruned_until : Int32 = -1` 与 `cum_deleted : Int32 = 0`：若 `init_pos <= pruned_until` 说明已被更浅祖先的折叠覆盖直接跳过；否则实时位置 `cur_pos = init_pos - cum_deleted`，直接调用 `collapse_visible_node_at(k, cur_pos)`（不调用 `visible_index_of`，折叠趟内 **0 次重标**），并更新 `pruned_until = init_pos + desc_count`、`cum_deleted += desc_count`。
       - **Expand 趟**：仅当存在待展开节点且 Collapse 趟实际移除了可见节点（`cum_deleted > 0`）时，执行一次 `ensure_visible_indices_synced()`；筛出当前处于 `visible_entries` 且 `!rendered_expanded` 的节点（因为 Phase 1 已同步全部 `rec.expanded = true`，任何可见祖先展开都会通过 `collect_visible_descendants` 一次性带上其已设为展开的后代，故这批可见未展开节点两两严格不交），隐藏节点仅计 `expand_ops += 1`；按其初始缓存位置 `init_pos` 升序排序，单趟维护 `cum_inserted : Int32 = 0`，实时位置 `cur_pos = init_pos + cum_inserted`，直接调用 `expand_visible_node_at(k, cur_pos)`（展开趟内 **0 次重标**），累加 `cum_inserted += inserted_len`。
       - 保留既有 Phase 2 失败时全回滚/对称恢复语义，且不改变公开 API 或单节点局部单 `Splice` 语义。
  - **理由**：把索引直接存入既有的 `VisibleNodeRecord` 无需额外哈希表维护双份键；按初始 DFS 前序位置单趟偏移推进将 `M` 节点同批切换的索引同步总代价严格控制在 `O(V)`（至多 1–2 次线性扫描）+ `O(M log M)`，彻底根除 `O(M * V)` 扫描。
  - **证据**：`src/reconcile/tree_projection.mbt:700-713,919-1019,1152-1350`。
  - **被否替代方案**：引入平衡树/Fenwick 维护动态顺序统计（对 `M` 批 `Splice` 增加大量结构复杂度且 `target.splice` 本身作用于数组，收益不匹配复杂度）；或在每次 `Splice` 后立刻全量重标（多节点同批切换仍退化为 `O(M * V)`）。
  - **若错误的返工后果**：若 `pruned_until` / `cum_deleted` / `cum_inserted` 或 `dirty_index_from` 边界出错，会导致节点删错位或 `visible_index_of` 与 `visible_keys` 漂移，需在 `M-02` 通过随机/嵌套对抗测试彻底检验。

- **D-04（`[P2-1]` `FenwickHeights::visible_range(+Infinity, viewport_size)` 极值钳制对称性）**
  - **结论**：在 `src/fenwick/fenwick.mbt::visible_range` 中将 `let sy = sanitize_size(scroll_offset)` 替换为：
    ```moonbit
    let sy = if scroll_offset.is_nan() || scroll_offset <= 0.0 {
      0.0
    } else {
      scroll_offset
    }
    ```
    使 `NaN`、`-Infinity`、负值、`-0.0` 保持归一化为 `0.0`，而 `+Infinity` 在 `total > 0.0` 时命中 `sy >= total` 末尾分支返回 `(max(0, n - ov), n)`（与 `visible_range(total, vh, overscan)` / `clamp_scroll_offset(+Infinity, total)` 一致），在全零表（`total == 0.0`）时经 `index_at_offset(+Infinity) == n - 1` 与 `lower_bound_lt(+Infinity) == n` 返回 `(max(0, n - 1 - ov), n)`（与 `zeros.visible_range(5.0, vh, overscan)` 及 `index_at_offset(+Infinity)` 一致）。同步更新 `src/fenwick/fenwick_test.mbt` 中 `naive_visible_range` 与边界测试断言。
  - **理由**：保持 `visible_range` 关于 `scroll_offset` 的全定义域单调性，消除 `+Infinity` 跳回头部 `(0, ...)` 的反直觉缺陷，且不破坏既有的全零表正偏移测试与 `scroll_offset >= total` 既有契约。
  - **证据**：`src/fenwick/fenwick.mbt:484-550`、`src/fenwick/scroll_anchor.mbt:5-13`、`src/fenwick/fenwick_test.mbt:225-258`。
  - **被否替代方案**：将 `+Infinity` 钳制到 `max(0.0, total - vh)`（会造成 `visible_range(1000.0, 10.0) == (6, 6)` 而 `visible_range(+Infinity, 10.0) == (4, 5)` 的非单调悖论，并与既有 `visible_range(total, vh) == (n, n)` 契约冲突）。
  - **若错误的返工后果**：仅局限于 `src/fenwick/`，返工范围极小。

- **D-05（`[P2-3]` `src/fenwick` 与 `src/reconcile` 双包 `validate_reorder_info` 校验规则完全对齐）**
  - **结论**：保持五大子包彼此独立（`fenwick` 与 `reconcile` 零互依赖），将 `src/fenwick/fenwick.mbt::validate_reorder_info` 与 `src/reconcile/reorder.mbt::validate_reorder_info` 统一对齐为同一套严格判定逻辑：
    1. `len < 0`、`info.moved_count < 0`、`info.moved_count > 0 && len == 0` 均返回 `Err(...)`。
    2. `info.affected_range` 非空时校验 `0 <= lo <= hi < len`。
    3. 规范 `Reposition` / `Swap` 校验 `Some(start), Some(new_start), Some(limit)` 且 `limit > 0`、`0 <= start < len`、`0 <= new_start < len`、`limit <= len - start`、`limit <= len - new_start`；`Swap` 且 `limit > 1` 校验 `|start - new_start| >= limit`。
    4. `Permutation` 校验 `0 <= info.permutation_length() <= len`。
    5. `EXPLICIT` 分支（覆盖 `@delta` 退化构造的空移动 `Swap`/`Reposition`）：先校验 `(info.kind, info.start, info.new_start, info.limit)`——当 `kind` 为 `Reposition | Swap` 且三元组俱全时，校验 `limit >= 0`、`0 <= start <= len`、`0 <= new_start <= len`，若 `limit > 0` 再校验 `start < len && limit <= len - start`、`new_start < len && limit <= len - new_start` 以及 `Swap && start != new_start && limit > 1` 时不重叠；再校验 `info.moves()` 越界、重复源/目标与封闭双射。
    6. 更新 `src/fenwick/fenwick_test.mbt` 中原先放行越界退化用例的 2 行测试（`from_swap(0, 2, -1)` on `len=0`、`from_reposition(0, 2, 0)` on `len=0` 改为 `Err(_)`），并新增 `from_swap(99, 99, 1)` on `len=3` 等全套用例及 `src/headless_test.mbt` 双包等价矩阵测试。
  - **理由**：`src/headless.mbt` 将根门面 `validate_reorder_info` 重导出自 `@fenwick`，而 `KeyedReconciler` 内部使用 `@reconcile::validate_reorder_info`；两者必须对全部输入保持 100% 语义等价，避免调用者经根门面预检通过后在 `KeyedReconciler` 被拒或反之。
  - **证据**：`.deps/delta/src/patch/types.mbt:178-193,229-244`、`src/fenwick/fenwick.mbt:256-349`、`src/reconcile/reorder.mbt:6-79`、`src/fenwick/fenwick_test.mbt:328-344`。
  - **被否替代方案**：让 `src/reconcile` 依赖 `src/fenwick` 复用同一函数（违反项目画像「五大子包彼此独立」单向无环边界）。
  - **若错误的返工后果**：跨包等价矩阵测试会立即拦截任何单边遗漏，局部可控。

- **D-06（`[P2-2]` `src/utf16/grapheme.mbt` 文档精确化与 PR 提交卫生）**
  - **结论**：精确改写 `src/utf16/grapheme.mbt` 中 `is_grapheme_boundary` 及相关公开函数文档注释，逐条列出实际实现的 UAX #29 规则（UTF-16 代理对、`CRLF`/GB3、Control/CR/LF GB4–GB5、韩文音节 GB6–GB8、Extend/ZWJ GB9、Emoji ZWJ GB11、肤色修饰符、VS16、键帽 `U+20E3` 与区域指示符国旗配对 GB12–GB13），并显式声明不含婆罗米系间距标记 `GB9a`/`GB9b` 与印度系辅音连字 `GB9c` 数据表；不改动任何运行时语义。分支检查点与 PR 只提交产品代码/测试/CI 配置/`.mbti`，`docs/headless-v1-hardening/` 在终态由主 agent 统一提交并按隔离 worktree 规则合入 `main`。
  - **理由**：文档与真实实现 100% 匹配，避免调用者误假设支持婆罗米系连字；保持 PR 提交干净并避免远端 CI 为纯过程文档重复执行。
  - **证据**：`src/utf16/grapheme.mbt:1-353`。
  - **被否替代方案**：引入完整 Unicode `GB9a`/`GB9b`/`GB9c` 大型查表（超出 Q-06 明确要求且违背零膨胀工具箱定位）。
  - **若错误的返工后果**：无架构返工风险。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 负责里程碑 | 状态 |
|---|---|---|---|---|---|
| **R-01** | 在 `UndoStack`、`KeyedReconciler`、`TreeProjection` 中绑定 `@delta.ScopedAction` 后，是否在显式 `dispose()`、父/祖父 `dispose()` 及 200 轮长稳压测中保持 `is_clean()` 与 `rt.diagnostics().is_clean()` 100% 归零且不破坏既有 86 个单测（尤其是 `UndoStack::diagnostics()` 的 `retained_closures` / `active_scope` 与 `KeyedReconciler`/`TreeProjection` 的 `active_scopes` 计数） | `D-02` | `M-01` 在三类组件接入 `ScopedAction` 并运行跨兄弟 `DISPOSING` 对抗单测 + `bash scripts/ci.sh`（含 200 轮四层零泄漏回归）。若 `ScopedAction` 内部 cleanup 计数影响 `rt.diagnostics()` 或 `is_clean()`，则按实际 `RuntimeDiagnostics` 字段定位修正清理时序（`cleanup_resources` 先置 `liveness = None`）再复验 | `M-01` | 已退休（Cycle 1：`4d2f39f` 干净克隆三后端 `90/90` 全绿） |
| **R-02** | `TreeProjection` 引入 `visible_index` + `dirty_index_from` 惰性重标与 `apply_expanded_patches` 按位置单趟偏移推进后，在深度嵌套祖先-后代同批混杂折叠/展开、局部失败回滚、动态 `insert_subtree` / `remove_subtree` 等全部组合下是否仍保持 `visible_index_of(k) == 实际下标` 且消除 `O(M * V)` 扫描 | `D-03` | `M-02` 通过白盒步数断言（5,000 节点连续查询 `0` 次重标、同批 `M=500` 节点切换总重标步数 `<= 2 * V`）+ 随机交错全状态等价对账单测验证。若任意组合出现缓存漂移或局部失败回滚不一致，立即修正缓存失效点并在 `M-02` 闭合 | `M-02` | 已退休（Cycle 2：`4ba2a75` 干净克隆三后端 `95/95` 全绿） |
| **R-03** | 升级 `.github/workflows/ci.yml` 至 `@delta` `7a803b7` 并经 `PR+CI` 合并至 `main` 时，远端 GitHub Actions `ubuntu-latest` + `macos-latest` 双平台矩阵（含固定 MoonBit 版本 `1.0.0-rc2+ca74ebe6d` 与 Node 22）及本地 `origin/main` 干净克隆是否 100% 全绿无冲突 | `D-01`、`D-06` | `d0` 已验证远端存在提交 `7a803b7`；`M-03` 合并最新 `origin/main`、创建 PR、`gh pr checks --watch` 实测双平台全绿后合入，并由验收者在 `origin/main` 干净克隆独立复验。若双平台任一失败，按远端日志定位修复后重跑 PR CI | `M-03` | 已退休（Cycle 3：PR #5 双平台 CI 全绿合入 `origin/main` `92bf990`，干净克隆三后端 `95/95` 全绿） |

## 5. 验收契约

### 契约 `C-01`（对应核心目标 1：`[P2-5]` 与 `[P1-1]`）

- **类型**：A 类（外部可执行门禁与确定性单测）
- **适用条件与范围**：`.github/workflows/ci.yml`、`moon.mod`、`src/undo/`、`src/reconcile/`
- **人口的权威来源**：
  1. 配置文件全集：`{.github/workflows/ci.yml, moon.mod}`
  2. 绑定 `@delta.OwnerScope` 的公开状态机类型全集（派生自 `src/**/pkg.generated.mbti` 中接受 `@core.OwnerScope` 构造的类型）：`{UndoStack, KeyedReconciler, TreeProjection}` 及其全部公开命令式写入/回放/变更方法（共 16 个方法：`UndoStack::{push, undo, redo, break_coalescing, clear}`、`KeyedReconciler::{apply_patches, resync}`、`TreeProjection::{set_expanded, expand, collapse, toggle, apply_expanded_patches, insert_subtree, insert_subtree_with_accessor, remove_subtree, update_data}`）。
- **信任基**：MoonBit 1.0 工具链（`moon fmt`/`moon info`/`moon check --deny-warn`/`moon test`）、Node.js 运行时、只读上游 `@delta` 提交 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e` 文档化的 `mark_subtree_disposing_raw` 与 `ScopedAction::is_alive()` 语义。
- **未知即失败**：任何接受 `@core.OwnerScope` 的公开可变入口未覆盖 `DISPOSING` 拦截检查或三后端任一用例失败/编译警告即判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：
  - 静态断言：`.github/workflows/ci.yml` 默认 `ref` 精确等于 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`；`moon.mod` `description` 不含 `TableModel`/`FormModel` 且涵盖五大包。
  - 动态先红后绿对照：新增三类组件的跨兄弟 `DISPOSING` 回归单测（父作用域下先建目标实例、后建兄弟作用域并在兄弟 `on_cleanup` 中调用上述全部命令式写入/回放/变更方法，触发父作用域 `dispose()`）；未接入 `ScopedAction` 前确认存在幽灵写入/副作用失败，接入后在 `native`/`js`/`wasm-gc` 三后端全部拦截且最终 `is_clean()` 与 `rt.diagnostics().is_clean()` 均为 `true`。
- **命令清单与预期结果**：
  1. `bash scripts/ci.sh` -> 退出码 `0`，三后端 `0` 失败、`0` 警告、`.mbti` 零漂移、`.deps/delta` 零污染。
  2. `grep -F "7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e" .github/workflows/ci.yml` 命中且 `grep -E "TableModel|FormModel" moon.mod` 无输出。
- **立项真实切片运行**（`evidence/d0/baseline-ci.txt`、`evidence/d0/baseline-slice-counts.txt`、`evidence/d0/audit-baseline-probes.txt`）：
  - 基线全量 CI：`86/86` 通过（`native`/`js`/`wasm-gc`），`real 0.78s`（热缓存）；`src/undo` `10/10` (`0.03s`)，`src/reconcile` `21/21` (`0.08s`)；基线审计核查：`P2-5` 2 项未改、`P1-1` 3 类组件 `0/3` 接入哨兵（未知 `0`）。

### 契约 `C-02`（对应核心目标 2：`[P1-3]`）

- **类型**：A 类（外部可执行复杂度/步数计数断言与全状态对账单测）
- **适用条件与范围**：`src/reconcile/tree_projection.mbt` 及其黑盒/白盒测试
- **人口的权威来源**：`TreeProjection` 全部会改变 `visible_keys` 拓扑的入口全集（派生自 `src/reconcile/pkg.generated.mbti`）：`{try_new, try_new_with_accessor, set_expanded, expand, collapse, toggle, apply_expanded_patches, insert_subtree, insert_subtree_with_accessor, remove_subtree, dispose}` 及查询入口 `visible_index_of`。
- **信任基**：MoonBit 1.0 三后端确定性执行、`TreeProjection` 包内白盒步数计数器 `index_relabel_steps`（由验收者核对计数点确实位于每次重标循环体内）。
- **未知即失败**：任一拓扑操作后存在 `visible_index_of(k) != 实际 visible_keys 下标`、无拓扑变动连续查询触发非零重标、同批 `M` 节点切换触发 `> 2 * V` 重标步数，或任一后端测试失败即判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：
  - 白盒复杂度断言：在 `>= 5,000` 可见节点的展开树上，先完成一次同步后连续执行 `5,000` 次 `visible_index_of(k)`，断言 `index_relabel_steps` 增量为 `0` 且每个返回值精确等于下标；同批次通过 `apply_expanded_patches` 切换 `M >= 200` 个节点（含互不相交子树与嵌套祖先-后代混合），断言批内总重标步数 `<= 2 * V`（严格消除 `O(M * V)`）且最终 `visible_keys`、`target`、`visible_entries` 与从根 DFS 重算的参考结果 100% 一致。
  - 全拓扑随机交错对账：固定确定性种子回放交错 `expand`/`collapse`/`toggle`/`apply_expanded_patches`/`insert_subtree`/`remove_subtree`/`update_data`，每步断言全部可见节点 `visible_index_of(k)` 精确一致且全部隐藏/不存在键返回 `None`。
- **命令清单与预期结果**：
  1. `moon test --target native ./src/reconcile`、`--target js`、`--target wasm-gc` -> 全部通过（退出码 `0`）。
  2. `bash scripts/ci.sh` -> 退出码 `0`。
- **立项真实切片运行**（`evidence/d0/baseline-slice-counts.txt`、`evidence/d0/audit-baseline-probes.txt`）：
  - 基线 `./src/reconcile`：`21/21` 通过（`0.08s`）；基线 `visible_index_of` 为线性扫描（`0/1` 缓存化，未知 `0`）。

### 契约 `C-03`（对应核心目标 3：`[P2-1]`、`[P2-3]`、`[P2-2]` 与 `PR+CI` 合入 `main`）

- **类型**：A 类（边界对照单测、双包等价矩阵单测、文档核查、本地/远端双平台 CI 与干净克隆复验）
- **适用条件与范围**：`src/fenwick/`、`src/reconcile/reorder.mbt`、`src/utf16/grapheme.mbt`、`src/headless_test.mbt`、GitHub PR+CI、`origin/main` 干净克隆。
- **人口的权威来源**：
  1. `FenwickHeights::visible_range` 非有限与边界输入类全集：`{NaN, -Infinity, <0, -0.0, 0.0, 有限中间值, total, >total, +Infinity}` × `{正总高表, 全零表}` × `{overscan=0, overscan>0, 负/极大 overscan}`。
  2. `@delta.ReorderInfo` 全部 4 种内部表示与退化变体全集：`{PERM, SWAP, REPOSITION, EXPLICIT}` × `{合法, 负长度, 负 moved_count, 越界 affected_range, 越界退化同位 swap/reposition 如 (99,99,1) on len=3, 越界 limit=0, 负 limit, 块越界, 重叠 swap, 非封闭/重复 moves}`，在 `@fenwick::validate_reorder_info` 与 `@reconcile::validate_reorder_info` 两端逐一比对。
  3. `src/utf16/grapheme.mbt` 全部公开函数文档注释全集：`{is_grapheme_boundary, snap_grapheme_down, snap_grapheme_up, prev_grapheme_offset, next_grapheme_offset, grapheme_count}`。
  4. 远端 CI 矩阵全集：`{ubuntu-latest, macos-latest}` × `{native, js, wasm-gc}`。
- **信任基**：MoonBit 1.0 三后端工具链、GitHub Actions 官方运行环境、只读上游 `@delta` `7a803b7`。
- **未知即失败**：任一输入在 `@fenwick::validate_reorder_info` 与 `@reconcile::validate_reorder_info` 判定结果不一致、`visible_range(+Infinity, ...)` 误回头部、文档漏写 `GB9a`/`GB9b`/`GB9c` 排除说明、白名单外文件被修改、`.mbti` 有漂移、或任一本地/远端/干净克隆 CI 检查失败即判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：
  - `src/fenwick/fenwick_test.mbt` 边界单测 + `naive_visible_range` 对照（修复前 `+Infinity` 断言失败，修复后通过）。
  - `src/headless_test.mbt` 跨包 `validate_reorder_info` 等价矩阵（修复前 `from_swap(99, 99, 1)` on `len=3` 等条目两包结果不等失败，修复后全部一致通过）。
  - 静态核查 `src/utf16/grapheme.mbt` 注释含覆盖规则与 `GB9a`/`GB9b`/`GB9c` 排除声明。
  - `gh pr checks headless-v1-hardening --watch` 双平台全绿后 `gh pr merge headless-v1-hardening --merge`，并在独立临时干净克隆目录执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta-scoped-rc bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿。
- **命令清单与预期结果**：
  1. `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` -> 退出码 `0`。
  2. `bash scripts/ci.sh` -> 退出码 `0`。
  3. `gh pr checks headless-v1-hardening --watch` -> `ubuntu-latest` 与 `macos-latest` 全部 `pass`。
  4. 独立干净克隆 `origin/main` 上 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta-scoped-rc bash scripts/ensure-deps.sh && bash scripts/ci.sh` -> 退出码 `0`。
- **立项真实切片运行**（`evidence/d0/baseline-slice-counts.txt`、`evidence/d0/audit-baseline-probes.txt`）：
  - 基线 `./src/fenwick` `18/18` (`0.04s`)、`./src/utf16` `10/10` (`0.03s`)、`./src` `5/5` (`0.05s`)；基线存在 `P2-1`/`P2-3`/`P2-2` 3 处待修复项（未知 `0`）。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量与估算圈数 | 可观察结果与验收命令 |
|---|---|---|---|---|---|---|
| **M-01**（竖切片：`[P2-5]` 配置升级 + `[P1-1]` `ScopedAction` `DISPOSING` 活性加固） | `已完成` | 无 | `REQ-01`、`REQ-02`、`REQ-07`（局部） | `R-01` | `remaining-milestones(down)`，估算 `1` 圈（1 步 `M-01-S1`） | `.github/workflows/ci.yml` 锁定 `@delta` `7a803b7`、`moon.mod` 描述清理；`UndoStack`、`KeyedReconciler`、`TreeProjection` 接入 `@delta.ScopedAction` 哨兵并在三后端通过跨兄弟 `DISPOSING` 对抗回归 + 既有 200 轮零泄漏测试；`bash scripts/ci.sh` 全绿，检查点推送到 `origin headless-v1-hardening`。量反映不了的完成条件：三类组件全部 16 个公开变更入口均被 `is_active()`/`is_parent_active()` 覆盖且零 Perceus 引用泄漏。 |
| **M-02**（`[P1-3]` `TreeProjection` 索引缓存加速 + `[P2-1]`、`[P2-3]`、`[P2-2]` 一致性与文档收口） | `已完成` | `M-01` | `REQ-03`、`REQ-04`、`REQ-05`、`REQ-06`、`REQ-07` | `R-02` | `remaining-milestones(down)`，估算 `1` 圈（1 步 `M-02-S1`） | `TreeProjection` 完成 `visible_index` + `dirty_index_from` 缓存及 `apply_expanded_patches` 单趟偏移定位并过 5,000+ 节点白盒步数与随机拓扑对账测试；`FenwickHeights::visible_range(+Infinity, ...)` 修复并过对照测试；双包 `validate_reorder_info` 完全对齐并过根包跨子包等价矩阵测试；`src/utf16/grapheme.mbt` UAX #29 注释精确化；`bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 三后端全绿，检查点推送到 `origin headless-v1-hardening`。量反映不了的完成条件：白盒计数器确实计入每次索引重标循环体、无白名单外文件改动。 |
| **M-03**（合入 `main`：`PR+CI` 双平台全绿合入与 `origin/main` 干净克隆终验） | `已完成` | `M-02` | `REQ-07`、`REQ-08` | `R-03` | `remaining-milestones(down)`，估算 `1` 圈（1 步 `M-03-S1`） | 在 `headless-v1-hardening` 分支执行 `git fetch origin && git merge --no-edit origin/main`、`bash scripts/ci.sh` 全绿、`git push -u origin headless-v1-hardening`、`gh pr create --base main --head headless-v1-hardening --fill`、轮询 `gh pr checks` 并 `--watch` 双平台（`ubuntu-latest` + `macos-latest`）全绿后 `gh pr merge headless-v1-hardening --merge`；验收者在 `origin/main` 独立干净克隆上运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta-scoped-rc bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿并通过全仓终态核验。量反映不了的完成条件：PR 合入提交为纯产品改动且未污染 `.deps/delta` 或仓外文件。 |

**初始步划分**（按「步的大小」，每步 1 次工作者会话可完整闭环并提交检查点）：
- `M-01-S1`：执行 `M-01` 全部内容（`[P2-5]` + `[P1-1]` 实现与回归测试、`bash scripts/update-mbti.sh`、`bash scripts/ci.sh`、提交检查点并推送 `origin headless-v1-hardening`）。
- `M-02-S1`：执行 `M-02` 全部内容（`[P1-3]` + `[P2-1]` + `[P2-3]` + `[P2-2]` 实现与回归测试、`bash scripts/update-mbti.sh`、`bash scripts/ci.sh`、提交检查点并推送 `origin headless-v1-hardening`）。
- `M-03-S1`：执行 `M-03` 全部内容（合并 `origin/main`、`bash scripts/ci.sh`、推送、创建并监控 `PR+CI` 全绿、`gh pr merge --merge` 合入 `main`）。

## 7. 估算与硬预算

- **预计总圈数 `C = 3`**（`M-01` 1 圈 + `M-02` 1 圈 + `M-03` 1 圈；下一次核对点：Cycle 1 验收结束后）。
- **单位成本依据**（引用本项目上一任务 `Q-05` `docs/headless-facade-and-acceptance/retro.md` 终态实测值）：
  - 工作者单步墙钟：`3.3 分钟/步`（实测 3 步均值：`4m / 4m / 2m`）
  - 验收者单圈墙钟：`2.0 分钟/圈`（实测 3 圈均值：`2m / 2m / 2m`；独立干净克隆冷启动 `bash scripts/ci.sh` 实测 `~4.0s`）
  - 独立评审单次墙钟：`2.0–3.0 分钟/次`（本任务本地 `bash scripts/ci.sh` 基线热缓存 `0.78s`、冷构建 `5.24s`）
  - 预计总活动墙钟：约 `18–22 分钟`（3 步工作者 ~`10m` + 3 圈验收 ~`6m` + 1 次立项评审 ~`2m` + 主 agent 编排 ~`3m`）。
- **硬预算**（来自 Task「价值判断」）：
  - 付费验证上限：**`0 美元`**（当前已用量：`0 美元`；全过程仅使用本地计算与 GitHub Actions 免费仓库 CI，严禁产生任何付费调用）。
  - 圈数与墙钟无用户硬上限（`C = 3` 仅作进度参照）。
