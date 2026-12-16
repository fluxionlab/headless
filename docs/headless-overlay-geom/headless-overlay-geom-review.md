# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | C-01 | C-01 中 grep -nE 'import\|extern' 会在参照 src/utf16/moon.pkg 编写的注释 '// Zero external dependencies' 上误报命中 external（已在 src/utf16/ 实测复现）。建议验收门禁使用词边界匹配 grep -nE '\b(import\|extern)\b' src/overlay/moon.pkg src/overlay/*.mbt，并明确 #derive(Debug) 仅在生成的 pkg.generated.mbti 中引入标准库 moonbitlang/core/debug，不构成外部包依赖。 | note | |
| N-02 | d0 | note | D-03 | D-01/D-03 极端浮点细节提示：(1) 大坐标视口下 vp_min + pl 与 vp_max - pr 可能因 1 ULP 舍入出现倒置，实现时须显式保证 safe_max = max(safe_min, vp_max - pr) 与 safe_w = max(0.0, safe_max - safe_min)；(2) OverlayEdges::horizontal()/vertical() 在 left/right 接近 MAX_FINITE_DOUBLE 时应注意溢出保护或由调用方继续按 D-03 §1 的 is_inf 分支处理；(3) FlipAxisPolicy::None 与 Option::None 同名，在缺少预期类型上下文处使用 FlipAxisPolicy::None 限定。 | note | |
| N-03 | d0 | note | C-03 | M-03 合入 main 后的目录边界核验：一旦 PR 经 --merge 合入 origin/main 且 fetch 同步后，`$(git merge-base origin/main HEAD)...HEAD` 差异将为空；M-03 终验应以 mergeCommit 差异 `git diff --name-only <mergeCommit>^1..<mergeCommit>` 或 `gh pr view headless-overlay-geom --json files` 核验 0 越界文件，同时注意当前 origin/main 已因并行队列任务推进至 `1aa6904`，M-03 须按约定执行 `git fetch origin && git merge --no-edit origin/main`。 | note | |

---

## Round D0 独立评审结论（首次立项的评审）

- **结论**：**`通过`**（四个评审条件全部成立；0 项阻塞问题、3 项非阻塞注意事项 `N-01..N-03`）。
- **四条件逐项核验**：
  1. **无未反驳阻塞问题（概念 6）**：成立。核验 `D-01..D-05` 覆盖全部核心目标 1–3 与 `REQ-01..REQ-06`，与 `docs/agent-project-profile.md`、`docs/l2-architecture-and-seam-contract.md` 及队列文档 `Q-04` 正文一致；核实 MoonBit 1.0 中 `pub struct`（非 `pub(all)`，参照 `src/undo/pkg.generated.mbti` 的 `UndoDiagnostics`）确为对外只读字段、禁止包外构造，能从类型层杜绝 `NaN` 构造污染；核验 `D-03` 主轴最大空间择优、负坐标安全区间与 `D-04` 指示箭头重叠投影交集算法数学自洽。发现 3 项非阻塞实现/门禁提示已记入 `N-01..N-03`。
  2. **验收契约与编号要求确立方式完整**：成立。核心目标 1–3 分别对应 `C-01`、`C-02`、`C-03`，字段齐全（适用条件与结束依据、人口权威来源、信任基、未知即失败、残余容忍 `0` 与 Task「价值判断」一致、资格化方式、命令清单与切片实测）；`REQ-01..REQ-06` 均写明确定性确立方式。
  3. **真实切片运行、单位成本、估算与硬预算分离**：成立。独立复跑 `bash scripts/ci.sh` 复现 39/39 × 3 后端（`native`/`js`/`wasm-gc`）零警告全绿，核实 `evidence/d0/baseline.txt` 中 5 次暖缓存中位成本 `331 ms` 与冷启动 `2496 ms`、`.github/workflows/ci.yml` 双平台矩阵（`ubuntu-latest`/`macos-latest`）及 `docs/headless-fenwick-and-span/retro.md` 实测墙钟基准（工作者 `3.7 分钟/步`、验收者 `2.0 分钟/圈`、`0/3` 复评）；`C = 3` 标注了假设与每圈核对点，并与硬预算（付费上限 `0 美元`）清晰分离。
  4. **风险清单与首个竖切里程碑**：成立。`R-01`（多屏负坐标/超量非对称边距/`±1e308` 浮点边界）与 `R-02`（`arrow_offset` 极端圆角与舍入越界）均有明确消除方式与预设分支，按返工检验均局限于 `src/overlay/` 内部实现而非立项期阻塞义务，均排入 `M-01` 退休；`M-01` 为端到端竖切里程碑（值类型 + 12 方位翻转/最大空间择优/负坐标钳制/箭头定位 + `.mbti` + 三后端核心单测 + 退休 `R-01`/`R-02`）。
- **状态头与交接动作**：
  - 使用 `cycle.mjs` 将 `status` 设为 `实现中`，`next-step` 设为 `M-01-S1`。
  - 创建 `docs/headless-overlay-geom/headless-overlay-geom-acceptance.md` 并写明 `M-01-S1` 的「下一步要达成的结果」、可二元判定预期（3 条）、预计投入与门禁。
  - 追加本轮记录到 `docs/headless-overlay-geom/retro.md`。
