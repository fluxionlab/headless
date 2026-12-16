# 验收记录：headless-keyed-reconcile

## 未闭合缺陷

（暂无阻塞性实现缺陷。圈 1 在提交 `ae21227` / `d39f63d` 的干净克隆上独立复验通过：`bash scripts/ci.sh` 三后端 7/7 全部通过、0 警告、`.mbti` 零漂移、`.deps/delta` 零污染，变更边界严格限定在 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`。）

### 非阻塞对抗性审查记录（供 `M-01.2` 与下次评审参考）

1. **进度量校准**：工作者自报 `m01_checks_passed = 5`，验收者按契约 `C-01` 逐条核定为 **`4/7`**（完整通过 ①、③、④、⑦；第 ② 组尚缺「同批 `Clear`/`ReplaceAll` 复活同 key」与「先插新槽再删旧槽同 key 保活」用例，将在 `M-01.2` 补齐）。
2. **`DISPOSING` 期间无新增 key 的直接 `apply_patches` 边界**：通过 `source.on_change` 真实订阅通道时，`@delta` 的子树 `pre_disarm` 保证 `DISPOSING` 期间不会派发回调；当调用方在 sibling `on_cleanup` 期间直接调用 `rec.apply_patches` 且包含新增 key 时，Phase 2 的 `try_create_child_scope` 正确拦截并零 Arena 分配；但当直接调用不包含新增 key（如仅 `SetAt`/`Reorder`/`Clear`）时，因 `@delta` 未公开 `is_scope_active` 且 `is_alive()` 在 `DISPOSING` 期间仍为 `true`，不会返回 `Err(ParentScopeDisposed)`（不产生任何 Arena 分配，不违反 `R-05`「拒绝分配」底线，亦不阻塞 `M-01.1`）。建议 `M-01.2` 在 `DISPOSING` 专项测试中显式覆盖经 `source` 真实订阅通道及 `QueueScheduler` 的 `DISPOSING` 静默拦截行为。

## 根因与范围

（暂无实现缺陷卡片。）

## 下一步要达成的结果

- **归属**：`M-01` · 步 `M-01.2`（`KeyedReconciler[T, K]` 高阶对抗验证、随机参考模型对照与 `M-01` 收口）
- **输入范围与适用条件**：
  - 仅在 `src/reconcile/`（包 `fluxionlab/headless/reconcile`，仅依赖 `fluxionlab/delta` 与 MoonBit 标准库）与 `docs/headless-keyed-reconcile/` 内新增/修改文件；严禁修改 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包及只读上游 `.deps/delta`。
  - 覆盖契约 `C-01` 全部 7 组检查与风险 `R-02`、`R-03(KeyedReconciler)`，并准备将 `M-01` 标为 `待审`。
- **必须成立的不变量与判定标准**：
  1. **批末延迟销毁全场景（补齐 `C-01` ②）**：同批次内 `Clear` 后插回同 key、`ReplaceAll` 后复合补丁保留同 key、以及先插新槽再删旧槽同 key 均 100% 保活既有 `ScopeId` 与 `generation`（零 unmount+remount），同步更新至最终值与索引，仅对最终净移除 key 精确执行一次 `scope.dispose()`。
  2. **调度器与 `DISPOSING` 真实链路（补强 `C-01` ④）**：使用 `@delta.QueueScheduler` 订阅源 `RxList` 时，多批次变更在 `flush()` 时正确对账；当父/祖父作用域进入 `DISPOSING` 后，经源 `RxList` 订阅（含 `QueueScheduler` 延迟 flush）触发的 `Splice`/`SetAt`/`Reorder`/`Clear` 均不触发任何挂载、更新、移动或卸载副作用，且零 Arena 分配。
  3. **大列表严格局部增量复杂度（补齐 `C-01` ⑤）**：在 `10,000` 项列表规模下，单条尾插、单点 `SetAt`、局部 `Swap`、以及局部小范围 `Splice` 触发的 `mount`/`on_update`/`on_move`/`on_unmount` 回调总次数严格与 `|Δ|` 成常数比（如单点尾插或 `SetAt` 回调次数为 `1`，双项 `Swap` 移动回调次数为 `2`，严禁出现 `O(N)` 回调放大）。
  4. **确定性随机交错与独立朴素参考模型 100% 一致（补齐 `C-01` ⑥，退休 `R-02`）**：以固定确定性种子运行 `500+` 个复合批次（混合全部 5 类 `ListPatch`、全部 4 类 `ReorderKind`、同批删插保活、先插后删、`Clear`/`ReplaceAll` 复活以及故意注入的重复 key / 越界 / 非双射非法补丁与 `resync()` 恢复），每批次后断言 `KeyedReconciler` 的 `keys()`、每项 `item`/`index` 原子值、所有存活 key 的 `ScopeId` 与 `generation` 不变性、以及错误批次的完全零破坏回滚，与独立朴素参考模型 100% 一致。
  5. **Perceus RC 闭包环清零与多轮压测（补强 `C-01` ⑦，退休 `R-03(KeyedReconciler)`）**：构造回调闭包捕获外部可变状态与相互引用句柄，在显式 `dispose()` 与父作用域级联销毁两条路径及 `200` 轮反复创建/变更/销毁压测后，均满足 `reconciler.diagnostics().is_clean() && rt.diagnostics().is_clean()`。
- **完成条件**：
  1. 契约 `C-01` 全部 `7/7` 检查组在 `src/reconcile/` 落地，且 `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端退出 `0`（零警告、`.mbti` 零漂移、`.deps/delta` 零污染），输出保存至 `docs/headless-keyed-reconcile/evidence/cycle-2/`。
  2. `git diff --name-only origin/main...HEAD` 仅包含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`。
  3. 提交检查点，将 `M-01` 状态在设计文档里程碑表中标为 `待审`，并在本文末尾「工作者提案」写明 `m01_checks_passed = 7` 及 `R-02`、`R-03(KeyedReconciler)` 消除证据。
- **下一圈可二元判定的预期（供验收者核对）**：
  1. 在最后提交的干净克隆上执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 对三后端全部退出 `0`，契约 `C-01` 全部 `7/7` 检查组获独立确认通过，`R-02` 可退休、`R-03(KeyedReconciler)` 可确认满足、`M-01` 可标为 `已完成`。
  2. `git diff --name-only origin/main...HEAD` 严格仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`，零越界修改。
- **预计投入**：工作者墙钟 `3–8 分钟`，验收者墙钟 `2–4 分钟`。

## 门禁

- **当前应红 / 待补**：`C-01` 检查组 ②（`Clear`/`ReplaceAll` 复活与先插后删保活）、⑤（`10,000` 项 `O(|Δ|)` 回调计数）、⑥（`500+` 批确定性随机参考模型对照）尚未覆盖（当前 `m01_checks_passed = 4/7`）。
- **完成应绿**：
  - `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`（格式、`.mbti` 零漂移、三后端 `--deny-warn` 检查与全量测试、`.deps/delta` 零污染）
  - `git diff --name-only origin/main...HEAD` 仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`
- **不得退化**：根包 `src/` 既有测试与 `M-01.1` 全部 6 组 `KeyedReconciler` 单测保持 100% 通过；`.deps/delta` 保持零污染。

## 工作者提案

- **检查点提交**：代码提交 `af1877c5b8803ea46cb80f3bd95634dbd0772460`（`test(reconcile): add M-01.2 adversarial, O(|delta|), random model, and Perceus tests`），文档与证据随同本提案提交并推送至 `origin headless-keyed-reconcile`。
- **本步做了什么**：
  1. 在 `src/reconcile/keyed_reconciler_adversarial_test.mbt` 新增 5 组覆盖契约 `C-01` 全部剩余检查项与高阶对抗场景的三后端黑盒测试（连同 `M-01.1` 6 组及根包 1 组共 12 项全量测试）：
     - `M-01.2 [G2]`（补齐 `C-01` ②）：覆盖同批次内 `Clear` 后重插复活同 key、`ReplaceAll` 删 key 后同批 `Splice` 复活并 `Swap`、先尾插新槽再删旧槽（insert-before-delete）、先头插新槽再 `SetAt` 旧槽换新 key、以及临时插入重复 key 再删除临时槽零误更新/零误移动；全场景断言 `ScopeId` 与 `generation` 100% 不变、零 unmount+remount、批末对净移除 key 精确执行一次 `scope.dispose()`、`item`/`index` 原子值及 `on_update`/`on_move` 回调一致。
     - `M-01.2 [G4]`（补强 `C-01` ④）：验证 `@delta.QueueScheduler` 延迟合并多波变更并在 `flush()` 时跨波保活 `ScopeId`；验证祖父作用域进入 `DISPOSING` 后（`parent.is_alive() == true` 的 sibling `on_cleanup` 期间），经 `QueueScheduler`（含预入队变更 + sibling cleanup 触发的 `Splice`/`SetAt`/`Reorder`/`Clear` + `flush()`）与同步 `source.on_change` 两条真实订阅通道均 0 挂载/更新/移动/错误副作用、0 Arena 槽位分配，销毁后仅 3 个初始挂载项随级联清理且 `is_clean()` 为真。
     - `M-01.2 [G5]`（补齐 `C-01` ⑤）：在 `10,000` 项列表规模下验证严格 `O(|Δ|)` 回调计数——单条尾插总回调 `1`、单点 `SetAt` 总回调 `1`、等值 `SetAt` 短路 `0`、远距双项 `Swap(100, 9900)` 移动回调 `2`、局部 3 项等长 `Splice` 回调 `3 mount + 3 unmount`、局部 `Reposition(2000, 2003, limit=2)` 移动回调 `5`、尾部删 3 项回调 `3 unmount`、尾部同批删插仅 `1 update` 且保活 `ScopeId`。
     - `M-01.2 [G6 / R-02]`（补齐 `C-01` ⑥，消除 `R-02`）：构造完全独立的朴素数组参考模型 `NaiveRefModel` / `naive_simulate_batch`（不复用 `KeyedReconciler` 任何内部逻辑），以固定确定性种子 `20261216U` 运行 `550` 个复合批次（覆盖全部 5 类 `ListPatch`、全部 4 类 `ReorderKind`、同批删插/先插后删/`Clear`/`ReplaceAll` 复活、`>= 100` 批刻意注入涵盖全部 `UndoOp` 变体的重复 key/越界/非双射非法补丁回滚、以及 `>= 40` 次源 `RxList` 重复 key 拒绝后修复并 `resync()` 恢复），逐批断言 `keys()`、存活 key 的 `ScopeId` 与 `generation`、`item`/`index` 原子值、净移除 key 的精确清理次数及错误批次零破坏回滚 100% 一致。
     - `M-01.2 [G7 / R-03]`（补强 `C-01` ⑦，满足 `R-03(KeyedReconciler)`）：构造直接 Perceus RC 引用环（`rec -> 全部 7 个回调闭包及子作用域 autorun/on_cleanup -> Ref[KeyedReconciler?] -> rec`），验证显式 `rec.dispose()` 与父作用域级联 `owner.dispose()` 两条路径均将 7 个闭包槽位、订阅、作用域与映射清零且 `rec.diagnostics().is_clean() && rt.diagnostics().is_clean()`；运行 `200` 轮反复创建/混合变更/故意错误/交替显式与级联销毁压测，每轮双重 `is_clean()` 全绿。
  2. 对 `src/reconcile/` 运行 `moon fmt`，将设计文档中 `M-01` 里程碑状态由 `开放` 标为 `待审`。
- **实际投入**：工作者墙钟约 `5 分钟`（处于预计 `3–8 分钟` 区间内）。
- **对照预期的完成情况**：
  - 预期 1（三后端 `bash scripts/ci.sh` 全绿、覆盖 `C-01` 全部 `7/7` 检查组、提供 `R-02` 与 `R-03(KeyedReconciler)` 消除证据）：已达成（`native`/`js`/`wasm-gc` 三后端 12/12 全绿、0 警告、`.mbti` 零漂移、`.deps/delta` 零污染；证据：`docs/headless-keyed-reconcile/evidence/cycle-2/m01-2-ci.txt`）。
  - 预期 2（`git diff --name-only origin/main...HEAD` 严格仅含 `src/reconcile/**` 与 `docs/headless-keyed-reconcile/**`）：已达成（零越界修改；证据同上）。
  - 自查与判别力确认：独立参考模型在首次运行时即精准拦截了测试生成器 `mode == 7` 中 `pick_unused_key` 漏排 `dropped` key 导致的真实重复 key，修正后 550 批全部 100% 一致通过。
- **进度量的本步值及来源**：提案 `m01_checks_passed = 7`（`C-01` 检查组 ①②③④⑤⑥⑦ 全部落地并三后端全绿；来源：`docs/headless-keyed-reconcile/evidence/cycle-2/m01-2-ci.txt`），待验收者独立复验确认。
- **风险消除证据**：
  - `R-02`：测试 `M-01.2 [G6 / R-02]` 以确定性种子 `20261216U` 跑通 `550` 批复合随机交错（含全部 5 类 `ListPatch`、4 类 `ReorderKind`、全部 `UndoOp` 回滚路径与 `resync()` 恢复），与独立朴素参考模型逐批 100% 一致，可退休。
  - `R-03(KeyedReconciler)`：测试 `M-01.2 [G7 / R-03]` 构造全部 7 个回调闭包的直接 RC 引用环并完成 200 轮交替显式/级联销毁压测，三后端双重 `is_clean()` 100% 归零（`R-03` 整体待 `M-02` 完成 `TreeProjection` 部分后完全退休）。
- **下一步提案及理由**：提案 `M-01` 验收通过后进入 `M-02` 首步 `M-02.1`（实现 `TreeProjection[T, K]` 全显式栈架构、`FlattenedTreeNode`、`TreeNodeInput`、`try_new_with_accessor`、响应式 `@delta.RxSet[K]` 同步、可见节点独立 `node_scope` 折叠即释与核心三后端单测），按圈计划推进核心目标 2。
- **复评或换量提案**：无需复评；若 `M-01` 验收通过，按圈计划由验收者在切至 `M-02` 时换量为 `m02_checks_passed(up)`。
- **向主 agent 提过的问题及得到的回答**：本步无未决设计歧义，未向主 agent 提问。
