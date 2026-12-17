```text
status: 已完成
design-round: 0/3
cycle: 3/3
current-milestone: M-03
milestones: 3/3
risks: 3/3
progress: 未闭合编号要求数(down): 6, 5, 1, 0
reentries: 0
next-step: 已完成：全部里程碑（M-01..M-03）与契约（C-01..C-03）终验通过，全部风险（R-01..R-03）已退休，交由主 agent 补充终态总结并按队列接力条款落盘推送
```

# 设计文档：根门面汇总重导出、脚本加固与跨端联合集成验收

## 1. 背景与基线

- **任务来源**：队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md` 之 `Q-03`（含「各项共同约定」），任务文件 `docs/headless-v2-facade-and-ci/headless-v2-facade-and-ci-task.md`。
- **工作区与基线 Revision**（证据：`evidence/d0/baseline-env.txt`、`evidence/d0/ci-baseline.txt`）：
  - 主仓库工作目录：`/Users/draco/Work/fluxionlab/headless/main`（分支 `main`，隔离方式为 `main`）
  - 基线 Git revision：`6ab398bea2060b1470d6ef2294f9233ca7fd41a9`（已合入 `Q-01` PR #6 与 `Q-02` PR #7）
  - 启动前工作树干净（仅含本任务新建的 `docs/headless-v2-facade-and-ci/`）
  - 只读上游 `.deps/delta`：软链至 `/Users/draco/Work/fluxionlab/delta`（HEAD `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`）
  - 文档软链：`src/README.mbt.md -> ../README.mbt.md`（Git mode `120000`）
  - 零 `extern` FFI 核验：`grep -rn 'extern "' src/` 返回空（`EXTERN_FFI_HITS=NONE`）
  - 工具链：`moonc v1.0.0-rc2+ca74ebe6d`、`moon 0.1.20261207`、Node.js v26.13.0、`gh` 已登录（`repo` 权限，可用 GitHub Actions 查询）
- **基线门禁实测**（`evidence/d0/ci-baseline.txt`）：
  - `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端全部通过（各 `133/133`，`--deny-warn` 零警告，`.mbti` 零漂移，`.deps/delta` 零污染；冷运行 ~4.5s，热运行 ~1s）。
  - 远端 GitHub Actions CI run `50032077925`（`main` 基线提交 `6ab398b`）为 `success`（`ubuntu-latest` + `macos-latest` 总耗时约 1m25s）。
- **已核实现状事实**：
  1. **根门面符号审计**（`evidence/d0/facade-symbol-audit.txt`）：5 个子包共有 **57 个不重复公开符号**（34 值 + 23 类型）；当前 `src/pkg.generated.mbti` 仅导出了其中 49 个 + `version()`；缺口共 **8 个子包符号**（`TreeKeyProjection`、`MainAxisFitPolicy`、`slice_utf16_codepoints`、`replace_utf16_range`、`sanitize_single_line`、`cluster_column_on_line`、`offset_at_cluster_column`、`word_range_at`）+ **1 个别名**（`FenwickSizes`）+ **1 处重名源切换**（`validate_reorder_info` 当前指向 `@fenwick`，需切至 `@reconcile` 高性能无 `Map` 分配版本）。
  2. **MoonBit 1.0 别名与方法验证**（`evidence/d0/alias-and-reorder-exp.txt`）：在隔离克隆上验证 `pub type FenwickSizes = @fenwick.FenwickHeights`（`moon info` 自动规范为 `pub using @fenwick {type FenwickHeights as FenwickSizes}`）、`@headless.SpanMaxTree::query_max` 与 `pub using @reconcile { validate_reorder_info }` 在 `moonc v1.0.0-rc2` 下 `--deny-warn` 零警告通过且 `src` 全部测试（含 45+ 组 `P2-3` 等价矩阵）通过。
  3. **脚本缺口基线复现**（`evidence/d0/scripts-baseline-repro.txt`）：基线 `scripts/ensure-deps.sh` 对指向 `*/_build/*` 的陈旧 `.deps/delta` 软链直接 `exit 0` 未自愈；基线 `scripts/ci.sh` 无任何针对 `src/README.mbt.md` 一致性的显式检查。

## 2. 目标与完成定义

### 目标与编号要求对应表

| Task 条目 | 承重核心目标 | 确立方式（A 类） | 归属里程碑 |
|---|---|---|---|
| 核心目标 1 | 核心目标 1 | 契约 `C-01`（子包与根包 `.mbti` 57+2 公开符号集合零缺口审计 + `bash scripts/ci.sh` 三后端运行门面完备性与 45+ 组 `validate_reorder_info` 等价矩阵） | `M-01` |
| 核心目标 2 | 核心目标 2 | 契约 `C-02`（隔离目录 `scripts/ensure-deps.sh` 陈旧 `*/_build/*` 软链正负向自愈验证 + `scripts/ci.sh` 对 `src/README.mbt.md` 缺失/断裂/漂移负向拒检与正向通过验证） | `M-02` |
| 核心目标 3 | 核心目标 3 | 契约 `C-03`（`bash scripts/ci.sh` 三后端 `--deny-warn` 全绿，含更新后 `README.mbt.md` doctests 与 `src/headless_test.mbt` 100k 跨模块联合压测零泄漏 + 推送 `origin main` 后 GitHub Actions `ubuntu-latest` 与 `macos-latest` 全绿） | `M-02`（本地压测与文档）、`M-03`（推送与双平台远端 CI 闭环） |
| REQ-1 | 核心目标 1 | `C-01`：`src/headless.mbt` 重导出全部 57 子包符号 + `FenwickSizes` 别名 + `validate_reorder_info` 切至 `@reconcile`；`bash scripts/update-mbti.sh` 同步 `src/pkg.generated.mbti` | `M-01` |
| REQ-2 | 核心目标 2 | `C-02`：`scripts/ensure-deps.sh` 自动检测并自愈指向 `*/_build/*` 的陈旧 `.deps/delta` 软链且兼容显式 `DELTA_DIR` 与 CI 真实目录 | `M-02` |
| REQ-3 | 核心目标 2 | `C-02`：`scripts/ci.sh` 显式校验 `src/README.mbt.md` 软链/存在性与字节一致（`cmp -s`），并扩展格式检查至 `moon fmt --check ./src README.mbt.md` | `M-02` |
| REQ-4 | 核心目标 3 | `C-03`：`README.mbt.md`（软链同步 `src/README.mbt.md`）更新包汇总表、符号消歧说明与 `mbt check` 联合示例并在三后端通过 | `M-02` |
| REQ-5 | 核心目标 1、3 | `C-01` + `C-03`：`src/headless_test.mbt` 扩展门面完备性测试覆盖全量 57+2 符号，并新增 100k `TreeKeyProjection` + `SpanMaxTree::query_max` 上下占位区间 + `KeyedReconciler` 视口窗口对账零泄漏联合压测 | `M-01`（完备性）、`M-02`（100k 联合压测） |
| REQ-6 | 核心目标 1、2、3 | `C-01` + `C-02` + `C-03`：`git diff --name-only` 边界检查（不改 5 子包/不触 `.deps/delta`）、零 `extern` FFI、`bash scripts/ci.sh` 三后端全绿、推送 `origin main` 后双平台 GitHub Actions 全绿 | `M-01`、`M-02`、`M-03` |

### 完成定义

全部核心目标的验收契约（`C-01`、`C-02`、`C-03`）通过，全部风险（`R-01`..`R-03`）退休，全部里程碑（`M-01`..`M-03`）状态为 `已完成`，`origin/main` 干净克隆与 GitHub Actions `ubuntu-latest` / `macos-latest` 双平台 CI 均 100% 全绿。

## 3. 决定登记

### D-01：根门面全量重导出、`FenwickSizes` 别名与 `validate_reorder_info` 指向 `@reconcile`

- **结论**：
  1. 在 `src/headless.mbt` 通过 `pub using` 重导出 `@reconcile.TreeKeyProjection`、`@overlay.MainAxisFitPolicy` 及 `@utf16` 新增全部 6 个函数（`slice_utf16_codepoints`、`replace_utf16_range`、`sanitize_single_line`、`cluster_column_on_line`、`offset_at_cluster_column`、`word_range_at`）。
  2. 在 `src/headless.mbt` 定义 `pub type FenwickSizes = @fenwick.FenwickHeights`（`moon info` 自动输出 `pub using @fenwick {type FenwickHeights as FenwickSizes}`），与 `@headless.FenwickHeights` 类型完全等价且直接支持全部关联构造器与方法；确认 `@headless.SpanMaxTree::query_max` 随 `type SpanMaxTree` 重导出直接可用。
  3. 将根门面 `validate_reorder_info` 从 `@fenwick` 移至 `pub using @reconcile { ..., validate_reorder_info }`，使其指向无 `Map` 分配（`mlen <= 2` 零分配、`span <= mlen * 4 && span <= 65536` 使用 `FixedArray[Int32]` 位图）的高性能版本，并保持与 `@fenwick::validate_reorder_info` 在 45+ 组退化矩阵上 100% 行为一致。
- **理由**：严格遵守 `Q-03` 文件边界（不修改任何子包源码），遵循项目画像「根包只做单向零包装重导出」原则，零额外运行时封装开销。
- **证据位置**：`evidence/d0/facade-symbol-audit.txt`、`evidence/d0/alias-and-reorder-exp.txt`、`src/reconcile/reorder.mbt`（L108-L211）、`src/headless_test.mbt`（L1107-L1243）。
- **被否的替代方案**：
  - 修改 `src/fenwick/fenwick.mbt` 删除或替换其 `validate_reorder_info`（越界触碰子包目录，违反 `Q-03` 边界）。
  - 在 `src/headless.mbt` 编写转发包装函数或 newtype 包装 `FenwickSizes`（破坏类型同一性且违反零包装重导出约定）。
- **若它错了的返工后果**：局部修改 `src/headless.mbt` 与 `src/headless_test.mbt` 并重跑 `bash scripts/update-mbti.sh`，不涉及跨里程碑返工。

### D-02：`scripts/ensure-deps.sh` 跨平台 POSIX 自愈陈旧 `*/_build/*` 软链策略

- **结论**：当未显式设置 `DELTA_DIR` 且 `$TARGET_ROOT/.deps/delta` 已存在时：
  - 若其为符号链接（`-L`）：提取原始链接目标 `readlink "$TARGET_ROOT/.deps/delta"` 与物理路径 `(cd -P "$TARGET_ROOT/.deps/delta" 2>/dev/null && pwd || true)`；只要目标不含 `moon.mod`、或原始目标/物理路径任一匹配 `*/_build/*`，即视为陈旧无效软链，不早退而继续执行候选路径搜索并用 `ln -sfn "$DELTA_SRC" "$TARGET_ROOT/.deps/delta"` 原子替换。
  - 若其为非软链真实目录（如 GitHub Actions `actions/checkout@v4` 直接检出）且包含 `moon.mod`、且物理路径不匹配 `*/_build/*`，保持原样直接 `exit 0`。
  - 遍历 `CANDIDATES` 时同样校验候选目录物理路径不匹配 `*/_build/*`。
- **理由**：同时消除 `*/_build/*` 陈旧软链中毒问题，且不依赖 GNU 专有 `readlink -f`，在 `macos-latest` 与 `ubuntu-latest` 100% POSIX 可移植；同时不破坏 GitHub Actions 真实目录检出和显式 `DELTA_DIR` 覆盖。
- **证据位置**：`evidence/d0/scripts-baseline-repro.txt`、`scripts/ensure-deps.sh`（L7-L49）、`.github/workflows/ci.yml`（L24-L30）。
- **被否的替代方案**：
  - 使用 `readlink -f` 或 `realpath`（不同 macOS/BSD 工具链选项差异带来额外风险）。
  - 每次执行无条件删除重建 `.deps/delta`（会破坏 GitHub Actions 将 `delta` 直接检出为 `.deps/delta` 真实目录的场景）。
- **若它错了的返工后果**：可能导致本地或远端双平台 CI 的 `[0/6]` 依赖阶段失败，仅需修正 `scripts/ensure-deps.sh` 并重新验证。

### D-03：`scripts/ci.sh` 显式 `src/README.mbt.md` 一致性门禁与格式同步

- **结论**：在 `scripts/ci.sh` 增加显式 `src/README.mbt.md` 一致性检查步骤：
  1. 校验 `README.mbt.md` 与 `src/README.mbt.md` 均存在且可读（`-f`）。
  2. 校验 `src/README.mbt.md` 为指向 `../README.mbt.md` 的有效符号链接（`-L src/README.mbt.md && [[ "$(readlink src/README.mbt.md)" == "../README.mbt.md" ]]`）且内容与 `README.mbt.md` 逐字节一致（`cmp -s README.mbt.md src/README.mbt.md`）；若不满足则输出清晰错误与修复命令（`ln -sfn ../README.mbt.md src/README.mbt.md`）并 `exit 1`。
  3. 将格式校验更新为 `moon fmt --check ./src README.mbt.md`，与 `scripts/update-mbti.sh` 保持完全对称。
- **理由**：`src/README.mbt.md` 在 Git 中以 mode `120000` 跟踪指向 `../README.mbt.md`（macOS 与 Ubuntu 均原生支持）；同时校验软链目标与字节一致性可同时拦截断链、缺失、错链以及被普通文件副本覆盖导致的静默漂移。
- **证据位置**：`evidence/d0/baseline-env.txt`（`120000 ... src/README.mbt.md`）、`evidence/d0/scripts-baseline-repro.txt`、`scripts/update-mbti.sh`（L23）。
- **被否的替代方案**：仅依赖 `moon test ./src README.mbt.md` 隐式运行（若副本未同步更新但旧 doctest 仍能编译通过，则漂移被静默放过）。
- **若它错了的返工后果**：仅需微调 `scripts/ci.sh` 检查逻辑。

### D-04：`README.mbt.md` 联合示例升级与 `src/headless_test.mbt` 100k 跨模块联合零泄漏压测

- **结论**：
  1. `README.mbt.md` 更新包与门面表（57 个子包公开符号 + `FenwickSizes` + `version()`）、符号消歧说明（指向 `@reconcile::validate_reorder_info`）与精简清晰的 `mbt check` 端到端联合示例（串联 `FenwickSizes`、`SpanMaxTree::query_max`、`TreeKeyProjection`、`KeyedReconciler` 拒批自愈、`MainAxisFitPolicy`、新增 `@utf16` 算子与零泄漏 `owner.dispose()`）。
  2. `src/headless_test.mbt` 在原有 100k 集成与 200 轮长稳测试之外，新增专项跨端联合集成压测：构造 `100,000` 节点 `TreeKeyProjection` 并调用 `expand_all()`（验证 `rt.diagnostics().active_scopes` 仅增加投影自身 1 个作用域、零逐行子作用域），配合 `FenwickSizes` 定位视口窗口 `[vis_start, vis_end)`、`SpanMaxTree::query_max` 查询屏外上占位 `[0, vis_start)` 与下占位 `[vis_end, total)` 最大跨度，并将可见窗口键序列喂入 `KeyedReconciler` 执行视口滚动滑动、同批删插保活与 `DuplicateKey` 拒批后自动游标自愈，最后销毁 `owner` 断言 `key_tree.diagnostics().is_clean()`、`reconciler.diagnostics().is_clean()` 与 `rt.diagnostics().is_clean()` 全为真。
- **理由**：文档示例保持精简可读同时在三后端真实编译执行，100k 大规模联合压测放在黑盒测试文件便于详尽断言作用域增量与上下占位区间精确值。
- **证据位置**：`README.mbt.md`（L14-L188）、`src/headless_test.mbt`（L289-L869）。
- **被否的替代方案**：把 100k 循环压测直接写进 `README.mbt.md`（损害 README 作为入口文档的可读性）。
- **若它错了的返工后果**：局部调整测试或文档示例。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与预设分支 | 退休里程碑 |
|---|---|---|---|---|---|
| `R-01` | **已退休** | MoonBit 1.0 `pub type FenwickSizes = @fenwick.FenwickHeights` 是否支持构造器/方法调用，以及将根门面 `validate_reorder_info` 切至 `@reconcile` 是否与 45+ 组退化矩阵兼容且 `--deny-warn` 零警告 | `D-01` | 立项期义务：已在隔离克隆上用真实 `moonc v1.0.0-rc2` 编译并运行 `./src` 全部测试（7/7 通过，`--deny-warn` 零警告，`evidence/d0/alias-and-reorder-exp.txt`） | `d0`（已退休） |
| `R-02` | **已退休** | `scripts/ensure-deps.sh` 的陈旧 `*/_build/*` 软链自愈与 `scripts/ci.sh` 的 `src/README.mbt.md` 检查在混合路径（软链、真实目录、显式 `DELTA_DIR`、macOS/Linux `readlink`）下的行为是否无误报/漏检 | `D-02`、`D-03` | 已在 `M-02` 使用 POSIX `cd -P && pwd` + 无参数 `readlink` 实现，并通过隔离临时目录独立复验 12 类 `ensure-deps.sh` 场景 + 8 类 `ci.sh` README/格式故障场景与完整正向运行（`evidence/cycle-2/verifier-c2.txt`） | `M-02`（已退休） |
| `R-03` | **已退休** | 新增 `100,000` 节点 `TreeKeyProjection` + `SpanMaxTree::query_max` + `KeyedReconciler` 跨模块联合压测与加固后的脚本在 GitHub Actions `ubuntu-latest` 与 `macos-latest` 双平台三后端的耗时、内存与通过性 | `D-02`、`D-03`、`D-04` | 已在 `M-02` 完成本地三后端压测（冷运行 5s），并在 `M-03` 推送 `origin main`（`9ac7acb75eeb352d1723039e412b507e30836aaa`）后独立核验 GitHub Actions `CI` run `50037115515` 之 `check (ubuntu-latest)`（`45s`）与 `check (macos-latest)`（`52s`）双平台三后端各 `134/134` 全部 `success`（`evidence/cycle-3/verifier-c3.txt`） | `M-03`（已退休） |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：根门面全量重导出与符号统一）

- **类别**：A 类（既有门禁 + 确定性 `.mbti` 符号全集比对命令）
- **适用条件、应有结果与结束依据**：
  - 适用条件：5 个子包（`fenwick`、`reconcile`、`utf16`、`undo`、`overlay`）各自 `pkg.generated.mbti` 定义的全部公开值与类型。
  - 应有结果：`src/pkg.generated.mbti` 导出全部 57 个不重复子包符号 + `FenwickSizes` 别名（指向 `@fenwick.FenwickHeights`）+ `version()`（共 59 项，0 缺失）；`src/headless.mbt` 中 `validate_reorder_info` 来自 `@reconcile`；`bash scripts/ci.sh` 在 `native`/`js`/`wasm-gc` 三后端 `--deny-warn` 全绿，其中 `src/headless_test.mbt` 门面完备性测试与 45+ 组 `validate_reorder_info` 等价矩阵 100% 通过。
  - 结束依据：上述符号全集比对缺失数为 `0` 且 `bash scripts/ci.sh` 三后端通过。
- **人口的权威来源**：`src/{fenwick,reconcile,utf16,undo,overlay}/pkg.generated.mbti` 中所有 `// Values` 与 `// Types and methods` 公开声明，对照 `src/pkg.generated.mbti`。
- **信任基**：MoonBit 1.0 `moon info` / `moon check --deny-warn` / `moon test` 编译器与测试运行器；仓库既有 `scripts/ci.sh` 门禁。
- **未知即失败**：任何无法归类为「已在 `src/pkg.generated.mbti` 导出」的子包公开符号均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向对照为全部已导出的 49 个符号通过检查；负向对照已在基线切片中实测检出全部 8 个缺失子包符号与缺失 `FenwickSizes`（见 `evidence/d0/facade-symbol-audit.txt`）。
- **一次真实切片上的运行**（`evidence/d0/facade-symbol-audit.txt` & `evidence/d0/alias-and-reorder-exp.txt`）：
  - 实际处理成员数：57 个子包不重复符号（5 个子包全查）+ 1 个别名目标 = 58 项。
  - 基线切片计数：通过 `49`、失败（缺失）`9`（8 个子包符号 + `FenwickSizes`）、未知 `0`；另 `validate_reorder_info` 当前源为 `@fenwick`（待切 `@reconcile`）。
  - 实测单位成本：符号审计 `< 0.1s`；隔离克隆单后端 `./src` 编译+单测 `~1.5s`。

### 契约 C-02（对应核心目标 2：脚本自愈与 `src/README.mbt.md` 一致性门禁）

- **类别**：A 类（隔离临时目录正负向确定性脚本测试 + `bash scripts/ci.sh`）
- **适用条件、应有结果与结束依据**：
  - 适用条件：
    1. `scripts/ensure-deps.sh` 在 4 类输入场景下的行为：(a) 指向 `*/_build/*` 且含 `moon.mod` 的陈旧 `.deps/delta` 软链 -> 自动自愈指向合法同级 `delta`；(b) 正常同级 `delta` 软链 -> 幂等保持有效；(c) 非软链真实目录 `.deps/delta`（模拟 GitHub Actions checkout）-> 保持原目录不被覆盖；(d) 显式 `DELTA_DIR` -> 准确指向指定目录。
    2. `scripts/ci.sh` 对 `src/README.mbt.md` 一致性检查在 4 类场景下的行为：(a) 正常软链 `../README.mbt.md` -> 通过；(b) 缺失 `src/README.mbt.md` -> 退出非 0 并报清晰错误；(c) 断链或错链 -> 退出非 0；(d) 被替换为内容漂移的普通文件副本 -> 退出非 0。
  - 结束依据：上述全部 8 组正负向脚本验证（4 组 `ensure-deps.sh` + 4 组 `ci.sh` README 校验）全部符合预期，且真实工作树上 `bash scripts/ci.sh` 通过。
- **人口的权威来源**：`scripts/ensure-deps.sh` 与 `scripts/ci.sh` 的所有分支路径与 `.github/workflows/ci.yml` 的实际调用入口。
- **信任基**：macOS/Linux `bash`、`ln`、`readlink`、`cmp`、`moon` 工具链。
- **未知即失败**：任何测试场景退出码与预期不符或产生未预期路径（如残留 `*/_build/*`）均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向与负向故障注入各运行一次（负向在隔离副本中破坏 `.deps/delta` 或 `src/README.mbt.md`，确认新门禁明确失败/自愈，不污染主工作树）。
- **一次真实切片上的运行**（`evidence/d0/scripts-baseline-repro.txt`）：
  - 实际处理成员数：2 个目标脚本核心缺口（陈旧 `*/_build/*` 软链场景 + `src/README.mbt.md` 显式检查存在性）。
  - 基线切片计数：通过 `0`、失败 `2`（两项缺口均已稳定复现）、未知 `0`。
  - 实测单位成本：隔离临时目录脚本测试 `< 1s`。

### 契约 C-03（对应核心目标 3：文档示例、100k 跨模块联合压测与双平台远端 CI）

- **类别**：A 类（`bash scripts/ci.sh` 三后端全量测试 + GitHub Actions `ubuntu-latest` / `macos-latest` 双平台 CI + 改动边界与零 FFI 检查）
- **适用条件、应有结果与结束依据**：
  - 适用条件：完整仓库（含更新后 `README.mbt.md`、`src/README.mbt.md`、`src/headless_test.mbt` 新增 100k 联合压测），本地三后端（`native`、`js`、`wasm-gc`）及远端双平台（`ubuntu-latest`、`macos-latest`）。
  - 应有结果：
    1. `bash scripts/ci.sh` 在干净克隆上三后端 `--deny-warn` 全绿，零警告、`.mbti` 零漂移、`.deps/delta` 零污染、全仓 `grep -rn 'extern "' src/` 为空。
    2. 100k 跨模块联合压测断言通过：`TreeKeyProjection` 100,000 节点 `expand_all()` 新增子 `OwnerScope` 数为 `0`（仅 1 个投影根作用域）、`SpanMaxTree::query_max` 上下占位区间极值精确、`KeyedReconciler` 视口切片滚动与 `DuplicateKey` 拒批自愈无误杀、`owner.dispose()` 后三层诊断均 `is_clean() == true`。
    3. 变更边界检查：`git diff --name-only <基线>..HEAD` 仅限 `src/moon.pkg`（如有）、`src/headless.mbt`、`src/pkg.generated.mbti`、`src/headless_test.mbt`、`README.mbt.md`、`scripts/ensure-deps.sh`、`scripts/ci.sh` 及 `docs/headless-v2-facade-and-ci/`（不改 5 个子包源码、不触 `.deps/delta`）。
    4. 推送 `origin main` 后，GitHub Actions `CI` workflow 对最新 `HEAD` 的 `ubuntu-latest` 与 `macos-latest` 作业均达到 `conclusion == "success"`。
  - 结束依据：上述 4 项全部满足。
- **人口的权威来源**：全仓 `src/**/moon.pkg` 全部包 + `README.mbt.md` × `{native, js, wasm-gc}` 三后端 × `{本地干净克隆, GitHub Actions ubuntu-latest, GitHub Actions macos-latest}`。
- **信任基**：MoonBit 1.0 工具链、Node.js 运行时、GitHub Actions `.github/workflows/ci.yml` 门禁。
- **未知即失败**：任一后端、任一平台作业未完成或非 `success`，或出现未解释告警/脏文件，均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向对照已在基线运行全量 `bash scripts/ci.sh`（133/133 通过）与确认远端最新 CI run `50032077925` 成功；负向对照通过 `C-01`/`C-02` 的缺失符号与破坏 `src/README.mbt.md` 验证门禁可拒绝失败。
- **一次真实切片上的运行**（`evidence/d0/ci-baseline.txt`）：
  - 实际处理成员数：全仓 6 个包 + `README.mbt.md` × 3 后端（133 tests/backend = 399 test executions）+ 远端双平台矩阵查询。
  - 基线切片计数：基线通过 `133/133` × 3 后端（新增 v2 文档示例与 100k 联合压测待实现，对应 `REQ-4`/`REQ-5`/`REQ-6` 未闭合）、未知 `0`。
  - 实测单位成本：本地全量 `bash scripts/ci.sh` 冷运行 `~4.5s` / 热运行 `~1s`；远端 GitHub Actions 双平台约 `1m25s`。

## 6. 圈计划

### M-01（竖切片）：根门面全量重导出、`FenwickSizes` 别名与 `validate_reorder_info` 统一

- **状态**：`已完成`
- **可观察的结果**：
  1. `src/headless.mbt` 完整重导出 5 个子包全部 57 个不重复公开符号（补齐 `TreeKeyProjection`、`MainAxisFitPolicy` 与 6 个 `@utf16` 算子）、提供 `pub type FenwickSizes = @fenwick.FenwickHeights`、并将 `validate_reorder_info` 切至 `@reconcile::validate_reorder_info`。
  2. `bash scripts/update-mbti.sh` 生成干净的 `src/pkg.generated.mbti`，符号全集审计缺失数为 `0`。
  3. `src/headless_test.mbt` 门面完备性测试显式覆盖全部新增导出符号（含 `SpanMaxTree::query_max` 与 `FenwickSizes` 方法调用），且 45+ 组 `validate_reorder_info` 等价矩阵在 `@fenwick`、`@reconcile`、`@headless` 上 100% 通过。
  4. `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 全绿，且变更严格限于 `src/headless.mbt`、`src/pkg.generated.mbti`、`src/headless_test.mbt`（不改 5 子包）。
- **覆盖的 Task 要求**：`REQ-1`、`REQ-5`（门面完备性部分）、`REQ-6`（边界与本地门禁部分）
- **前置里程碑**：无（首个竖切片里程碑）
- **验收命令**：
  - `bash scripts/ci.sh`
  - 5 子包 vs 根包 `.mbti` 符号全集审计（缺失数必须为 `0` 且含 `FenwickSizes`）
  - `git diff --name-only 6ab398bea2060b1470d6ef2294f9233ca7fd41a9..HEAD` 边界与 `grep -rn 'extern "' src/` 零 FFI 检查
- **退休的风险**：无（`R-01` 已在 `d0` 退休）
- **进度量**：`未闭合编号要求数(down)`（初值 `6`，`M-01` 完成后降至 `5`：`REQ-1` 闭合）
- **估算圈数及依据**：`1 圈`（依据 `Q-02` 实测工作者 ~4m/步、验收者 ~2m/圈，本步改动仅 3 文件且 `d0` 已验证编译通过）
- **量反映不了的完成条件**：`src/headless.mbt` 注释准确说明 `validate_reorder_info` 指向 `@reconcile` 高性能无 `Map` 分配版本；未改动 5 个子包。
- **初始步划分**：
  - `M-01.1`：修改 `src/headless.mbt`，运行 `bash scripts/update-mbti.sh`，扩展 `src/headless_test.mbt` 门面完备性测试并验证 45+ 组 `validate_reorder_info` 等价矩阵，运行 `bash scripts/ci.sh` 全绿并提交检查点。

### M-02：脚本自愈与 README 一致性门禁加固、文档更新与 100k 跨模块联合集成压测

- **状态**：`已完成`
- **可观察的结果**：
  1. `scripts/ensure-deps.sh` 自动检测并自愈指向 `*/_build/*` 的陈旧 `.deps/delta` 软链，并在隔离临时目录通过 4 类场景（陈旧 `*/_build/*` 软链自愈、正常同级软链、非软链真实目录、显式 `DELTA_DIR`）正负向验证。
  2. `scripts/ci.sh` 增加 `src/README.mbt.md` 一致性显式检查与 `moon fmt --check ./src README.mbt.md`，在隔离临时副本中对缺失、断链/错链、内容漂移 3 类故障均明确报错非 0 退出，正常状态通过。
  3. `README.mbt.md`（同步 `src/README.mbt.md`）更新包汇总表、符号消歧说明与 `mbt check` 端到端联合示例（覆盖 `FenwickSizes`、`SpanMaxTree::query_max`、`TreeKeyProjection`、`KeyedReconciler` 拒批自愈、`MainAxisFitPolicy`、新增 `@utf16` 算子与零泄漏）。
  4. `src/headless_test.mbt` 新增 100k 节点 `TreeKeyProjection`（`expand_all()` 零逐行作用域）+ `SpanMaxTree::query_max` 上下占位区间 + `KeyedReconciler` 视口窗口滑动与拒批自愈联合压测，销毁 `owner` 后三层诊断均 `is_clean() == true`。
  5. `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 全绿。
- **覆盖的 Task 要求**：`REQ-2`、`REQ-3`、`REQ-4`、`REQ-5`（100k 联合压测部分）、`REQ-6`（边界与本地门禁部分）
- **前置里程碑**：`M-01`
- **验收命令**：
  - `bash scripts/ci.sh`
  - 隔离临时目录脚本正负向验证（`ensure-deps.sh` 4 场景 + `ci.sh` README 一致性 4 场景）
  - `git diff --name-only 6ab398bea2060b1470d6ef2294f9233ca7fd41a9..HEAD` 边界检查与零 `extern` FFI 检查
- **退休的风险**：`R-02`
- **进度量**：`未闭合编号要求数(down)`（从 `5` 降至 `1`：`REQ-2`、`REQ-3`、`REQ-4`、`REQ-5` 全部闭合，仅余 `REQ-6` 远端双平台 CI）
- **估算圈数及依据**：`1 圈`（脚本改动约 40 行、README 与 100k 压测约 180 行，均在单次工作会话可控范围内；与 `Q-02` 单步 ~4-5m 体量一致）
- **量反映不了的完成条件**：`R-02` 全部 4 类 `ensure-deps.sh` 与 3 类 `ci.sh` README 负向故障注入证据留存于 `evidence/cycle-2/`；`src/README.mbt.md` 仍为指向 `../README.mbt.md` 的有效符号链接。
- **初始步划分**：
  - `M-02.1`：升级 `scripts/ensure-deps.sh` 与 `scripts/ci.sh` 并完成隔离目录正负向验证；更新 `README.mbt.md` 与 `src/headless_test.mbt` 100k 联合集成压测；运行 `bash scripts/update-mbti.sh` 与 `bash scripts/ci.sh` 三后端全绿并提交检查点。

### M-03：推送 `origin main` 与 GitHub Actions 双平台 CI 最终闭环

- **状态**：`已完成`
- **可观察的结果**：
  1. 将已通过 `M-01` 与 `M-02` 独立验收的 `main` 提交推送至 `origin main`（先确认 `git fetch origin` 无分叉冲突）。
  2. 触发并等待 GitHub Actions `CI` workflow 对推送 `HEAD` 的 `ubuntu-latest` 与 `macos-latest` 两个矩阵作业全部完成且结论均为 `success`。
  3. 验收者在 `origin/main` 干净克隆上复验 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 三后端全绿、全仓零 `extern` FFI、`.deps/delta` 零污染、改动边界合规及全部 `C-01..C-03` 终态成立。
- **覆盖的 Task 要求**：`REQ-6`（全量远端双平台 CI 闭环）及核心目标 1、2、3 终验
- **前置里程碑**：`M-02`
- **验收命令**：
  - `gh run list --branch main --commit <HEAD> --workflow CI` & `gh run view <run_id> --json conclusion,jobs`（确认 `ubuntu-latest` 与 `macos-latest` 均为 `success`）
  - `origin/main` 干净克隆：`DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`
- **退休的风险**：`R-03`
- **进度量**：`未闭合编号要求数(down)`（从 `1` 降至 `0`：`REQ-6` 闭合）
- **估算圈数及依据**：`1 圈`（推送 + 等待远端 CI ~1.5–2m + 干净克隆终验 ~2m，参考 `Q-01`/`Q-02` 最终圈实测 ~3–5m）
- **量反映不了的完成条件**：推送的 commit 与 `origin/main` 完全一致且双平台 CI 对应同一 commit SHA。
- **初始步划分**：
  - `M-03.1`：确认工作区干净且 `bash scripts/ci.sh` 通过，推送 `main` 至 `origin main`，轮询并等待对应 commit 的 GitHub Actions `CI` workflow（`ubuntu-latest` 与 `macos-latest`）双平台全绿，保存远端 CI 证据。

## 7. 估算与硬预算

- **预计总圈数**：`C = 3`（对应 `M-01`、`M-02`、`M-03` 各 1 圈）。
- **单位成本与估算依据**：
  - 引用同仓库前序任务 `Q-02`（`docs/fenwick-utf16-undo-overlay-parity/retro.md` 终态总结）实测值：工作者平均每步 `~4.25 分钟` 墙钟，验收者平均每圈 `~2.25 分钟` 墙钟，独立评审 `~2 分钟`，复评频率 `0/4`；以及本任务 `d0` 实测 `bash scripts/ci.sh` 冷运行 `~4.5s` / 热运行 `~1s`、远端双平台 GitHub Actions CI `~1m25s`。
  - 预计总活动墙钟：立项与评审 ~6m + 3 圈执行（3 × ~6.5m ≈ 20m）≈ `~26 分钟`。
  - **假设**：无隐藏的跨平台脚本兼容性或 wasm-gc 100k 性能异常导致返工；若 `M-02` 验收未一次通过或 `M-03` 远端双平台出现平台专有失败，则在对应圈复核估算。
  - **下一次核对点**：`cycle 1`（`M-01` 验收结束时核对实际步长与单位成本）。
- **硬预算**（来源：Task「价值判断」）：
  - **付费验证上限**：`0 美元`；当前已用量：`0 美元`。
  - **残余容忍**：`0`（不随估算调整）。
