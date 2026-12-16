# headless-overlay-geom 验收记录

> 当前阶段：Cycle 1 验收通过（`M-01` 已完成、`R-01`/`R-02` 已退休），准备进入 Cycle 2（`M-02` / `M-02-S1`）。

## 未闭合缺陷

无（Cycle 1 对代码检查点 `1ab92034313da20903050a5b7a7de5b4a4924e34` 的干净克隆复验、43,200 组极端对抗探测及 5 项负向资格化变异检验全部通过，发现 0 项实现缺陷与 0 项验证缺口）。

## 根因与范围

无未闭合缺陷。Cycle 1 独立复验记录见 `docs/headless-overlay-geom/evidence/cycle-1/acceptance-c1.txt`。

## 下一步要达成的结果

- **对应里程碑与步**：`M-02` / `M-02-S1`（全量测试矩阵、固定种子随机模糊不变量与极端对抗防御，覆盖 `REQ-05`）。
- **要成立的不变量与输入范围**：
  1. **12 方位 × 四角 × 四边穷举碰撞翻转矩阵**：
     - 覆盖 `OverlayPlacement::all()` 全部 12 个方位在视口四角（左上、右上、左下、右下）与四边（上、下、左、右）及中心开放区的碰撞求解；在正向视口与负坐标副屏视口下均验证 `resolved_placement`、`flipped_main`、`flipped_cross`、最终矩形落入安全视口与不遮挡锚点（当可容纳时）的正确性。
  2. **全部 4 种 `FlipAxisPolicy` 策略完整对照**：
     - 覆盖 `None`、`MainOnly`、`CrossOnly`、`Both` 在主轴单边溢出、交叉轴单边溢出、双轴同时溢出及双侧主轴均溢出场景下的精确对照断言：禁止翻转的轴恒保持 `flipped_* == false` 且不改变该轴方位；允许翻转的轴按 `D-03` 规则翻转。
  3. **两侧主轴溢出最大空间择优与平局保原侧（垂直 + 水平双主轴）**：
     - 垂直主轴（`Top*`/`Bottom*`）与水平主轴（`Left*`/`Right*`）均覆盖：首选侧更大（不翻）、对侧严格更大（翻转）、两侧严格相等（平局保原侧）、以及非对称 `OverlayEdges` 与正负 `main_offset` 共同作用下的 `max_size` 与钳制尺寸 `rect.width()/height() == min(req, max_size)` 一致性。
  4. **多显示器负坐标、跨零点视口、非对称与超量 `OverlayEdges`、零面积点锚定与带符号偏移**：
     - 覆盖负坐标副屏（如 `(-1920.0, -1080.0, 1920.0, 1080.0)`）、跨零点多屏（如 `(-960.0, -540.0, 1920.0, 1080.0)`）、非对称四边安全边距、超量安全边距退化（含单边超量与总和溢出 `+Infinity`）、`compute_overlay_layout_for_point` 零面积右键菜单点锚定（含四角与负坐标）以及正/负 `main_offset`、`cross_offset` 对称性。
  5. **指示箭头局部坐标全分支不变量**：
     - 覆盖垂直/水平主轴、居中对齐、边缘钳制、部分重叠、零宽点锚定、`arrow_padding == 0.0` / `0 < arrow_padding < half` / `arrow_padding >= half` / `arrow_padding > overlap_width`、无重叠（锚点位于视口左/右/上/下外侧）与零尺寸浮层退化；任意存在重叠投影的情形均严格断言 `arrow_in_overlap == true` 且 `local_lo <= arrow_offset <= local_hi` 与 `0.0 <= arrow_offset <= out_cross`（无宽松 epsilon 越界）。
  6. **2,000+ 组固定确定性种子随机几何模糊不变量（0 违反）**：
     - 使用包内固定确定性种子（禁止时钟/非确定性随机源）生成不少于 2,000 组随机几何场景（覆盖正/负/跨零点视口、任意位置含屏外锚点、各类宽高、非对称及超量边距、正负偏移、全部 12 方位、全部 4 种 `FlipAxisPolicy` 与随机 `arrow_padding`），每组断言全部核心不变量：`Eq` 自反性、全部输出字段有限无 `NaN`/无 `-0.0`、`x == rect.x()` & `y == rect.y()`、`rect` 宽高与 `max_size` 及请求尺寸一致、`rect` 落入安全视口（在非亚 ULP 退化视口下）、策略禁止轴不翻转、以及指示箭头重叠投影精确上下界不变量；三后端结果一致且 0 违反。
  7. **全量极端数值对抗防御**：
     - 覆盖 `NaN`、`+Infinity`、`-Infinity`、负宽高、负边距、`-0.0`、亚正规数（`5e-324`）、`±1e16` 大坐标 ULP 边界、`±1e308` 与 `MAX_FINITE_DOUBLE`（含 `0.5 * ULP`、`1.5 * ULP` 溢出边界）在所有构造器、访问器与求解入口上的确定性洁净输出。
- **判定标准与完成条件**：
  - 全部变更严格限定在 `src/overlay/` 与 `docs/headless-overlay-geom/`；`src/overlay/moon.pkg` 零外部包依赖、全源码零 `extern` FFI。
  - 若运行 `bash scripts/update-mbti.sh`，`src/overlay/pkg.generated.mbti` 保持与 `M-01` 公开 API 兼容且零漂移。
  - `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 零警告 100% 通过且无跳测。
  - 测试证据归档于 `docs/headless-overlay-geom/evidence/cycle-2/`；提交并推送代码检查点至 `origin headless-overlay-geom`，在设计文档将 `M-02` 标为 `待审`，并在本文末尾提交「工作者提案」。
- **下一圈（Cycle 2）可二元判定预期**：
  1. 独立验收者在 `M-02-S1` 代码检查点的干净克隆上运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 退出码 `0`（三后端 `--deny-warn` 全绿、`.mbti` 零漂移、`.deps/delta` 零污染），且目录边界 0 越界、`src/overlay/` 零外部依赖与零 `extern` FFI。
  2. `src/overlay/overlay_test.mbt` 与 `src/overlay/overlay_wbtest.mbt` 在三后端 100% 通过并经代码核实完整覆盖 `REQ-05` 全部维度（12 方位 × 四角/四边、4 种 `FlipAxisPolicy`、双主轴溢出择优与平局、多屏负坐标/跨零点/非对称与超量边距、点锚定、箭头全分支、≥ 2,000 组固定种子确定性随机模糊场景 0 违反及全量极端浮点防御）。
  3. 针对 `M-02` 新增测试矩阵的独立抽样负向检验（至少验证交叉轴翻转策略违规与箭头越界/随机不变量能捕获注入缺陷）在三后端拒绝变异。
- **预计投入**：工作者 `M-02-S1` 约 `3–4 分钟`，验收者 Cycle 2 约 `2 分钟`。

## 门禁

- **当前应红（`M-02` 尚未补齐）**：
  - `src/overlay/overlay_test.mbt` 尚未包含 ≥ 2,000 组固定确定性种子随机模糊不变量测试与 12 方位 × 四角/四边穷举矩阵。
- **完成应绿**：
  - `bash scripts/ci.sh`（退出码 `0`，`native` / `js` / `wasm-gc` 三后端 `--deny-warn` 全绿、`.mbti` 零漂移、`.deps/delta` 零污染）
  - `! grep -nE '\b(import|extern)\b' src/overlay/moon.pkg src/overlay/*.mbt`（零外部包依赖与零 FFI）
  - `test -z "$(git diff --name-only $(git merge-base origin/main HEAD)...HEAD | grep -vE '^(src/overlay/|docs/headless-overlay-geom/)')"`（目录边界 0 越界）
- **不得退化**：
  - 基线 39 项与 `M-01` 既有 11 项三后端测试（共 50 项）100% 通过，`src/overlay/pkg.generated.mbti` 已导出符号无破坏性变更。

## 工作者提案

- **步编号与代码检查点**：`M-02-S1`，代码提交 `1f482c3c10a6c8a89387ee89560bb0748da78144`（已推送至 `origin headless-overlay-geom`）。
- **本步完成了什么**：
  - 在 `src/overlay/overlay_test.mbt` 新增 7 组全量黑盒对抗与模糊测试（保持既有 7 组 `M-01` 黑盒测试零退化），覆盖 `REQ-05` 全部 7 个维度：
    1. **12 方位 × 四角 × 四边 × 中心穷举矩阵**：216 组精确场景（12 方位 × 9 锚点位置 × 正向视口 + 负坐标副屏视口 `(-1920, -1080, 1000, 800)`），验证 `resolved_placement`、`flipped_main`、`flipped_cross`、安全视口落入、主轴不遮挡锚点、箭头不变量及正/负视口精确平移不变性。
    2. **全部 4 种 `FlipAxisPolicy` 对照矩阵**：覆盖 `None`/`MainOnly`/`CrossOnly`/`Both` 在垂直与水平主轴下的主轴单边溢出、交叉轴单边溢出、双轴同时溢出（含 `*Center` 永不交叉翻转）与双侧主轴溢出 4 类场景。
    3. **双主轴两侧溢出最大空间择优与平局保原侧**：垂直与水平 12 方位全覆盖首选侧更大、对侧更大、精确平局、非对称 `OverlayEdges` 与正/负 `main_offset` 作用下的 `max_size` 与 `rect` 尺寸一致性，以及交叉轴溢出平局保原对齐。
    4. **多显示器负坐标、跨零点视口、非对称/超量边距、右键点锚定与带符号偏移**：含 `(-3840, -2160, 1920, 1080)` 远负屏、`(-960, -540, 1920, 1080)` 跨零点锚定、单边超量与 `1.5e308 + 0.5e308` 溢出边距退化、`compute_overlay_layout_for_point` 负屏四角与等价性校验、以及 `End <-> Start` 翻转时 `cross_offset` 符号反转。
    5. **指示箭头全分支不变量**：覆盖垂直/水平主轴、4 档 `arrow_padding` 区间、起止两端部分重叠且 `arrow_padding > overlap_width`、端点重合零宽点锚定、四侧屏外无重叠以及 `0x0`/`0x100`/`100x0` 零尺寸浮层退化，严格零 epsilon 断言 `[local_lo, local_hi]` 与 `[0.0, out_cross]`。
    6. **3,000 组固定种子确定性随机几何模糊不变量（SplitMix64 种子 `0x5EED_0412_CAFE_BABEUL`，0 违反）**：含 2,000 组 0.25 网格精确二进制小数场景（零误差验证安全区间落入、独立主轴可用空间/翻转/`max_size` 预言机、策略与方位一致性、零 epsilon 箭头与无重叠内边距不变量、负屏 `(-3840, -2160)` 精确平移不变性）及 1,000 组非二进制 `0.1` 小数场景（压力验证 IEEE-754 舍入下严格零 epsilon 箭头重叠不变量）。
    7. **全量极端浮点对抗防御**：覆盖 `NaN`/`±Infinity`/`-0.0`/亚正规数 `±5e-324` & `2.225073858507201e-308`/`±1e16`/`±1e308`/`±MAX_FINITE_DOUBLE` 及 `0.5/1.0/1.5 * ULP(MAX_FINITE_DOUBLE)` 在全部构造器、访问器与 360 组求解组合上的零 `NaN`/零 `Inf`/零 `-0.0` 输出。
  - 在 `src/overlay/overlay_wbtest.mbt` 新增 4 组白盒测试（保持既有 4 组 `M-01` 白盒测试零退化），覆盖 `saturating_add_non_negative`、`finite_non_neg_diff`、`clamp_finite`、`clamp_finite_span`（含 `0.5/1.0/1.5/2.0 * ULP`）、`compute_safe_interval`（精确贴合、单边超量、非对称溢出、`±1e16` ULP）、`solve_cross_axis` 严格平局不翻与 `compute_arrow_offset` 右侧窄重叠/端点重叠/极值分离。
- **实际投入**：活动墙钟约 3 分钟。
- **对照预期的完成情况**：
  - `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 零警告 61/61 全绿（基线 39 + `M-01` 11 + `M-02` 新增 11 = 61；`src/overlay` 22/22 全绿）。
  - `src/overlay/pkg.generated.mbti` 相对 `M-01` 零漂移（0 行变更）；`src/overlay/moon.pkg` 与源码 0 处 `import|extern` 匹配；`merge-base origin/main..HEAD` 目录越界 0 文件。
  - 自查负向检验（在临时 `/tmp` 副本注入 3 项变异：忽略 `allows_cross_flip`、箭头在 `arrow_padding > overlap` 时越出重叠区间、主轴平局改用 `>=` 翻转）：均被 `REQ-05` 矩阵测试与 3,000 组随机模糊测试稳定捕获拒绝（原树未改动）。
  - 验证证据已归档于 `docs/headless-overlay-geom/evidence/cycle-2/m02-s1-verification.txt`，`M-02` 已在设计文档标为 `待审`。
- **进度量的本步值及来源**：当前仍处于 `M-02` 待审（`remaining-milestones(down)` 维持 `2`，待 Cycle 2 验收者独立复验通过 `M-02` 后记录 `1`）。
- **下一步提案及理由**：交由 Cycle 2 验收者独立复验 `M-02`（在 `1f482c3` 干净克隆上复跑 `ensure-deps.sh && ci.sh`、代码核实 `REQ-05` 覆盖与负向抽样检验）；验收通过后进入 `M-03-S1`（合并最新 `origin/main`、PR 创建与 GitHub Actions 双平台全绿后 `--merge` 合入 `main`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及回答**：无。
