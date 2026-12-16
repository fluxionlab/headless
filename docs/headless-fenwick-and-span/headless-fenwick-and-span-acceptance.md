# headless-fenwick-and-span 验收记录

> 初始创建：立项 D0 独立评审通过后写入 `M-01-S1` 的预期与验收口径；后续每圈由验收者覆盖四个常设段落。

## 未闭合缺陷

无。

## 根因与范围

无。

## 下一步要达成的结果

- **目标里程碑与步**：`M-01` / `M-01-S1`（竖切：`FenwickHeights` + `validate_reorder_info` + `sanitize_size` + 100k / `1e7 px` 验证并退休 `R-01`、`R-02`）。
- **必须成立的不变量与输入范围**：
  1. **包与目录边界（`REQ-06`）**：仅新建/修改 `src/fenwick/` 与 `docs/headless-fenwick-and-span/`；`src/fenwick/moon.pkg` 仅依赖 `fluxionlab/delta`（零 DOM/layout/locus/OS FFI）；绝不修改 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包、队列文档或 `.deps/delta`；`src/fenwick/pkg.generated.mbti` 由 `bash scripts/update-mbti.sh` 生成并纳入跟踪，与源码零漂移。
  2. **数值净化不变量（`REQ-01` / `D-01`）**：`sanitize_size` 对 `NaN`、`±Infinity`、负值与 `-0.0` 确定性返回 `0.0`；`FenwickHeights` 所有输入尺寸均净化；`index_at_offset` 对空表/`NaN`/`<= 0.0` 返回 `0`，对 `+Inf` 返回 `length - 1`；`visible_range` 对空表或非正/非有限视口尺寸返回 `(0, 0)`，对负 `overscan` 钳制为 `0`，对极大 `overscan` 防 `Int32` 溢出且结果始终满足 `0 <= start <= end <= length`。
  3. **功能正确性与朴素对照（`REQ-01` / `REQ-05`）**：`FenwickHeights` 覆盖 `new`、`from_sizes`、`length`、`is_empty`、`size_at`、`set_size`、`swap`、`splice`、`apply_reorder`、`replace_all`、`clear`、`offset_of`、`total_size`、`index_at_offset`、`visible_range`；非法 `splice`（负 `start`/负 `delete_count`/越界）返回 `false` 且不破坏已有状态；确定性固定种子随机操作序列与朴素前缀和参考实现逐项 100% 一致。
  4. **严格 `O(log N)` 真实路径步数不变量（`REQ-01` / `REQ-05` / `D-05`）**：在 `100,000` 行规模下，通过真实生产循环记录的步数断言 `set_size`、`offset_of`、`total_size`、`index_at_offset` 单次遍历步数满足 `<= 18`，且 `visible_range` 整个调用的累计遍历步数满足 `O(log N)` 上界（`<= 54`）。
  5. **大坐标精度稳定（`R-01` / `REQ-05(b)`）**：在 `100,000` 行、`1e7 px` 量级及含非二进小数变高的 1,000+ 轮随机单点更新下，`native`/`js`/`wasm-gc` 三后端的前缀和误差 `< 1e-6 px` 且 `index_at_offset` 与朴素参考一致。
  6. **重排校验完备性（`REQ-02` / `R-02` / `D-03`）**：`validate_reorder_info(info, length)` 覆盖 `@delta.ReorderInfo` 全部 4 种内部表示（`PERM`、`SWAP`、`REPOSITION`、`EXPLICIT`），严格拦截负长度、空表重排、`affected_range` 越界、超长排列（含 `moved_count == 0` 的超长恒等排列）、规范 `Swap`/`Reposition` 越界与重叠，以及显式 `moves` 的越界、重复源、重复目标、非封闭置换与越界/重复恒等项；`apply_reorder` 在拒绝任何非法输入时返回 `false` 且保持原表完全不变。
- **完成条件**：
  1. 完成上述全部实现、黑盒/白盒三后端测试及 `.mbti` 更新；
  2. 将 `M-01` 测试输出与 `R-01`/`R-02` 实测证据写入 `docs/headless-fenwick-and-span/evidence/cycle-1/`；
  3. 完整运行 `bash scripts/ci.sh`（`native`/`js`/`wasm-gc` 三后端 `--deny-warn` 全绿）及目录边界检查；
  4. 创建检查点提交并推送至 `origin headless-fenwick-and-span`，在本文末尾填写「工作者提案」并在设计中将 `M-01` 标为 `待审`（不标 `已完成`）。
- **下一圈（Cycle 1）可二元判定预期**：
  1. `bash scripts/ci.sh` 在干净克隆的检查点提交上以退出码 `0` 通过（`native` / `js` / `wasm-gc` 三后端零警告、`.mbti` 零漂移、`.deps/delta` 零修改），且 `git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅包含 `src/fenwick/` 与 `docs/headless-fenwick-and-span/` 路径。
  2. 白盒与黑盒测试在 `100,000` 行规模下实测通过 `set_size`/`offset_of`/`total_size`/`index_at_offset`/`visible_range` 的 `O(log N)` 步数断言，并在 `1e7 px` + 1,000+ 轮随机更新下三后端误差 `< 1e-6 px`（满足 `R-01` 退休条件）。
  3. `validate_reorder_info` 与 `apply_reorder` 在 `@delta.ReorderInfo` 全部 4 种表示的正负对抗用例上三后端 100% 通过且非法输入不破坏状态（满足 `R-02` 退休条件）。
- **预计投入**：工作者 1 步（预计墙钟 3–5 分钟），验收者 1 圈（预计墙钟 1–3 分钟）。

## 门禁

- **当前应红（尚未创建）**：`src/fenwick/` 尚不存在，`REQ-01`/`REQ-02`/`R-01`/`R-02` 尚未实现与验证。
- **完成应绿**：
  - `bash scripts/ci.sh`
  - `git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD`（输出仅限 `src/fenwick/` 与 `docs/headless-fenwick-and-span/`）
- **不得退化**：
  - 根包既有测试（`src/headless_test.mbt`）在三后端继续全绿
  - `.deps/delta` 保持零修改
  - `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md` 零修改

## 工作者提案

- **本步做了什么**：
  1. 在 `src/fenwick/` 新建 `moon.pkg`（仅导入 `fluxionlab/delta`）、`sanitize.mbt`、`fenwick.mbt`、`fenwick_wbtest.mbt`、`fenwick_test.mbt`，并通过 `bash scripts/update-mbti.sh` 生成 `src/fenwick/pkg.generated.mbti`（0 越界文件，未改动根包、`README.mbt.md` 或 `.deps/delta`）。
  2. 实现 `sanitize_size`（将 `NaN`/`±Infinity`/负值/`-0.0` 确定性规范化为 `+0.0`）、`FenwickHeights` 全套公开 API（`new`/`from_sizes`/`length`/`is_empty`/`size_at`/`set_size`/`offset_of`/`total_size`/`index_at_offset`/`visible_range`/`swap`/`splice`/`apply_reorder`/`replace_all`/`clear`，其中 `visible_range` 累加全调用 BIT 步数并防 `Int32` 溢出）以及覆盖 `@delta.ReorderInfo` 全 4 种内部表示的 `validate_reorder_info`。
  3. 编写 3 组白盒测试（`max_power_of_two` 边界、`100,000` 行及 `65,535` 稠密位 `O(log N)` 真实循环步数上界 `<= 18` / `visible_range` 聚合 `<= 54`、`R-01` `100,000` 行 × `100.0 px`（`1e7 px`）经 2,000 轮随机非二进小数单点更新 + 2,000 轮热行 0 反复更新后前缀和/桶误差 `< 1e-6 px` 与中点 `index_at_offset` 一致）与 7 组黑盒测试（数值净化、构造非别名、`index_at_offset`/`visible_range` 全边界、`swap`/`splice` 非法拦截、`R-02` 4 类 `ReorderInfo` 正负与退化用例及非法拒绝零状态改动、300 步固定种子随机交错朴素对照、`100,000` 行 `1e7 px` 黑盒稳定性）。
  4. 代码检查点提交：`fcff966f2c81edce582c6406c53b7fc97fde3816`（`feat(fenwick): implement FenwickHeights, sanitize_size, and validate_reorder_info (M-01-S1)`），并在设计文档中将 `M-01` 标为 `待审`。
  5. 运行并归档完整验收证据：`docs/headless-fenwick-and-span/evidence/cycle-1/ci-m01-s1.txt`、`r01-r02-tests.txt`、`boundary-check.txt`。
- **实际投入**：1 次工作者会话，活动墙钟约 4 分钟；`bash scripts/ci.sh` 全量三后端运行耗时约 2–3 秒。
- **对照预期的完成情况**：
  1. `bash scripts/ci.sh` 在 `native` / `js` / `wasm-gc` 三后端全部 11/11 通过（0 警告、`.mbti` 零漂移、`.deps/delta` 零修改），目录边界检查 0 条越界路径（见 `evidence/cycle-1/ci-m01-s1.txt`、`boundary-check.txt`）。
  2. `100,000` 行白盒步数断言（`set_size`/`offset_of`/`total_size`/`index_at_offset` 均 `<= 18`，`visible_range` 跨遍历聚合 `> 18` 且 `<= 54`；`65,535` 稠密位 `total_size == 16`、`visible_range == 48`）与 `R-01` `1e7 px` + 2,000 轮随机非二进更新误差 `< 1e-6 px` 在三后端全部通过（见 `evidence/cycle-1/r01-r02-tests.txt`）。
  3. `R-02` 覆盖 `PERM`、`SWAP`（小块快路径与 `limit > 64` 重建路径）、`REPOSITION`、`EXPLICIT` 及退化无操作构造的正负测试在三后端全部通过，非法输入返回 `false` 且原表零改动（见 `evidence/cycle-1/r01-r02-tests.txt`）。
- **进度量的本步值及来源**：`remaining-milestones(down)` 当前实测待验收里程碑 `M-01` 已标 `待审`（验收通过后将由 `3` 降至 `2`；来源：`docs/headless-fenwick-and-span/headless-fenwick-and-span.md` 第 6 节与 `evidence/cycle-1/ci-m01-s1.txt`）。
- **下一步提案及理由**：若验收者复验 `M-01` 通过并退休 `R-01`/`R-02`，进入 `M-02-S1`（在 `src/fenwick/` 新增 `span_max_tree.mbt` 与 `scroll_anchor.mbt` 并补齐 `SpanMaxTree` 与 `compute_anchor_scroll_adjustment` 的白盒/黑盒三后端测试矩阵），完成核心目标 2。
- **复评或换量提案**：无。`R-01` 实测误差 `< 1e-6 px` 无需引入额外重建补偿，进度量与估算 `C = 3` 均仍准确。
- **向主 agent 提过的问题及得到的回答**：无。
- **涉及修复的偏离说明**：`FenwickHeights::last_op_steps` 访问器放置于白盒测试文件 `src/fenwick/fenwick_wbtest.mbt`（直接读取结构体包私有字段 `priv mut last_op_steps`），以避免 `moon check --deny-warn` 对仅白盒测试调用的辅助函数报 `Warning [0001] unused_value`；`D-05`「在真实生产循环中累加并写入 `priv mut last_op_steps`，白盒测试直接观测且无影子副本、字段不进入 `.mbti`」的目的完全保持不变。
