```text
status: 已完成
design-round: 0/3
cycle: 4/4
current-milestone: M-03
milestones: 3/3
risks: 3/3
progress: remaining-milestones(down): 3, 2, 1, 0
reentries: 0
next-step: 无（已完成）
```

# 设计文档：根包统一同构门面、实战示例与全仓验收收口（`headless-facade-and-acceptance`）

## 1. 背景与基线

- **任务来源与分支**：队列 `docs/headless/headless.md` 的最终收口项 `Q-05`，在主仓库根 `/Users/draco/Work/fluxionlab/headless/main`（`main` 分支）执行。前置任务 `Q-01`（`src/fenwick/`）、`Q-02`（`src/reconcile/`）、`Q-03`（`src/utf16/`、`src/undo/`）与 `Q-04`（`src/overlay/`）均已验收并合入 `main`。
- **基线 Git 与工作树**（证据：`evidence/d0/baseline-ci.txt`）：
  - `HEAD == origin/main == 74e3cb8183a68f2124080c15575b6153c5c9511d`（分支 `main`）；任务目录生成前工作树完全干净。
  - `.deps/delta` 指向只读上游 `/Users/draco/Work/fluxionlab/delta`，commit `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`（与 `.github/workflows/ci.yml` 锁定 commit 一致），工作树干净。
  - 工具链：`moon 0.1.20261207`、`moonc v1.0.0-rc2+ca74ebe6d`（与 `.github/workflows/ci.yml` 锁定版本完全一致）。
- **基线门禁结果**（证据：`evidence/d0/baseline-ci.txt`）：
  - `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端全部零警告通过，**82/82** 测试全绿（冷启动 `3.32s`，增量热运行 `0.60s`）。
- **五大子包公开符号普查**（证据：`evidence/d0/symbol-audit.txt`）：
  - `@fenwick`：2 类型（`FenwickHeights`、`SpanMaxTree`）+ 3 函数（`compute_anchor_scroll_adjustment`、`sanitize_size`、`validate_reorder_info`）。
  - `@reconcile`：11 类型（`FlattenedTreeNode`、`KeyedMountCtx`、`KeyedReconciler`、`MountedEntry`、`ReconcileError`、`ReconcilerStats`、`RetainedDiagnostics`、`TreeNodeInput`、`TreeNodeSnapshot`、`TreeProjection`、`TreeProjectionStats`）+ 1 函数（`validate_reorder_info`）。
  - `@utf16`：0 类型 + 21 函数（`clamp_offset`、`grapheme_count`、`is_grapheme_boundary`、`is_high_surrogate`、`is_low_surrogate`、`is_valid_offset`、`line_end_offset`、`line_start_offset`、`next_code_point_offset`、`next_grapheme_offset`、`next_word_offset`、`prev_code_point_offset`、`prev_grapheme_offset`、`prev_word_offset`、`saturating_range_end`、`slice_utf16`、`snap_grapheme_down`、`snap_grapheme_up`、`snap_offset_down`、`snap_offset_up`、`utf16_len`）。
  - `@undo`：2 类型（`UndoDiagnostics`、`UndoStack`）+ 0 函数。
  - `@overlay`：6 类型（`FlipAxisPolicy`、`OverlayEdges`、`OverlayLayoutResult`、`OverlayPlacement`、`OverlayRect`、`OverlaySize`）+ 4 函数（`compute_overlay_layout`、`compute_overlay_layout_for_point`、`sanitize_finite`、`sanitize_non_negative`）。
  - 合计 **49** 个不重复公开符号（21 类型 + 28 函数），仅存在 **1 处同名冲突**：`validate_reorder_info` 同时存在于 `@fenwick` 与 `@reconcile`。
- **远端 CI 环境基线**（证据：`evidence/d0/env-and-ci-check.txt`）：
  - `gh auth status` 已认证；`main` 分支最近 3 次 CI 均 `success`（最新 `run 49733925811`，双平台 `ubuntu-latest` + `macos-latest`，约 `44–54s`）；本地 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta` 存在且含 `moon.mod`。

## 2. 目标与完成定义

| Task 目标 / 要求 | 对应契约 | 对应里程碑 | 确立方式 | 取舍情况 |
|---|---|---|---|---|
| 核心目标 1（根包统一同构门面与文档同步） | `C-01` | `M-01`、`M-02` | `bash scripts/update-mbti.sh` + `src/pkg.generated.mbti` 符号校验 + `bash scripts/ci.sh`（含 `README.mbt.md` doctests）+ 边界与无 FFI 静态检查 | 无取舍 |
| 核心目标 2（跨子包综合集成演练与 200 轮长稳零泄漏回归） | `C-02` | `M-02` | `src/headless_test.mbt` 三后端 `moon test` 全量执行通过（`100,000` 项集成 + `200` 轮逐轮诊断归零） | 无取舍 |
| 核心目标 3（本地、干净克隆与远端双平台 CI 全绿收口） | `C-03` | `M-03` | 本地 `ci.sh` + 独立干净克隆 `ci.sh` + `git rev-parse HEAD == origin/main` + `gh run watch "$RUN_ID" --exit-status` 双平台全绿 | 无取舍 |
| `REQ-01`（`src/moon.pkg` 单向无环导入、零 FFI） | `C-01` | `M-01` | `src/moon.pkg` 仅导入五大内部子包及测试态 `@delta`，静态检查无禁止依赖与 `extern` | 无取舍 |
| `REQ-02`（`src/headless.mbt` 重导出与 `.mbti` 零漂移） | `C-01` | `M-01` | `pub using` 重导出全部 49 个不重复公开符号并保留 `version()`，`ci.sh` `[2/6]` `.mbti` 零漂移 | 无取舍 |
| `REQ-03`（`README.mbt.md` 三后端可执行组合示例） | `C-01` | `M-01` | `moon check --deny-warn` & `moon test` 在三后端通过 `README.mbt.md` 全部 `mbt check` 用例 | 无取舍 |
| `REQ-04`（`docs/agent-project-profile.md` 同步落地状态） | `C-01` | `M-02` | 核对五大子包与根门面落地状态、调研入口、测试环境准确且不含流程协议内容 | 无取舍 |
| `REQ-05`（`100,000` 项虚拟列表 + 树 + UTF-16/撤销 + 浮层联合演练） | `C-02` | `M-02` | 黑盒 `@headless` 集成用例在 `native`/`js`/`wasm-gc` 全绿 | 无取舍 |
| `REQ-06`（连续 `200` 轮挂载/操作/销毁零泄漏回归） | `C-02` | `M-02` | 确定性种子 `200` 轮逐轮断言 `reconciler`/`tree`/`undo`/`rt` 四层 `is_clean()` 全真 | 无取舍 |
| `REQ-07`（边界纪律与 `.deps/delta` 零污染） | `C-01`、`C-03` | `M-01..M-03` | `git diff --name-only 74e3cb8183a68f2124080c15575b6153c5c9511d..HEAD` 白名单校验 + `ci.sh` | 无取舍 |
| `REQ-08`（推 `origin main` + 干净克隆 + `gh run watch` 双平台全绿） | `C-03` | `M-03` | 独立验收者在干净克隆与远端 `gh run view` 核验 `headSha == HEAD_SHA` 与双平台 `success` | 无取舍 |

**完成定义**：契约 `C-01`、`C-02`、`C-03` 全部通过，风险 `R-01..R-03` 全部退休，里程碑 `M-01..M-03` 全部达到 `已完成`。

## 3. 决定登记

- **`D-01`（`src/moon.pkg` 单向依赖布局）**
  - **结论**：`src/moon.pkg` 主 `import` 块仅引入本仓五个内部子包（`"fluxionlab/headless/fenwick"`、`"fluxionlab/headless/reconcile"`、`"fluxionlab/headless/utf16"`、`"fluxionlab/headless/undo"`、`"fluxionlab/headless/overlay"`）；保留 `"fluxionlab/delta"` 在 `import { ... } for "test"` 中，供 `src/headless_test.mbt` 与 `README.mbt.md` doctests 使用。
  - **理由**：与上游 `.deps/delta/src/moon.pkg` 的根门面组织一致；`src/headless.mbt` 仅做 `pub using` 重导出与 `version()` 时不会直接引用 `@delta`，避免 `moon check --deny-warn` 报未使用导入警告。
  - **证据位置**：`.deps/delta/src/moon.pkg`、`.deps/delta/src/facade.mbt`。
  - **被否方案**：在主 `import` 中引入 `"fluxionlab/delta"`（若无直接引用会触发 `--deny-warn` 警告）或在测试块额外直接导入子包（会削弱黑盒门面验证）。
  - **错误时的返工后果**：仅局部调整 `src/moon.pkg` 与 `src/headless.mbt`，在 `M-01` 当步闭环，不跨里程碑返工。

- **`D-02`（根门面 `pub using` 全量重导出与 `validate_reorder_info` 冲突消解）**
  - **结论**：`src/headless.mbt` 采用 MoonBit 1.0 `pub using @<subpkg> { ... }` 零包装重导出五大子包全部 **21 个公开类型**与 **28 个不重复公开函数**（共 49 个符号），并保留 `pub fn version() -> String`；其中唯一同名函数 `validate_reorder_info` 从 `@fenwick` 重导出（不重复导出 `@reconcile::validate_reorder_info`）。
  - **理由**：`pub using` 与 `.deps/delta/src/facade.mbt` 保持一致，零运行时包装开销，且让调用方直接通过 `@headless.TypeName::new(...)` / `@headless.Enum::Variant` / `@headless.fn_name(...)` 使用全部 5 个子包；`@fenwick::validate_reorder_info` 是 `Q-01` 明确指定的公开辅助函数，且同时覆盖 `affected_range` 越界、空列表与闭双射校验；需要 `@reconcile` 版本的调用方仍可直接导入 `fluxionlab/headless/reconcile`。
  - **证据位置**：`evidence/d0/symbol-audit.txt`、`src/fenwick/fenwick.mbt#L256-L349`、`src/reconcile/reorder.mbt#L6-L79`、`.deps/delta/src/facade.mbt`。
  - **被否方案**：(a) 仅重导出部分类型（会导致调用方无法单靠 `@headless` 完成联合编排，例如缺 `TreeNodeInput`、`OverlayEdges`、`ReconcileError` 等）；(b) 手写重复转发函数（制造无谓维护副本与文档漂移）；(c) 同时重导出两个 `validate_reorder_info`（编译期符号冲突）。
  - **错误时的返工后果**：若后续集成测试发现某个公开类型/函数漏导出，仅需在 `src/headless.mbt` 增补并重跑 `bash scripts/update-mbti.sh`。

- **`D-03`（`README.mbt.md` 结构与三后端可执行实战示例；`review-c0` 修订）**
  - **结论**：重写 `README.mbt.md`，提供 L2 架构定位、五大子包职责表、根门面与按需子包导入说明、门禁命令说明，并编写可通过 `moon check --deny-warn` 与 `moon test`（三后端）的 `mbt check` 实战示例块（仅通过 `@headless` 与 `@delta` 联合演练五大模块并断言 `is_clean()`）；**同时在根包 `src/` 内新增相对符号链接 `src/README.mbt.md -> ../README.mbt.md`（git mode `120000`）**，不修改 `moon.mod`、`scripts/ci.sh`、`scripts/update-mbti.sh` 或任何子包。
  - **理由**：原 `d0` 假设 `scripts/ci.sh` `[3/6]`–`[6/6]` 末尾传入的仓库根目录 `README.mbt.md` 会被三后端检查与执行；实测表明在 `moon.mod` 设置 `source = "src"` 布局下，仓库根目录不属于任何包，`moon check`/`moon test` 会打印 `skipping path README.mbt.md because it is not a package in the current work context.` 并静默跳过根 `README.mbt.md`（导致基线 `82` 项从未编译或运行 README doctest）。遵循上游 `.deps/delta`（同为 `source = "src"` + `readme = "README.mbt.md"`，commit `6fe1334`）惯例新增根包相对符号链接 `src/README.mbt.md -> ../README.mbt.md`，可在保持单一源文件且零修改 `moon.mod`/`scripts/ci.sh` 的前提下，让 `bash scripts/update-mbti.sh`（通过 `moon fmt ./src` 跟随链接格式化且保持 `120000` 链接模式）与 `bash scripts/ci.sh` 在 `native`/`js`/`wasm-gc` 三后端真实编译、执行并校验 `README.mbt.md` 全部 `mbt check` 用例。
  - **证据位置**：`scripts/ci.sh#L39-L50`、`.deps/delta/src/README.mbt.md`、`evidence/cycle-1/readme-doctest-probe.txt`、`evidence/cycle-1/review-c0-symlink-probe.txt`（正/负对照实测：加链接后三后端测试数从 82 增至 83 且执行 `README.mbt.md` 用例；破坏断言时 `moon test` 失败；引入告警时 `moon check --deny-warn` 失败；`git clone --no-hardlinks` 保持 mode `120000`）。
  - **被否方案**：(a) 仅放静态不可执行代码块或接受静默跳过（违反 `REQ-03` 与固定约束 4）；(b) 修改 `moon.mod` 的 `source = "src"` 或修改 `scripts/ci.sh`（越出范围且仍无法解决非包目录被跳过问题）；(c) 将 `README.mbt.md` 复制为 `src/README.mbt.md` 普通文件或拷贝进 `src/headless_test.mbt`（制造多副本漂移）。
  - **错误时的返工后果**：仅涉及根包 `README.mbt.md` 与 `src/README.mbt.md` 符号链接，无跨子包影响。

- **`D-04`（跨子包综合场景集成测试与 200 轮长稳零泄漏回归设计）**
  - **结论**：在 `src/headless_test.mbt` 中编写纯黑盒测试（仅使用 `@headless` 与 `@delta`，严禁直接导入子包）：
    1. **门面完整性冒烟用例**：经 `@headless` 逐一验证五大子包核心类型、枚举与函数（含 `validate_reorder_info`）均可直接构造与调用。
    2. **`100,000` 项键控虚拟列表 + 树 + UTF-16/撤销 + 浮层联合演练用例**：
       - `FenwickHeights`（`100,000` 行变高）+ `SpanMaxTree`（`100,000` 行宽）执行 `O(log N)` 单点变高/变宽、`index_at_offset`、`visible_range`（带 `overscan`）与 `compute_anchor_scroll_adjustment`（上方行增高与头插锚点零跳变）。
       - 将活跃视口切片（例如 32–48 行）同步到 `@delta.RxList` 并由 `@headless.KeyedReconciler` 挂载；执行同批「先 `Splice` 删后插」、`Reorder`、`SetAt` 与重复 key 拦截，断言存活行的子 `OwnerScope` `ScopeId` 不变且仅真正移除的行被卸载。
       - 同作用域内挂载 `@headless.TreeProjection`（多级目录树），执行展开、折叠与 `update_data`，断言仅对受影响可见区间发出局部 `Splice` 且折叠分支无订阅残留。
       - 选中某行文本（含代理对、ZWJ 家庭 Emoji `👨‍👩‍👧‍👦`、`CRLF` 与中英混排），用 `@headless` 的 UTF-16 字素簇/词边界/防溢出函数计算编辑选区并写入 `@headless.UndoStack`（验证时间窗合并、重入锁、`undo`/`redo` 往返与容量淘汰）。
       - 对选中行计算右键菜单定位，调用 `@headless.compute_overlay_layout` 与 `@headless.compute_overlay_layout_for_point` 覆盖四角翻转、空间不足 `max_size` 与负坐标副屏（`x = -1920.0, y = -1080.0`）钳制及 `arrow_in_overlap`。
       - 销毁外层 `OwnerScope`，断言 `reconciler.diagnostics().is_clean()`、`tree.diagnostics().is_clean()`、`undo.diagnostics().is_clean()`、闭包释放计数完整匹配、以及 `rt.diagnostics().is_clean()` 全部为真。
    3. **连续 `200` 轮挂载/操作/销毁长稳零泄漏用例**：使用确定性伪随机种子循环 `200` 轮，每轮在独立子 `OwnerScope` 中联合创建并交错操作五大模块（含 `UndoStack` 闭包捕获状态与 `on_release` 释放计数），轮末销毁作用域并**逐轮**断言四层诊断 `is_clean()` 全部为真且闭包释放计数 100% 归零；200 轮结束后再断言 `rt.diagnostics().is_clean()` 为真。
  - **理由**：完全贴合 FluxionLab L2 真实使用形态（`FenwickHeights`/`SpanMaxTree` 承接十万级虚拟行索引，`KeyedReconciler` 承接可见窗口键控挂载），既真实覆盖十万级与 200 轮硬性规模要求，又保持 `native`/`js`/`wasm-gc` 三后端秒级执行不超时。
  - **证据位置**：`docs/l2-architecture-and-seam-contract.md`、`docs/headless/headless.md`（Q-05 正文）。
  - **被否方案**：(a) 在 `KeyedReconciler` 中每轮挂载 100,000 个独立 `OwnerScope` 并重复 200 轮（相当于 20,000,000 个作用域，违背虚拟列表设计并在 `wasm-gc` 超时）；(b) 缩减 `100,000` 规模或 `200` 轮数（直接违反 `REQ-05`/`REQ-06` 零降级要求）。
  - **错误时的返工后果**：若实测某轮工作集在 `wasm-gc` 偏慢，仅调整 200 轮单轮内非硬性规模参数（如每轮树节点数），不触碰 `100,000` 与 `200` 轮硬性指标。

- **`D-05`（`docs/agent-project-profile.md` 同步范围）**
  - **结论**：保留既有 1–5 节主体定位与红线，在第 4 节同步五大子包与根门面已落地状态及核心导出概览，并补充简洁的第 6 节（调研入口）与第 7 节（测试与运行环境，含 `scripts/update-mbti.sh`、`scripts/ci.sh` 与只读 `.deps/delta` 说明），不写入任何循环任务协议或阶段状态机内容。
  - **理由**：同时满足 `Q-05`「同步落地状态」要求与 `project-profile-schema.md` 规范。
  - **证据位置**：`docs/agent-project-profile.md`、`docs/headless/headless.md`（Q-05 边界）。
  - **被否方案**：写入任务圈数/里程碑进度表（违反项目画像规范「不记录短期任务进度与协议流程」）。
  - **错误时的返工后果**：纯文档调整，零代码返工。

- **`D-06`（`main` 分支提交卫生与终态流程文档分离；`review-c0` 修订）**
  - **结论**：`M-01..M-03` 期间，工作者每次检查点仅 `git add` 与提交 Q-05 边界内的根包产品/文档文件（`src/moon.pkg`、`src/headless.mbt`、`src/headless_test.mbt`、`src/pkg.generated.mbti`、`src/README.mbt.md`、`README.mbt.md`、`docs/agent-project-profile.md`；其中 `src/README.mbt.md` 须严格为指向 `../README.mbt.md` 的相对符号链接 `mode 120000`），不将进行中的 `docs/headless-facade-and-acceptance/` 混入产品提交；`M-03` 推送纯净产品提交至 `origin main` 并验收双平台 CI 全绿后，由主 agent 在终态出口按接力条款统一提交并推送 `docs/headless-facade-and-acceptance/`。
  - **理由**：避免未终态的流程文件进入产品交付 commit，且与接力条款「终态记录提交落盘后 `git pull --rebase origin main && git push origin main` 无需重跑 CI」完全对齐；原 `d0` 清单未含 `src/README.mbt.md`，经 `review-c0` 实测确认其位于根包 `src/` 内且是 `moon.mod` `source = "src"` 下令 `README.mbt.md` doctest 真实执行的必要唯一接线，不触碰五大子包、`moon.mod`、脚本或 `.deps/delta`。
  - **证据位置**：任务文件「任务特定说明」第 5 条、前置任务 `Q-01`–`Q-04` 复盘、`evidence/cycle-1/review-c0-symlink-probe.txt`。
  - **被否方案**：将过程文档混入代码提交（导致终态后再产生冗余混合提交）。
  - **错误时的返工后果**：低（仅提交记录组织，不影响代码语义）。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 归属里程碑 | 状态 |
|---|---|---|---|---|---|
| `R-01` | 根包 `pub using` 导入 5 个子包（49 个符号）时是否存在未预期的 MoonBit 1.0 编译器限制、`--deny-warn` 未使用导入告警，或 `README.mbt.md` doctest 在三后端解析 `@headless` / `@delta` 失败 | `D-01`、`D-02`、`D-03` | 在 `M-01` 竖切片完成 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md` 并运行 `bash scripts/update-mbti.sh && bash scripts/ci.sh`；若某个 `pub using` 形式触发语法或告警问题，立刻改用等价 `pub using` 分组或最小转发函数并确保 `src/pkg.generated.mbti` 完整导出且零警告。 | `M-01` | 已退休（Cycle 2 独立干净克隆实证全绿） |
| `R-02` | `100,000` 项集成场景 + 连续 `200` 轮长稳回归在 `native`、`js`、`wasm-gc` 三后端的耗时稳定性，以及是否存在跨子包组合时暴露出的边界缺陷或 Perceus 诊断滞留 | `D-04` | 在 `M-02` 实测三后端全量 `bash scripts/ci.sh` 耗时与逐轮诊断归零；若某子包暴露出阻塞核心目标的真实缺陷，按概念 8 登记并提请独立评审裁定是否扩大范围修复；若 `wasm-gc` 耗时过高，优化测试驱动中非必要的 O(N²) 辅助断言（保持 `100,000` 项与 `200` 轮规模不变）。 | `M-02` | 已退休（Cycle 3 独立干净克隆实证三后端全绿且 `./src` 耗时 `< 0.10s`） |
| `R-03` | 推送 `origin main` 后，GitHub Actions `ubuntu-latest` 与 `macos-latest` 远端环境（含 `FLUXIONLAB_READ_TOKEN` 检出 `delta` 与三后端 `ci.sh`）是否全部顺利触发并绿灯通过 | `D-06` | 在 `M-03` 推送 `origin main` 后按 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status`，再以 `gh run view --json` 核验双平台 `success`；若因远端网络/瞬态失败，记录日志并依据失败类型重试或提请复评。 | `M-03` | 已退休（Cycle 4 独立核验 `HEAD == origin/main` 与 Run `49739071597` 双平台全绿） |

注：立项期返工检验义务（基线 CI 三后端全绿、5 子包完整符号与冲突普查、`.deps/delta` 与 `moonc` 版本与 CI 一致性、`gh` 权限与 `DELTA_DIR` 存在性）均已在 `d0` 实验（`evidence/d0/`）实测核实，不存在未闭环的立项期阻塞风险。

## 5. 验收契约

### `C-01`（对应核心目标 1：`REQ-01`、`REQ-02`、`REQ-03`、`REQ-04`、`REQ-07`）

- **类型**：A 类（命令门禁与静态边界检查）
- **适用条件、应有结果与结束依据**：
  - 适用条件：根包 `src/`、`README.mbt.md`、`docs/agent-project-profile.md` 变更后。
  - 应有结果：根包干净重导出五大子包全部 21 个公开类型与 28 个不重复公开函数（共 49 符号 + `version()`）；`src/pkg.generated.mbti` 零漂移；`README.mbt.md` 实战组合示例在三后端 `--deny-warn` 编译和测试全绿；`docs/agent-project-profile.md` 准确反映落地状态且不含流程协议内容；改动严格不越界且零 FFI / 禁止依赖。
  - 结束依据：下方全部命令退出 0 且输出符合预期。
- **人口的权威来源**：仓库 `src/*/pkg.generated.mbti`（5 个子包公开符号全集，49 个不重复符号）、`git diff --name-only 74e3cb8183a68f2124080c15575b6153c5c9511d..HEAD` 改动文件全集、以及 `src/` 与 `README.mbt.md` 源码全集。
- **信任基**：MoonBit 工具链（`moon fmt`、`moon info`、`moon check --deny-warn`、`moon test`）、仓库既有门禁 `scripts/ci.sh` 与 `git`。
- **未知即失败**：任何未列入 49 符号白名单校验、未识别的越界修改文件、未跟踪 `.mbti`、`README.mbt.md` 被静默跳过而未实际执行、`src/README.mbt.md` 非 `120000` 相对符号链接（退化为副本）、或任意后端编译警告/测试失败均判失败。
- **残余容忍**：`0`（与 Task「价值判断」一致）。
- **资格化方式**（`review-c0` 补强 README 实际执行与符号链接模式校验；原 `d0` 仅校验 `ci.sh` 退出 0 与 6 文件白名单，因 `source = "src"` 静默跳过根 `README.mbt.md` 存在验证缺口，现补全并经正/负对照实测证实）：
  1. `bash scripts/ci.sh`（覆盖格式、`.mbti` 零漂移、三后端 `--deny-warn` 编译检查与全量测试含 `src/README.mbt.md -> ../README.mbt.md` doctests、`.deps/delta` 零污染）退出 0，**且** `moon test -v --target native ./src`、`moon test -v --target js ./src`、`moon test -v --target wasm-gc ./src` 均真实执行 `README.mbt.md` 中全部 `mbt check` 用例并 `ok`（全仓测试总数相对基线 `82` 真实增长）。
  2. 符号覆盖检查：自动化脚本对比 `src/{fenwick,reconcile,utf16,undo,overlay}/pkg.generated.mbti` 的 49 个不重复公开符号与 `src/pkg.generated.mbti`，断言 49/49 全部导出（加上 `version` 共 50 个公开符号，缺失数 = 0）。
  3. 边界与纯度检查：`git diff --name-only 74e3cb8183a68f2124080c15575b6153c5c9511d..HEAD` 仅允许出现 `{src/moon.pkg, src/headless.mbt, src/headless_test.mbt, src/pkg.generated.mbti, src/README.mbt.md, README.mbt.md, docs/agent-project-profile.md}`；断言 `git ls-files -s src/README.mbt.md` 模式为 `120000` 且 `readlink src/README.mbt.md == "../README.mbt.md"`；词边界检查 `src/moon.pkg`、`src/headless.mbt`、`src/headless_test.mbt` 与 `README.mbt.md` 零 `\bextern\b` / `layout` / `locus`。
- **真实切片运行（`d0` 基线 + `review-c0` 门禁对照验证）**：
  - 证据：`evidence/d0/baseline-ci.txt`、`evidence/d0/symbol-audit.txt`、`evidence/cycle-1/review-c0-symlink-probe.txt`。
  - 计数：基线 `ci.sh` 82/82 通过、0 失败、0 未知（但未执行根 `README.mbt.md`）；`review-c0` 隔离克隆接入 `src/README.mbt.md -> ../README.mbt.md` 后三后端均为 83/83 通过（含 `README.mbt.md` 用例），负对照破坏断言与引入告警均按预期拒绝；当前主仓 `src/pkg.generated.mbti` 待随 `M-01-S1` 检查点提交。
  - 单位成本：增量 `bash scripts/ci.sh` 实测 `0.60s`（冷启动 `3.32s`）；5 子包符号扫描 `<0.05s`。

### `C-02`（对应核心目标 2：`REQ-05`、`REQ-06`、`REQ-07`）

- **类型**：A 类（三后端黑盒集成与 200 轮长稳确定性单测）
- **适用条件、应有结果与结束依据**：
  - 适用条件：`src/headless_test.mbt` 完成综合集成与 200 轮长稳零泄漏回归后。
  - 应有结果：黑盒测试仅依赖 `@headless` 与 `@delta`（不直接导入 5 个子包）；在 `native`、`js`、`wasm-gc` 三后端全部通过，覆盖 `100,000` 项键控虚拟列表 + 树拍平 + UTF-16/撤销栈 + 右键浮层联合演练，以及连续 `200` 轮挂载/操作/销毁每轮四层 `is_clean()` 100% 归零。
  - 结束依据：三后端 `moon test` 与 `bash scripts/ci.sh` 均退出 0、新增用例全部执行且 0 失败。
- **人口的权威来源**：`src/headless_test.mbt` 中全部黑盒测试与 `README.mbt.md` doctests 在 `native`、`js`、`wasm-gc` 三后端的 100% 执行结果。
- **信任基**：MoonBit 三后端运行时与 `moon test` 测试执行器、`@delta.Runtime::diagnostics()`、`@headless.RetainedDiagnostics`、`@headless.UndoDiagnostics`。
- **未知即失败**：任何测试跳过、任何诊断字段非零、任何闭包未释放计数误差、或任意一后端失败/超时均判失败。
- **残余容忍**：`0`（与 Task「价值判断」一致）。
- **资格化方式**：
  1. `moon test --target native ./src`、`moon test --target js ./src`、`moon test --target wasm-gc ./src` 均退出 0 且全部测试通过。
  2. 静态核对 `src/headless_test.mbt` 中不存在 `@fenwick.`、`@reconcile.`、`@utf16.`、`@undo.`、`@overlay.` 直接引用（100% 经 `@headless` 门面消费）。
  3. 完整 `bash scripts/ci.sh` 三后端通过。
- **真实切片运行（`d0` 基线）**：
  - 证据：`evidence/d0/baseline-ci.txt`。
  - 计数：基线 `./src` 含 1 个冒烟测试，三后端 1/1 通过（全仓 82/82 通过），待补充核心集成与 200 轮长稳回归。
  - 单位成本：基线全仓三后端测试 `0.60s`（热）/ `3.32s`（冷）。

### `C-03`（对应核心目标 3：`REQ-07`、`REQ-08`）

- **类型**：A 类（本地、独立干净克隆与远端 GitHub Actions 双平台门禁）
- **适用条件、应有结果与结束依据**：
  - 适用条件：全部产品与文档变更提交并推送至 `origin main` 后。
  - 应有结果：本地 `HEAD == origin/main`；本地 `bash scripts/ci.sh` 全绿；独立干净克隆（`DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`）全绿；远端 GitHub Actions 对应 `HEAD_SHA` 的 `CI` 工作流 `gh run watch "$RUN_ID" --exit-status` 退出 0 且 `ubuntu-latest` 与 `macos-latest` 两个 job 均为 `success`。
  - 结束依据：上述四项检查全部以证据落盘且退出 0。
- **人口的权威来源**：本地工作树、`origin/main` 干净克隆检出、GitHub Actions `CI` 工作流矩阵全部 OS（`ubuntu-latest`、`macos-latest`）。
- **信任基**：`git`、仓库 `scripts/ensure-deps.sh` & `scripts/ci.sh`、GitHub Actions 与 `gh` CLI。
- **未知即失败**：`HEAD_SHA` 不匹配、任一 OS job 非 `success`（含 `cancelled`/`skipped`/`failure`）、或 `.deps/delta` 被污染均判失败。
- **残余容忍**：`0`（与 Task「价值判断」一致）。
- **资格化方式**：
  1. `bash scripts/ci.sh`（本地退出 0）。
  2. 独立临时克隆：`git clone --no-hardlinks /Users/draco/Work/fluxionlab/headless/main /tmp/headless-clean-verify && cd /tmp/headless-clean-verify && DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`（退出 0，且 `git rev-parse HEAD == git rev-parse origin/main`）。
  3. 远端 CI：`HEAD_SHA=$(git rev-parse HEAD)`，轮询 `gh run list --branch main --commit "$HEAD_SHA" --workflow CI --json databaseId --jq '.[0].databaseId'`，执行 `gh run watch "$RUN_ID" --exit-status`，并由 `gh run view "$RUN_ID" --json status,conclusion,headSha,jobs` 断言 `headSha == HEAD_SHA`、`conclusion == "success"` 且 `ubuntu-latest` 与 `macos-latest` 均 `success`。
- **真实切片运行（`d0` 基线）**：
  - 证据：`evidence/d0/env-and-ci-check.txt`、`evidence/d0/baseline-ci.txt`。
  - 计数：`main` 最近 3 次远端 CI（含当前基线 `74e3cb8183a68f2124080c15575b6153c5c9511d` 的 run `49733925811`）3/3 `success`；本地 `ci.sh` 1/1 `success`；`DELTA_DIR` 可用。
  - 单位成本：远端 CI 双平台实测 `44–54s`；本地干净克隆 `ci.sh` 依据 Q-01/Q-04 实测 `2.3–3.8s`。

## 6. 圈计划

| 里程碑 | 状态 | 可观察结果 | 覆盖要求 | 前置 | 验收命令 | 退休风险 | 进度量 | 估算圈数 | 初始步划分 |
|---|---|---|---|---|---|---|---|---|---|
| `M-01`（竖切片） | `已完成` | 根包 `src/moon.pkg` 与 `src/headless.mbt` 通过 `pub using` 完整重导出五大子包 49 个不重复符号（+ `version()`），`src/pkg.generated.mbti` 零漂移，新增相对符号链接 `src/README.mbt.md -> ../README.mbt.md`（mode `120000`），`README.mbt.md` 包含三后端真实编译并执行的实战组合示例并通过 `bash scripts/ci.sh` | `REQ-01`、`REQ-02`、`REQ-03`、`REQ-07` | 无 | `bash scripts/ci.sh` + 三后端 `moon test -v ./src` 实证执行 `README.mbt.md`（总数 > 82）+ 49/49 符号导出校验 + 改动边界/链接模式与零 FFI 检查 | `R-01` | `remaining-milestones(down)` | 1 圈（依据：纯门面接线与 README doctest，单步可完成） | `M-01-S1`：更新 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md` 并建立 `src/README.mbt.md -> ../README.mbt.md`，运行 `update-mbti.sh`、`ci.sh` 与三后端 `moon test -v ./src` 核验后提交检查点 |
| `M-02` | `已完成` | `src/headless_test.mbt` 完成门面全覆盖冒烟、`100,000` 项键控虚拟列表+树+UTF-16/撤销+浮层联合演练及连续 `200` 轮逐轮四层 `is_clean()` 长稳零泄漏测试（三后端全绿）；`docs/agent-project-profile.md` 同步落地状态 | `REQ-04`、`REQ-05`、`REQ-06`、`REQ-07` | `M-01` | `bash scripts/ci.sh` + 三后端 `./src` 测试断言 + 无子包直接引用检查 + 画像同步与边界检查 | `R-02` | `remaining-milestones(down)` | 1 圈（依据：五大子包 API 稳定，黑盒集成与画像同步单步可完成） | `M-02-S1`：编写 `src/headless_test.mbt` 综合集成与 200 轮长稳用例，同步 `docs/agent-project-profile.md`，运行 `ci.sh` 并提交检查点 |
| `M-03` | `已完成` | 全部边界与纯度终审通过，干净产品提交推送至 `origin main`，独立干净克隆 `ci.sh` 全绿，且远端 GitHub Actions 对应 `HEAD_SHA` 的 `ubuntu-latest` 与 `macos-latest` 双平台全绿 | `REQ-07`、`REQ-08` | `M-02` | 本地 `ci.sh` + 独立干净克隆 `ci.sh` + `git diff` 边界审计 + `gh run watch "$RUN_ID" --exit-status` & `gh run view --json` | `R-03` | `remaining-milestones(down)` | 1 圈（依据：推送与双平台 CI 约 1 分钟，单步闭环） | `M-03-S1`：核对全仓边界与纯度、推送 `origin main`、轮询 `RUN_ID` 执行 `gh run watch` 确认双平台全绿并记录证据 |

**量反映不了的完成条件**（逐圈由验收者显式核对）：
- `M-01`：`src/pkg.generated.mbti` 导出 49/49 子包不重复符号且无 `validate_reorder_info` 冲突；`src/README.mbt.md` 为指向 `../README.mbt.md` 的相对符号链接（`mode 120000`）；`README.mbt.md` 示例同时演练全部 5 个子包、断言 `is_clean()` 且在三后端 `moon test -v ./src` 中真实执行通过（测试总数相对基线 `82` 真实增长）；零越界修改。
- `M-02`：`src/headless_test.mbt` 仅通过 `@headless` + `@delta` 消费门面（零子包直引）；真实构建 `100,000` 项 `FenwickHeights`/`SpanMaxTree` 与连续 `200` 轮逐轮四层 `is_clean()`；`docs/agent-project-profile.md` 无流程协议污染。
- `M-03`：独立干净克隆的 `HEAD == origin/main`；远端 `gh run view` 的 `headSha == HEAD_SHA` 且 `ubuntu-latest`、`macos-latest` 两个 job 均为 `success`；工作区未污染五大子包或 `.deps/delta`。

## 7. 估算与硬预算

- **单位成本依据**（引用同仓库已完成任务 `docs/headless-fenwick-and-span/retro.md`、`docs/headless-utf16-and-undo/retro.md`、`docs/headless-overlay-geom/retro.md` 实测值）：
  - 工作者每步墙钟：均值 `~3.2–4.0 分钟`
  - 验收者每圈墙钟：均值 `~2.0 分钟`（含干净克隆 `bash scripts/ci.sh` 实测 `2.3–3.8 秒`）
  - 独立评审：首次立项 `~2.0 分钟`，运行期复评频率 `0/3 = 0.0`
  - 远端 GitHub Actions CI（双平台）：实测 `~45–55 秒`
- **圈数估算**：`C = 4`（`review-c0` 修订，保留旧值 `C = 3`；因 Cycle 1 运行期复评处理 `source = "src"` 下 `README.mbt.md` 门禁缺口计 1 圈，后续仍为 `M-01` 1 圈 + `M-02` 1 圈 + `M-03` 1 圈），预计总墙钟约 `20–24 分钟`。
  - **假设**：五大子包实现本身无隐藏阻塞缺陷，且 `100,000` 项集成 + `200` 轮长稳在 `wasm-gc` 后端单次运行 `< 10 秒`。
  - **下次核对点**：`M-01` 验收结束（Cycle 2）核对门面编译与 README doctest 成本；`M-02` 验收结束（Cycle 3）核对三后端长稳耗时。
- **硬预算**（来源：Task「价值判断」）：
  - 付费验证上限：**`0 美元`**；当前已用量：**`0 美元`**。
  - 时间/圈数无硬上限；超过估算 `C = 3` 不触发停止，按实测由独立评审修正。
