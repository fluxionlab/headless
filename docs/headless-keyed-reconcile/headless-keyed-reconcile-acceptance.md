# 验收记录：headless-keyed-reconcile

## 未闭合缺陷

（暂无；首次立项评审已通过，尚未进入实现圈。）

## 根因与范围

（暂无实现缺陷卡片。）

## 下一步要达成的结果

- **归属**：`M-01` · 步 `M-01.1`（`KeyedReconciler[T, K]` 竖切片与核心对账验证）
- **输入范围与适用条件**：
  - 仅在 `src/reconcile/`（包 `fluxionlab/headless/reconcile`，仅依赖 `fluxionlab/delta` 与 MoonBit 标准库）与 `docs/headless-keyed-reconcile/` 内新增/修改文件；严禁修改 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包及只读上游 `.deps/delta`。
  - 覆盖 `@delta.ListPatch[T]` 全部 5 种变体（`Splice`、`SetAt`、`Reorder`、`ReplaceAll`、`Clear`）、`@delta.ReorderKind` 全部 4 种变体、合法与非法补丁（越界索引、非双射重排、初始化与运行期重复 key），以及已销毁/`DISPOSING` 父作用域。
- **必须成立的不变量与判定标准**：
  1. **接口与包边界**：`src/reconcile/` 按 D-01/D-04/D-05 暴露 `KeyedReconciler[T, K]`、`KeyedMountCtx[T, K]`、`MountedEntry`、`ReconcilerStats`、`RetainedDiagnostics`（含 `is_clean()`）、`ReconcileError[K]` 及 `validate_reorder_info`，顶层项以 `///|` 分隔，索引与计数统一用 `Int32`，通过 `bash scripts/update-mbti.sh` 生成并提交 `src/reconcile/pkg.generated.mbti` 且无漂移。
  2. **批末延迟销毁与保活**：同批次先 `Splice` 删除再重新插入同 key、`Reorder`、`SetAt` 同 key 更新时，既有子 `@delta.OwnerScope` 的 `ScopeId` 与挂载实例 100% 保持不变（不触发 unmount+remount），仅在批次结束确认真正移除的 key 上执行精确一次 `dispose()`。
  3. **原子校验零破坏**：初始化与补丁应用遇到重复业务 key、越界 `Splice`/`SetAt` 或非法 `ReorderInfo` 时原子拒绝并报告结构化 `ReconcileError[K]`，既有映射、存活 `ScopeId` 无损且无半分配子作用域泄漏。
  4. **生命周期与诊断归零**：统一通过 `rt.try_create_child_scope(owner=...)` 挂靠作用域，拒绝已销毁或 `DISPOSING` 父作用域且零 Arena 分配；显式 `dispose()` 与父作用域级联销毁均清零回调闭包、挂载句柄与订阅槽位，销毁后 `reconciler.diagnostics().is_clean() && rt.diagnostics().is_clean()` 为真。
- **完成条件**：
  1. 上述全部核心能力与对应单元测试在 `src/reconcile/` 落地，三后端（`native`、`js`、`wasm-gc`）通过 `bash scripts/ci.sh` 且退出码为 `0`（零警告、`.mbti` 零漂移、`.deps/delta` 零污染）。
  2. `git diff --name-only origin/main...HEAD` 仅包含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`。
  3. 留下至少一个检查点提交，并在本文末尾写入「工作者提案」（说明已通过的 `C-01` 检查组编号与 `m01_checks_passed` 计数，注：本步暂保持 `M-01` 为 `开放`，待 `M-01.2` 补齐高阶对抗与 500+ 批随机参考模型后标 `待审`）。
- **下一圈可二元判定的预期（供验收者核对）**：
  1. `bash scripts/ci.sh` 在干净检出上对 `native`/`js`/`wasm-gc` 三后端全部退出 `0`，且 `src/reconcile/` 新增单测覆盖 5 类 `ListPatch`、同批删插保活 `ScopeId`、重复 key 原子拒绝、非法补丁拒绝、父作用域销毁拒绝与双 `is_clean()`（`m01_checks_passed >= 4`）。
  2. `git diff --name-only origin/main...HEAD` 严格不越界（零改动 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包与 `.deps/delta`）。
- **预计投入**：工作者墙钟 `3–8 分钟`，验收者墙钟 `2–4 分钟`。

## 门禁

- **当前应红 / 待建**：`src/reconcile/` 尚未建立（`m01_checks_passed = 0/7`）。
- **完成应绿**：
  - `bash scripts/ci.sh`（格式、`.mbti` 零漂移、三后端 `--deny-warn` 检查与全量测试、`.deps/delta` 零污染）
  - `git diff --name-only origin/main...HEAD` 仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`
- **不得退化**：根包 `src/` 既有测试保持 100% 通过且零改动；`.deps/delta` 保持零污染。

## 工作者提案

- **检查点提交**：`d39f63de4cc502b62bde75c2fe941b5c89009a3a`（`feat(reconcile): implement KeyedReconciler core and M-01.1 tests`）
- **本步做了什么**：
  1. 新建隔离包 `src/reconcile/`（`src/reconcile/moon.pkg`，仅依赖 `fluxionlab/delta`），零改动根包、其它子包与只读上游 `.deps/delta`。
  2. 实现核心公开类型与自包含校验（`src/reconcile/types.mbt`、`src/reconcile/reorder.mbt`）：`ReconcileError[K]`、`RetainedDiagnostics`（含 `is_clean()`）、`MountedEntry`、`ReconcilerStats`、`KeyedMountCtx[T, K]`、`validate_reorder_info`（覆盖全部 4 类 `ReorderKind`，canonical `Reposition`/`Swap` 为 `O(1)`，显式 `moves` 稀疏时走 `Map` 保持 `O(|moves|)`，并提供代数逆 `invert_reorder_info` 支持 `O(|moved|)` 回滚）。
  3. 实现 `KeyedReconciler[T, K]` 完整三阶段增量原子批处理引擎（`src/reconcile/keyed_reconciler.mbt`）：
     - Phase 1 可逆干跑 + `slot_epoch` 槽位写代数追踪（精确规避评审账本 `N-02` 的临时重复插槽误覆写存活项问题）+ `dirty_indices ∪ [dirty_from, final_len)` 局部脏槽集合（基于 `ReorderInfo::for_each_moved_dest`，避免尾插/`SetAt`/局部 `Swap` 退化 `O(N)`）；
     - Phase 2 通过 `rt.try_create_child_scope(owner=...)` 原子分配子作用域（按 `N-01` 拒绝已销毁与 `DISPOSING` 父作用域且零 Arena 分配，半途失败即时回滚）；
     - Phase 3 在单次 `rt.batch` 内按 `mount -> on_update -> on_move -> batch-end dispose` 顺序提交，仅对确认真正移除的 key 精确执行一次 `scope.dispose()`；
     - 显式 `dispose()` 与父作用域级联销毁双路径均先行置空全部闭包槽位与容器（切断 Perceus RC 引用环），并暴露 `resync()` 供源列表修复后无损重对齐。
  4. 编写 6 组黑盒单元测试（`src/reconcile/keyed_reconciler_test.mbt`），运行 `bash scripts/update-mbti.sh` 同步生成 `src/reconcile/pkg.generated.mbti`，运行 `bash scripts/ci.sh` 在 `native`/`js`/`wasm-gc` 三后端全部 7/7 通过（证据：`docs/headless-keyed-reconcile/evidence/cycle-1/m01-1-ci.txt`）。
- **实际投入**：活动墙钟约 6 分钟（符合预计 3–8 分钟）；费用 0 美元。
- **对照预期的完成情况**：
  - 预期 1（三后端 `bash scripts/ci.sh` 退出 0，覆盖 5 类 `ListPatch`、同批删插保活 `ScopeId`、重复 key 原子拒绝、非法补丁拒绝、父作用域销毁/`DISPOSING` 拒绝与双 `is_clean()`，`m01_checks_passed >= 4`）：已达成（三后端 7/7 测试全绿、0 警告、`.mbti` 零漂移、`.deps/delta` 零污染）。
  - 预期 2（`git diff --name-only origin/main...HEAD` 严格仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`）：已达成。
  - 自查：已验证 `N-01`（已销毁与 `DISPOSING` 父/祖父作用域晚到 `try_new` 及 `apply_patches` 零 Arena 分配）、`N-02`（同批先插临时重复槽再 `SetAt` 改写不误触原存活槽 `item_atom`）、`N-04`（经 `patch_channel().emit_batch(...)` 注入非法补丁原子拒绝后 `resync()` 恢复），以及 `mount` 内部 `autorun` 批内无毛刺与卸载自动清理。
- **进度量的本步值及来源**：
  - `m01_checks_passed = 5`（共 7 组，来源：`docs/headless-keyed-reconcile/evidence/cycle-1/m01-1-ci.txt` 与 `src/reconcile/keyed_reconciler_test.mbt`）：
    - 已通过：①（5 类 `ListPatch` + 4 类 `ReorderKind`）、②（核心批末延迟销毁、同批删插保活 `ScopeId`、双 `SetAt` 互换、`N-02` 复合批与 `autorun`）、③（初始化与运行期重复 key、非法 `Splice`/`SetAt`/`ReorderInfo` 原子回滚与 `resync()`）、④（已销毁与 `DISPOSING` 父/祖父作用域拒绝且零 Arena 分配）、⑦（显式与级联双销毁路径闭包归零与双 `is_clean()`）。
    - 待 `M-01.2` 补全：⑤（10,000 项局部操作 `O(|Δ|)` 回调计数断言）、⑥（500+ 批确定性种子随机交错与朴素参考模型 100% 一致），并在 `M-01.2` 进一步补强 ②（`Clear`/`ReplaceAll` 同批复活、先插后删保活）、`QueueScheduler` 批处理、Perceus 闭包捕获环清零与 200 轮挂载销毁压测。
  - 里程碑 `M-01` 保持 `开放`（未标 `待审`）。
- **下一步提案及理由**：建议验收通过后进入 `M-01.2`，补齐 `C-01` 剩余检查组 ⑤、⑥ 与高阶对抗/压测，退休 `R-02` 与 `R-03(KeyedReconciler)`，将 `M-01` 推至 `待审`。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无（设计文档、验收记录与评审账本 `N-01..N-04` 已完整覆盖本步全部规则，无未决歧义）。
