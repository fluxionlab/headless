# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02/D-03/C-02 | 在 M-02 隔离副本执行 scripts/ci.sh 的 src/README.mbt.md 负向故障注入时，应传入有效 DELTA_DIR 确保 [0/6] 依赖阶段通过，并断言非 0 退出与错误信息明确来自 README 一致性检查；ensure-deps.sh 自愈验证同时覆盖无合法候选时非 0 退出与相对路径 _build 软链。 | note | |
| N-02 | d0 | note | M-01/C-01 | 因 src/pkg.generated.mbti 仅展开 validate_reorder_info 函数签名而不标明重导出源包，M-01 自查与验收须按 C-01 显式核对 src/headless.mbt 中 validate_reorder_info 位于 pub using @reconcile 且已从 pub using @fenwick 移除。 | note | |
| N-03 | d0 | note | M-03 | 本任务直接在 main 执行且 M-03 要求本地 HEAD、origin/main 与远端双平台 CI 对应同一 commit SHA；M-01..M-03 期间保持 docs/headless-v2-facade-and-ci/ 未提交，待终态由主 agent 按队列接力条款统一提交并推送纯文档 record terminal status，避免 M-03.1 推送后再追加证据提交导致 HEAD 领先于 CI commit。 | note | |


## d0 首次立项评审结论：通过

- **评审结论**：`通过`（阻塞问题 `0`，注意事项 `3`：`N-01`..`N-03`，范围外发现 `0`）。
- **四条评审条件核验**：
  1. **无未反驳阻塞问题**：逐项核验 `D-01`..`D-04`、`R-01`..`R-03`、`C-01`..`C-03`、`M-01`..`M-03` 及队列 `docs/headless-v2/headless-v2.md` 之 `Q-03` 与「各项共同约定」，无冲突、无越界、无未验证关键技术主张。
  2. **验收契约与编号要求完备**：3 条核心目标各有对应 A 类验收契约（`C-01`、`C-02`、`C-03`），人口权威来源、信任基、未知即失败、残余容忍（`0`，与 Task「价值判断」完全一致）及资格化方式齐全；全部编号要求 `REQ-1`..`REQ-6` 均有明确确立方式与归属里程碑。
  3. **真实切片运行、单位成本与估算合规**：独立核实全部 5 个子包 `pkg.generated.mbti` 与 `src/pkg.generated.mbti`（确为 34 值 + 23 类型 = 57 不重复子包符号，当前缺 6 个 `@utf16` 函数 + 2 个类型 `TreeKeyProjection`/`MainAxisFitPolicy` + `FenwickSizes` 别名，且 `validate_reorder_info` 位于 `@fenwick`）、亲自运行基线 `bash scripts/ci.sh`（三后端 `133/133` 全绿）与 `moon fmt --check ./src README.mbt.md`（退出 0）、并在隔离克隆上独立复验 `pub type FenwickSizes = @fenwick.FenwickHeights`（`FenwickSizes::from_sizes`/`new` 及向 `FenwickHeights` 赋值）、`SpanMaxTree::query_max` 与 `pub using @reconcile { type TreeKeyProjection, validate_reorder_info }`（`--deny-warn` 零警告、`./src` `7/7` 通过、`moon info` 输出 `pub using @fenwick {type FenwickHeights as FenwickSizes}`）；核实第 7 节引用的 `Q-02` 实测单位成本（`docs/fenwick-utf16-undo-overlay-parity/retro.md`：工作者 ~4.25m/步、验收者 ~2.25m/圈、复评 0/4）与硬预算（`0 美元`）独立列明。
  4. **风险与竖切合规**：立项期义务 `R-01` 已通过真实编译器/单测实验退休；`R-02`（`M-02`）、`R-03`（`M-03`）均有明确消除方式与预设分支；`M-01` 为端到端可运行、可独立验收的首个竖切片（根门面 57+2 符号重导出 + `.mbti` 同步 + 完备性与 45+ 组等价矩阵测试 + 三后端 CI）。
- **状态头与交接动作**：已通过 `cycle.mjs` 将 `status` 更新为 `实现中`、`next-step` 更新为 `M-01.1`，并初始化 `headless-v2-facade-and-ci-acceptance.md` 的「下一步要达成的结果」与本轮 `retro.md`。
