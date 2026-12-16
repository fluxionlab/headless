# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02 | @fenwick::validate_reorder_info 与 @reconcile::validate_reorder_info 在少量边界校验上存在细微差异（@fenwick 校验 affected_range 与 moved_count>0&&length==0，@reconcile 校验 moved_count<0 与 canonical limit<=0）。根门面重导出 @fenwick::validate_reorder_info 合理，建议在 src/headless.mbt 注释与 README.mbt.md 明确注明该符号指向 @fenwick 实现，需 @reconcile 专用版本时可直接导入 fluxionlab/headless/reconcile。 | note | |
| N-02 | d0 | note | C-01 | MoonBit moon info 对 pub using 函数在 src/pkg.generated.mbti 的 Values 段生成 pub fn，而对 pub using 类型在 Type aliases 段生成 pub using @<subpkg> {type <TypeName>}（参见 .deps/delta/src/pkg.generated.mbti）。M-01 与验收阶段的 49/49 符号覆盖校验脚本须同时解析这两类行；静态无 FFI 检查建议使用词边界 \bextern\b 并同时覆盖 src/moon.pkg、src/headless.mbt 与 src/headless_test.mbt，避免注释词 external 误报。 | note | |
| N-03 | d0 | note | D-04 | M-02 综合集成测试（REQ-05）除四角翻转与负坐标副屏钳制外，建议通过 @headless.OverlayPlacement::all() 覆盖全部 12 方位并断言 arrow_in_overlap；200 轮长稳回归（REQ-06）中每轮临时创建的 RxList/RxSet/KeyedReconciler/TreeProjection/UndoStack 须全部挂靠当轮子 OwnerScope，确保每轮销毁后不仅三模块诊断归零，外层 rt.diagnostics().is_clean() 亦逐轮归零。 | note | |
| N-04 | d0 | note | C-03 | M-03 独立干净克隆（git clone --no-hardlinks /Users/draco/Work/fluxionlab/headless/main <tmp>）内部 origin 指向本地主仓路径，校验本地与 GitHub 远端对齐（HEAD == origin/main）须在主仓 /Users/draco/Work/fluxionlab/headless/main 执行（git fetch origin && git rev-parse HEAD 与 origin/main 对比），再核对干净克隆 HEAD == 主仓 HEAD == gh run view headSha。 | note | |
| B-01 | c0 | blocking | C-01 | moon.mod 设置 source=src 导致仓库根目录 README.mbt.md 不在任何包内，scripts/ci.sh 传入 README.mbt.md 被 moon check/test 静默跳过（基线 82 项从未编译或运行 README doctest），违反固定约束 4 且使 REQ-03 无法真实确立。 | closed | c0: review-c0 运行期复评批准按上游 .deps/delta 惯例在根包 src/ 新增相对符号链接 src/README.mbt.md -> ../README.mbt.md（git mode 120000），同步修订 D-03/D-06/C-01、M-01 完成条件与验收记录门禁，增加三后端实际执行校验与符号链接模式校验，并在独立克隆完成正/负对照实测（evidence/cycle-1/review-c0-symlink-probe.txt）。 |

---

## Round D0 独立评审结论（首次立项的评审）

- **结论**：**`通过`**（四个评审条件全部成立；0 项阻塞问题、4 项非阻塞注意事项 `N-01..N-04`）。
- **四条件逐项核验**：
  1. **无未反驳阻塞问题（概念 6）**：成立。亲自核验 `D-01..D-06` 与 Task 核心目标 1–3、`REQ-01..REQ-08`、`docs/agent-project-profile.md`、`docs/l2-architecture-and-seam-contract.md` 及队列 `docs/headless/headless.md`（Q-05 正文）完全一致；亲自核验五大子包 `pkg.generated.mbti` 共 49 个不重复公开符号（21 类型 + 28 函数）且仅 `validate_reorder_info` 存在唯一同名冲突；对照 `.deps/delta/src/moon.pkg`、`.deps/delta/src/facade.mbt` 与 `.deps/delta/src/pkg.generated.mbti` 确认 `pub using` 重导出（含 `pub(all) enum` 构造器访问）在当前 MoonBit 1.0 工具链下为标准惯用法；对照 `src/fenwick/fenwick_test.mbt`（`100_000` 项）与 `src/reconcile/*_adversarial_test.mbt`（`200` 轮）确认既有子包测试已在三后端 `< 1s` 内运行同等级规模，验证 `D-04` 方案可行。发现 4 项非阻塞实现/校验提示已记入 `N-01..N-04`。
  2. **验收契约与编号要求确立方式完整**：成立。核心目标 1–3 分别对应 `C-01`、`C-02`、`C-03`，字段齐全（适用条件/应有结果/结束依据、人口权威来源、信任基、未知即失败、残余容忍 `0` 与 Task「价值判断」一致、资格化方式、真实切片运行与单位成本）；全部阻塞编号要求 `REQ-01..REQ-08` 均写明确定性确立方式且无取舍。
  3. **真实切片运行、单位成本、估算与硬预算分离**：成立。独立复跑 `bash scripts/ci.sh` 验证基线 `74e3cb8183a68f2124080c15575b6153c5c9511d` 在 `native`/`js`/`wasm-gc` 三后端 `82/82` 全绿（暖缓存 `0.95s`）、`.deps/delta` 锁定 commit `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03` 干净且与 `.github/workflows/ci.yml` 一致；核实第 7 节引用同仓前置任务 `retro.md` 实测单位成本（工作者 `3.2–4.0 分钟/步`、验收者 `2.0 分钟/圈`、复评率 `0/3 = 0.0`、远端双平台 CI `44–54s`），`C = 3` 标注了假设与核对点，且与硬预算（付费上限 `0 美元`，已用 `0 美元`）明确分离。
  4. **风险清单与首个竖切里程碑**：成立。`R-01..R-03` 均写明不确定量、依赖决定、消除方式与预设分支并归属 `M-01..M-03`；按返工检验属于立项期义务的基线 CI、全符号普查、冲突定位、工具链/上游版本一致性及远端 CI 基线均已在 `d0` 实测退休；`M-01` 为端到端竖切片（5 子包根门面重导出 + `.mbti` 零漂移 + 三后端可执行 `README.mbt.md` 实战组合示例 + 退休 `R-01`）。
- **状态头与交接动作**：
  - 通过 `cycle.mjs` 设置 `status: 实现中`、`next-step: M-01-S1`。
  - 创建 `docs/headless-facade-and-acceptance/headless-facade-and-acceptance-acceptance.md`，写明 `M-01-S1` 的「下一步要达成的结果」、可二元判定预期（3 条）、预计投入与门禁。
  - 追加本轮记录到 `docs/headless-facade-and-acceptance/retro.md`。

---

## Cycle 1（review-c0）独立评审结论（运行期复评）

- **结论**：**`继续`**（批准冻结项修正请求；`B-01` 已通过直接修订 `D-03`/`D-06`/`C-01` 与 `M-01` 门禁闭合；快照已存 `evidence/snapshots/review-c0`；`cycle` 推进至 `1/4`，`next-step` 恢复为 `M-01-S1`）。
- **核心复评二问判定**：
  1. **当前完成条件是否仍能以有界工作达成？** **是。** 根因是 `moon.mod` 设置 `source = "src"` 导致仓库根目录不在任何包内，`scripts/ci.sh` 传入的根 `README.mbt.md` 被 `moon check`/`moon test` 静默跳过（基线 82 项从未编译或执行 `README.mbt.md`）。在根包 `src/` 内新增相对符号链接 `src/README.mbt.md -> ../README.mbt.md`（git mode `120000`）是与上游 `.deps/delta`（commit `6fe1334`）完全一致的单行有界方案，无需改动 `moon.mod`、`scripts/ci.sh`、`scripts/update-mbti.sh` 或五大子包。
  2. **按此继续推进是否仍是达成任务目标的合理投入？** **是。** 若不接入该符号链接，`REQ-03` 的三后端可执行示例将被静默跳过（且工作者草稿中的两处 `Ref::new` 弃用告警已在未接入链接时被隐藏），直接违反固定约束 4（「未知不冒充通过，失败不被隐藏」）；接入后在根包 `src/` 边界内即可零副本、全自动完成格式化、`--deny-warn` 类型检查与三后端真实执行。
- **独立复验与正/负对照证据**（`evidence/cycle-1/review-c0-symlink-probe.txt`，在独立 `/tmp` 克隆执行，未改动主工作树产品文件）：
  1. **基线确认**：`moon test -v --target native ./src README.mbt.md` 输出 `skipping path README.mbt.md because it is not a package in the current work context.`，确认未接入链接前 `README.mbt.md` 完全未执行。
  2. **正对照与工具链兼容**：新增 `src/README.mbt.md -> ../README.mbt.md`（并消除 `README.mbt.md` 草稿中 `Ref::new` 弃用告警）后：
     - `bash scripts/update-mbti.sh` 经 `moon fmt ./src` 跟随链接格式化 `README.mbt.md` 并完整保留符号链接（`git ls-files -s src/README.mbt.md` 为 `120000`，`readlink` 为 `../README.mbt.md`）；
     - `bash scripts/ci.sh` `[0/6]`–`[6/6]` 全绿，`native`/`js`/`wasm-gc` 三后端测试数均从 `82` 真实增至 `83`，`moon test -v ./src` 明确执行并 `ok` 通过 `README.mbt.md` 用例；
     - `git clone --no-hardlinks` 独立克隆完整保留 `120000` 符号链接且 `bash scripts/ci.sh` 全绿通过。
  3. **负对照 1（断言破坏）**：将 `README.mbt.md` 中 `assert_eq(@headless.version(), "0.1.0")` 改为 `"WRONG"` 后，`moon test --target native ./src` 精确在 `src/README.mbt.md:49` 报失败并拒绝通过。
  4. **负对照 2（告警注入）**：在 `README.mbt.md` 注入未使用变量后，`moon check --deny-warn --target native ./src` 精确在 `src/README.mbt.md:50` 报 `Error Warning [0002]` 并拒绝通过。
- **范围与约束核对**：
  - `src/README.mbt.md -> ../README.mbt.md` 严格位于根包 `src/` 目录下，不触碰 `src/{fenwick,reconcile,utf16,undo,overlay}/`、`moon.mod`、`scripts/` 或 `.deps/delta`，也不制造内容副本；符合核心目标 1、`REQ-03`、`REQ-07` 与固定约束 1/4。
  - 主 agent 未擅自答复冻结项修改，按「对话边界」与固定约束 6/8 先落盘状态并提请复评，合规。
- **已落盘修订与状态头更新**：
  - 修订前已存快照 `evidence/snapshots/review-c0`。
  - 已修订设计文档 `D-03`、`D-06`、`C-01`、第 6 节 `M-01` 计划与完成条件、以及第 7 节圈数估算（`C` 由 `3` 修订为 `4`，保留旧值 `3`）。
  - 已同步更新 `headless-facade-and-acceptance-acceptance.md`「下一步要达成的结果」（含 Cycle 2 可二元判定预期与预计投入）与「门禁」（新增符号链接 `120000` 校验与三后端 `moon test -v ./src` 真实执行 `README.mbt.md` 校验）。
  - 通过 `cycle.mjs` 执行 `cycle advance`、设置 `cycle: 1/4`、`next-step: M-01-S1`。
- **给主 agent 转述等待中 `M-01-S1` 工作者的结论**：
  - 批准在根包新增相对符号链接 `src/README.mbt.md -> ../README.mbt.md`（git mode `120000`），并已同步更新 `D-03`/`D-06`/`C-01` 与验收记录。
  - 请工作者按更新后的验收记录完成 `M-01-S1`（同时消除 `README.mbt.md` 中被真实编译暴露的任何 `--deny-warn` 警告），运行 `bash scripts/update-mbti.sh`、`bash scripts/ci.sh` 与三后端 `moon test -v ./src`（留存至 `evidence/cycle-2/` 或 `evidence/cycle-1/`），提交纯净检查点并填写「工作者提案」。
