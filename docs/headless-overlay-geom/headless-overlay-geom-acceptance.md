# headless-overlay-geom 验收记录

> 当前阶段：首次立项已通过（Round D0），准备进入 Cycle 1（`M-01-S1`）。

## 未闭合缺陷

无（尚未开始实现）。

## 根因与范围

无（尚未开始实现）。

## 下一步要达成的结果

- **对应里程碑与步**：`M-01` / `M-01-S1`（竖切核心：零外部依赖值类型 + 12 方位翻转/最大空间择优/负坐标钳制/指示箭头定位核心实现与单测，退休 `R-01`、`R-02`）。
- **要成立的不变量与输入范围**：
  1. **零外部依赖与值类型净化不变量（`REQ-01` / `D-01`、`D-02`、`D-05`）**：
     - `src/overlay/moon.pkg` 零外部包依赖，`src/overlay/` 全源码零 `extern` FFI。
     - 公开类型 `OverlayRect`、`OverlaySize`、`OverlayEdges`、`OverlayPlacement`（12 变体）、`FlipAxisPolicy`（4 变体）、`OverlayLayoutResult` 与公开函数 `sanitize_finite`、`sanitize_non_negative`、`compute_overlay_layout`、`compute_overlay_layout_for_point` 全部经 `bash scripts/update-mbti.sh` 导出至已跟踪的 `src/overlay/pkg.generated.mbti`。
     - 任意构造入参含 `NaN`、`+Infinity`、`-Infinity`、负宽高、负边距、`-0.0` 或大坐标溢出（如 `x = 1e308, w = 1e308`）时，输出实例所有 `Double` 字段有限、无 `NaN`/无 `-0.0`、`Eq` 自反性恒成立。
  2. **主轴翻转、最大空间择优与 `max_size` 不变量（`REQ-02` / `D-03`）**：
     - 覆盖全部 12 方位与 `FlipAxisPolicy` 全部 4 种变体；首选主轴侧不足且策略允许时，若对侧可用空间严格大于首选侧则翻转（`flipped_main = true`），平局保持首选侧（`flipped_main = false`）。
     - 两侧均放不下时选择可用空间更大的一侧，输出所选侧最大可用宽高 `max_size` 且 `rect` 宽高与 `min(req, max_size)` 一致。
  3. **交叉轴翻转、非对称安全边距与多屏负坐标钳制不变量（`REQ-03` / `D-03` / `R-01`）**：
     - 非对称 `OverlayEdges`（含超量边距总和大于视口宽高的退化场景）下安全区间非负且零溢出（大坐标下不因浮点舍入倒置 `safe_max < safe_min`）。
     - 多显示器负坐标视口（如 `(-1920.0, -1080.0, 1920.0, 1080.0)`）与跨零点视口（如 `(-960.0, -540.0, 1920.0, 1080.0)`）下最终 `rect` 严格位于安全视口内，绝不将合法负坐标误拉回 `(0.0, 0.0)`；`±1e308` 与亚正规数输入零 `NaN`/零 `±Infinity`。
  4. **指示箭头局部坐标不变量（`REQ-04` / `D-04` / `R-02`）**：
     - 垂直主轴取交叉轴 X、水平主轴取交叉轴 Y；存在非空重叠投影时 `arrow_in_overlap == true` 且 `arrow_offset` 严格落在浮层局部重叠投影区间 `[local_lo, local_hi]` 与 `[0.0, out_cross]` 内（含 `arrow_padding > overlap_width`、零面积点锚定、宽锚点部分重叠与负坐标场景，无 `-1e-16`/`-0.0` 越界）；无重叠时 `arrow_in_overlap == false` 且 `arrow_offset` 有限并钳制于 `[0.0, out_cross]`。
- **判定标准与完成条件**：
  - 全部变更严格限定在 `src/overlay/` 与 `docs/headless-overlay-geom/`（不触碰 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包或 `.deps/delta`）。
  - `src/overlay/pkg.generated.mbti` 已由 `bash scripts/update-mbti.sh` 生成并执行 `git add`。
  - `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 零警告 100% 通过。
  - `R-01` 与 `R-02` 均在三后端单测中有实测通过证据，证据归档于 `docs/headless-overlay-geom/evidence/cycle-1/`。
  - 已留下检查点提交并推送 `origin headless-overlay-geom`，在设计文档将 `M-01` 标为 `待审`，并在本文末尾提交「工作者提案」。
- **下一圈（Cycle 1）可二元判定预期**：
  1. 独立验收者在代码检查点的干净克隆上运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 退出码 `0`（三后端 `--deny-warn` 全绿、`.mbti` 零漂移、`.deps/delta` 零污染），且目录边界检查 0 越界、`src/overlay/` 零外部包依赖与零 `extern` FFI。
  2. `M-01` 单测在三后端 100% 通过并覆盖 `R-01`（副屏负坐标 `(-1920, -1080, 1920, 1080)`、跨零点视口、超量非对称 `OverlayEdges`、`±1e308` 与亚正规数）与 `R-02`（`arrow_padding > overlap_width`、零面积点锚定、部分重叠、无重叠及精确上下界断言），具备退休 `R-01`、`R-02` 的实测证据。
  3. 负向资格化检验（至少涵盖 `NaN` 漏净化、负坐标归零、两侧溢出不选较大侧或箭头越出重叠区间）能被 `src/overlay` 单测或门禁在三后端拒绝。
- **预计投入**：工作者 `M-01-S1` 约 `4–5 分钟`，验收者 Cycle 1 约 `2–3 分钟`（含干净克隆复验与负向资格化）。

## 门禁

- **当前应红（未实现）**：
  - `test -f src/overlay/moon.pkg && test -f src/overlay/pkg.generated.mbti`（当前无 `src/overlay/`）
- **完成应绿**：
  - `bash scripts/ci.sh`（退出码 `0`，`native` / `js` / `wasm-gc` 三后端 `--deny-warn` 全绿、`.mbti` 零漂移、`.deps/delta` 零污染）
  - `! grep -nE '\b(import|extern)\b' src/overlay/moon.pkg src/overlay/*.mbt`（零外部包依赖与零 FFI，按账本 `N-01` 采用词边界避免误报注释中的 `external`）
  - `test -z "$(git diff --name-only $(git merge-base origin/main HEAD)...HEAD | grep -vE '^(src/overlay/|docs/headless-overlay-geom/)')"`（目录边界 0 越界）
- **不得退化**：
  - 既有 39 项三后端测试（`src/fenwick/`、`src/utf16/`、`src/undo/` 及根包测试）100% 通过且零改动。

## 工作者提案

- **对应步与检查点提交**：`M-01-S1`；代码提交 `1ab92034313da20903050a5b7a7de5b4a4924e34`（`1ab9203`），已推送至 `origin headless-overlay-geom`，并在设计文档将 `M-01` 标为 `待审`。
- **本步完成内容**：
  1. 在 `src/overlay/` 建立零外部包依赖纯 MoonBit 包：
     - `src/overlay/moon.pkg`（零依赖，仅说明注释，无 `import`/`extern`）。
     - `src/overlay/sanitize.mbt`：实现 `sanitize_finite`、`sanitize_non_negative` 及内部防溢出/归一化辅助（含 `clamp_finite`、`clamp_finite_span` 对 `1.5 * 2^971` ULP 边界和 `MAX_FINITE_DOUBLE` 溢出保护、`saturating_add_non_negative`、`finite_non_neg_diff`）。
     - `src/overlay/types.mbt`：实现 6 个公开类型 `OverlayPlacement`（12 变体及 `all`/`flip_main`/`flip_cross`/`is_vertical_main`/`is_horizontal_main`）、`FlipAxisPolicy`（4 变体及 `allows_main`/`allows_cross`）、`OverlaySize`、`OverlayEdges`、`OverlayRect`、`OverlayLayoutResult`，全部派生 `Eq`/`Debug`（枚举含 `Hash`），`priv` 字段 + 构造期净化根除 `NaN`/`±Infinity`/负宽高/负边距/`-0.0`。
     - `src/overlay/layout.mbt`：实现 `compute_overlay_layout` 与 `compute_overlay_layout_for_point`，严格按 `D-03`/`D-04` 实现非对称与超量 `OverlayEdges` 安全视口内缩、主轴碰撞翻转与两侧溢出最大空间择优（平局保首选侧）及 `max_size` 输出、交叉轴对齐/翻转、多显示器负坐标与跨零点精确钳制、以及指示箭头重叠投影交集局部坐标 `arrow_offset` 与 `arrow_in_overlap`。
     - 运行 `bash scripts/update-mbti.sh` 生成并跟踪 `src/overlay/pkg.generated.mbti`。
  2. 编写白盒测试 `src/overlay/overlay_wbtest.mbt`（4 项）与黑盒测试 `src/overlay/overlay_test.mbt`（7 项），覆盖 `REQ-01..REQ-04` 及 `R-01`（负坐标副屏 `(-1920, -1080, 1920, 1080)`、跨零点 `(-960, -540, 1920, 1080)`、超量非对称 `OverlayEdges`、`1e308 + 1e308` 溢出边距、`1e16` ULP 倒置防护、`±1e308` 与亚正规数）和 `R-02`（`arrow_padding > overlap_width`、零面积负坐标点锚定、水平主轴宽锚点部分重叠、非二次幂小数坐标舍入边界、无重叠退化与精确上下界断言）。
  3. 全量验证：`bash scripts/ci.sh` 在 `native`/`js`/`wasm-gc` 三后端 50/50（含 `src/overlay` 11/11）零警告全绿、`.mbti` 零漂移、`.deps/delta` 零污染；零外部依赖与零 FFI 扫描 0 匹配；目录边界检查 0 越界。证据已归档于 `docs/headless-overlay-geom/evidence/cycle-1/m01-s1-verification.txt`。
- **实际投入**：约 4 分钟墙钟（符合预计 `4–5 分钟`）。
- **对照预期的完成情况**：
  - 预期 1（三后端 CI 全绿、`.mbti` 零漂移、零依赖/零 FFI、0 越界）：已就绪，待验收者在 `1ab9203` 干净克隆上独立复验。
  - 预期 2（`M-01` 三后端单测 100% 通过并覆盖 `R-01`、`R-02`）：已通过（11 项 `src/overlay` 单测 × 3 后端全绿），待验收者复验并退休 `R-01`、`R-02`。
  - 预期 3（负向资格化检验）：单测对 `NaN`/`-0.0`、负坐标不归零、两侧溢出择优与 `max_size`、以及 `arrow_offset` 严格落在 `[local_lo, local_hi]` 均有精确断言，待验收者执行负向变异验证。
- **进度量的本步值及来源**：当前为 `remaining-milestones(down)`，`M-01` 已标 `待审`；若验收者核验通过 `M-01` 并标 `已完成`，进度量将由 `3` 降至 `2`（来源：设计文档 §6 圈计划表）。
- **下一步提案及理由**：验收通过 `M-01` 并退休 `R-01`、`R-02` 后，进入 `M-02-S1`（补齐 `REQ-05` 全量 12 方位 × 四角/四边穷举矩阵、全部 4 种 `FlipAxisPolicy` 对照、2,000+ 组固定确定性种子随机模糊不变量与全量极端数值对抗测试）。
- **复评或换量提案**：无需复评，无需换量（`D-01..D-05` 全部按设计一次落地无证伪，进度量与估算准确）。
- **向主 agent 提过的问题及得到的回答**：无（Task 与设计文档口径清晰完整）。
