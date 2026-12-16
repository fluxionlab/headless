# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02 | @fenwick::validate_reorder_info 与 @reconcile::validate_reorder_info 在少量边界校验上存在细微差异（@fenwick 校验 affected_range 与 moved_count>0&&length==0，@reconcile 校验 moved_count<0 与 canonical limit<=0）。根门面重导出 @fenwick::validate_reorder_info 合理，建议在 src/headless.mbt 注释与 README.mbt.md 明确注明该符号指向 @fenwick 实现，需 @reconcile 专用版本时可直接导入 fluxionlab/headless/reconcile。 | note | |
| N-02 | d0 | note | C-01 | MoonBit moon info 对 pub using 函数在 src/pkg.generated.mbti 的 Values 段生成 pub fn，而对 pub using 类型在 Type aliases 段生成 pub using @<subpkg> {type <TypeName>}（参见 .deps/delta/src/pkg.generated.mbti）。M-01 与验收阶段的 49/49 符号覆盖校验脚本须同时解析这两类行；静态无 FFI 检查建议使用词边界 \bextern\b 并同时覆盖 src/moon.pkg、src/headless.mbt 与 src/headless_test.mbt，避免注释词 external 误报。 | note | |
| N-03 | d0 | note | D-04 | M-02 综合集成测试（REQ-05）除四角翻转与负坐标副屏钳制外，建议通过 @headless.OverlayPlacement::all() 覆盖全部 12 方位并断言 arrow_in_overlap；200 轮长稳回归（REQ-06）中每轮临时创建的 RxList/RxSet/KeyedReconciler/TreeProjection/UndoStack 须全部挂靠当轮子 OwnerScope，确保每轮销毁后不仅三模块诊断归零，外层 rt.diagnostics().is_clean() 亦逐轮归零。 | note | |
| N-04 | d0 | note | C-03 | M-03 独立干净克隆（git clone --no-hardlinks /Users/draco/Work/fluxionlab/headless/main <tmp>）内部 origin 指向本地主仓路径，校验本地与 GitHub 远端对齐（HEAD == origin/main）须在主仓 /Users/draco/Work/fluxionlab/headless/main 执行（git fetch origin && git rev-parse HEAD 与 origin/main 对比），再核对干净克隆 HEAD == 主仓 HEAD == gh run view headSha。 | note | |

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
