# headless-fenwick-and-span 验收记录

> Cycle 1 独立验收结论：`接受`。`M-01` 验收通过并标为 `已完成`，`R-01` / `R-02` 已退休；进入 `M-02` / `M-02-S1`。

## 未闭合缺陷

无（Cycle 1 独立干净克隆复验与对抗检查共发现 0 项实现缺陷、0 项契约定义缺陷、0 项验证缺口）。

## 根因与范围

无未闭合缺陷。Cycle 1 核验记录见 `docs/headless-fenwick-and-span/evidence/cycle-1/verifier-clean-clone.txt`（独立干净克隆 `fcff966` 全量 CI 11/11 × 3 后端 2.28s 通过、目录边界 0 越界、对抗用例三后端全通、2 项负向资格化变异在三后端全部被拒绝、`D-05` 偏离核验满足原定目的）。

## 下一步要达成的结果

- **目标里程碑与步**：`M-02` / `M-02-S1`（完整能力：`SpanMaxTree` + `compute_anchor_scroll_adjustment` + 全量三后端对抗测试矩阵）。
- **必须成立的不变量与输入范围**：
  1. **包与目录边界（`REQ-06` / `D-06`）**：仅新建/修改 `src/fenwick/`（新增 `span_max_tree.mbt`、`scroll_anchor.mbt` 及补齐测试）与 `docs/headless-fenwick-and-span/`；`src/fenwick/moon.pkg` 仍仅依赖 `fluxionlab/delta`（零 DOM/layout/locus/OS FFI）；严禁触碰 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包、队列文档或 `.deps/delta`；`src/fenwick/pkg.generated.mbti` 经 `bash scripts/update-mbti.sh` 更新并跟踪，完整暴露 `D-02` 约定的全部公开签名且零漂移。
  2. **`SpanMaxTree` 公开接口与数值净化不变量（`REQ-03` / `D-01` / `D-02` / `D-04`）**：
     - 完整提供 `new(count, default_span)`、`from_spans(spans)`、`length`、`is_empty`、`span_at`、`set_span`、`max_span`、`swap`、`splice`、`apply_reorder`、`replace_all`、`clear`；
     - 负 `count` 构造为空表；`from_spans` / `replace_all` 不与调用方数组别名；所有输入跨度经 `sanitize_size` 净化（`NaN`、`±Infinity`、负值、`-0.0` 归一化为 `+0.0`）；
     - `set_span` 与 `FenwickHeights::set_size` 保持一致的 `Bool` 返回语义（越界或净化后值未变返回 `false`，变更返回 `true`）；
     - 非法 `swap`（越界）、非法 `splice`（负 `start`/负 `delete_count`/越界）与非法 `apply_reorder`（经 `validate_reorder_info` 拒绝）均返回 `false` 且保持已有状态与 `max_span()` 完全不变；
     - `max_span()` 为 `O(1)` 查询（空表返回 `0.0`，非空表恒等于所有项净化跨度的真实最大值）；当前唯一最大值或重复最大值之一被缩小、清零、替换或删除时，`max_span()` 精确回退到剩余项的真实最大值。
  3. **`SpanMaxTree` 严格 `O(log N)` 真实路径步数不变量（`REQ-03` / `REQ-05(a)` / `D-05`）**：
     - 在 `100,000` 规模下，真实生产循环记录的 `set_span` 遍历步数满足 `<= 17`（且越界/无变化调用为 `0` 步）；`max_span()` 为 `O(1)` 根读取（不遍历叶节点）；内部步数观测字段不暴露于 `pkg.generated.mbti` 且无影子计数副本（可沿用 `M-01` 经接受的白盒访问器放置方式以满足 `--deny-warn`）。
  4. **`SpanMaxTree` 确定性随机对照（`REQ-05(c,e)`）**：
     - 使用固定确定性种子执行交错 `set_span`、`swap`、`splice`、`apply_reorder`（覆盖 `PERM`/`SWAP`/`REPOSITION`/`EXPLICIT`）、`replace_all`、`clear`（含非有限/负值/零值与极值注入），每步与朴素参考数组逐项比对 `length`、`is_empty`、`span_at` 与 `max_span` 100% 一致。
  5. **视觉滚动锚点补偿 `compute_anchor_scroll_adjustment` 不变量（`REQ-04` / `REQ-05(d,e)` / `D-01` / `D-02`）**：
     - 签名严格匹配 `pub fn compute_anchor_scroll_adjustment(current_scroll_offset~ : Double, anchor_old_offset~ : Double, anchor_new_offset~ : Double, max_scroll~ : Double, preserve_at_top? : Bool = true) -> Double`；
     - 任意有限/非有限/负值输入下，返回值恒为有限非负 `Double`（无 `NaN`、无 `±Infinity`、无 `-0.0`），且始终满足 `0.0 <= result <= sanitize_size(max_scroll)`；`max_scroll <= 0.0` 或非有限时返回 `0.0`；
     - 头插、上方删除、上方行高增长/缩小且未触及 `[0.0, max_scroll]` 边界时，`anchor_new_offset - result == anchor_old_offset - current_scroll_offset`（视觉相对位置零跳变）；下方插入/删除/变高（`anchor_new_offset == anchor_old_offset`）时保持 `clamp(current_scroll_offset, 0.0, max_s)` 零漂移；
     - `current_scroll_offset <= 0.0 && !preserve_at_top` 时保持顶部 `0.0`；`anchor_old_offset` 或 `anchor_new_offset` 非有限时不施加虚假偏移差，仅返回 `clamp(sanitize_size(current_scroll_offset), 0.0, max_s)`；
     - 结合 `FenwickHeights` 的端到端场景测试覆盖头插、上方删除、上方变高、下方变高与边界钳制下的锚点零跳变。
- **完成条件**：
  1. 完成 `SpanMaxTree`、`compute_anchor_scroll_adjustment` 全部实现、白盒/黑盒三后端测试及 `bash scripts/update-mbti.sh` 更新；
  2. 将 `M-02` 三后端完整 CI 输出、白盒/黑盒测试详情与目录边界检查归档至 `docs/headless-fenwick-and-span/evidence/cycle-2/`；
  3. 完整运行 `bash scripts/ci.sh`（`native`/`js`/`wasm-gc` 三后端 `--deny-warn` 全绿，且 `M-01` 全部测试无退化）及目录边界检查；
  4. 创建检查点提交并推送至 `origin headless-fenwick-and-span`，在本文末尾填写「工作者提案」并在设计文档中将 `M-02` 标为 `待审`（不标 `已完成`）。
- **下一圈（Cycle 2）可二元判定预期**：
  1. `bash scripts/ci.sh` 在干净克隆的检查点提交上以退出码 `0` 通过（`native`/`js`/`wasm-gc` 三后端零警告、`.mbti` 零漂移、`.deps/delta` 零修改，`M-01` 既有 10 组单测 + 根包 1 组单测全部保持绿灯），且 `git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅包含 `src/fenwick/` 与 `docs/headless-fenwick-and-span/` 路径。
  2. `SpanMaxTree` 在 `100,000` 规模白盒测试中实测 `set_span` 真实路径步数 `<= 17`、`max_span()` `O(1)` 准确回退（含唯一/重复最大值缩小、清零与删除）以及固定种子随机交错操作与朴素参考 100% 一致，三后端全绿。
  3. `compute_anchor_scroll_adjustment` 在头插、上方删除、上方变高、下方变高、`preserve_at_top` 开关、`[0.0, max_scroll]` 边界钳制与 `NaN`/`±Infinity`/负值输入上三后端 100% 通过，返回值恒为有限非负且视觉相对位置零跳变。
- **预计投入**：工作者 1 步（预计墙钟 3–5 分钟，参考 Cycle 1 实测 4 分钟），验收者 1 圈（预计墙钟 1–3 分钟，参考 Cycle 1 实测 2 分钟）。

## 门禁

- **当前应红（尚未创建）**：`SpanMaxTree` 与 `compute_anchor_scroll_adjustment` 尚未实现，`src/fenwick/pkg.generated.mbti` 尚未包含 `REQ-03` / `REQ-04` 公开符号。
- **完成应绿**：
  - `bash scripts/ci.sh`
  - `git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD`（输出仅限 `src/fenwick/` 与 `docs/headless-fenwick-and-span/`）
- **不得退化**：
  - `M-01` 已验收的 `FenwickHeights`、`sanitize_size`、`validate_reorder_info` 全部 10 组单测（含 `R-01` / `R-02` 与 `100k` 步数断言）在三后端继续全绿
  - 根包既有测试（`src/headless_test.mbt`）在三后端继续全绿
  - `.deps/delta` 保持零修改
  - `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md` 零修改

## 工作者提案

- **本步做了什么（`M-02-S1`）**：
  - 新增 `src/fenwick/span_max_tree.mbt`：按 `D-01`、`D-02`、`D-04`、`D-05` 实现迭代式 1-indexed 二叉线段树 `SpanMaxTree`（`new`、`from_spans`、`length`、`is_empty`、`span_at`、`set_span`、`max_span`、`swap`、`splice`、`apply_reorder`、`replace_all`、`clear`），全入口经 `sanitize_size` 净化，`max_span` 为 `O(1)` 根读取，`set_span` 为 `O(log N)` 自底向上更新并在真实循环中累计 `priv mut last_op_steps`，非法 `swap`/`splice`/`apply_reorder` 返回 `false` 且零状态改动。
  - 新增 `src/fenwick/scroll_anchor.mbt`：按 `D-01`、`D-02`、`REQ-04` 实现纯函数 `compute_anchor_scroll_adjustment(current_scroll_offset~, anchor_old_offset~, anchor_new_offset~, max_scroll~, preserve_at_top? = true) -> Double`，完整处理 `[0.0, max_scroll]` 钳制、`max_scroll <= 0.0` 归零、`preserve_at_top` 开关、非有限锚点偏移免跳变以及 `NaN`/`±Infinity`/负值/`-0.0`/`1e308` 溢出防御。
  - 扩充 `src/fenwick/fenwick_wbtest.mbt`：新增 `next_power_of_two` 边界测试与 `100,000` 规模 `SpanMaxTree` 白盒测试（`set_span` 真实路径步数严格 `1 <= steps <= 17` 且满路径精确命中 `17`、越界/未变 `0` 步、单元素 `0` 步、`swap <= 34` 步、2,000 轮随机更新后全量内部节点与尾槽不变量校验）。
  - 扩充 `src/fenwick/fenwick_test.mbt`：新增 6 组黑盒测试，覆盖 `SpanMaxTree` 构造/净化/非别名/幂次边界、唯一与重复最大值缩小/清零/替换/删除及重排后精确回退、400 步固定种子随机交错操作（含 4 类 `ReorderInfo`）与朴素参考 100% 一致、`100k` 离屏峰值回退与 1,500 轮随机比对、`compute_anchor_scroll_adjustment` 核心场景与 9⁴ 对抗网格全组合检验，以及 `FenwickHeights + SpanMaxTree + compute_anchor_scroll_adjustment` 端到端零跳变集成测试。
  - 执行 `bash scripts/update-mbti.sh` 更新 `src/fenwick/pkg.generated.mbti`（完整导出 `D-02` 全部公开符号且不暴露 `last_op_steps`）。
  - 在设计文档将 `M-02` 标为 `待审`，并将完整 CI、三后端详细测试与目录边界证据归档于 `docs/headless-fenwick-and-span/evidence/cycle-2/`。
  - 代码检查点提交：`ce5247a6aad84042ef11295afa93ff669e9b871a`（仅包含 `src/fenwick/` 5 个文件，未改动 `M-01` 的 `fenwick.mbt` / `sanitize.mbt` / `moon.pkg`）。
- **实际投入**：活动墙钟约 4 分钟（与预计 3–5 分钟吻合）；`bash scripts/ci.sh` 全量运行（19/19 × 3 后端）实测 `0.30s`（热缓存）。
- **对照预期的完成情况**（供独立验收者核验，本角色不自判完成）：
  1. `bash scripts/ci.sh` 在代码检查点 `ce5247a` 上以退出码 `0` 通过：`native` / `js` / `wasm-gc` 三后端 19/19 全绿（含 `M-01` 原 10 组单测 + 根包 1 组单测 + `M-02` 新增 8 组单测）、0 警告、`.mbti` 零漂移、`.deps/delta` 零污染；`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 越界文件数为 `0`（证据：`evidence/cycle-2/ci-m02-s1.txt`、`evidence/cycle-2/boundary-check.txt`）。
  2. `SpanMaxTree` 在 `100,000` 规模白盒测试中实测 `set_span` 步数 `<= 17`（且传播到根精确为 `17`、越界/无变化为 `0`），唯一/重复最大值缩小/清零/删除/重排后精确回退，400 步固定种子随机交错操作与朴素参考 100% 一致，三后端全绿（证据：`evidence/cycle-2/span-anchor-tests.txt`）。
  3. `compute_anchor_scroll_adjustment` 在头插、上方删除、上方变高/缩小、下方变高、`preserve_at_top` 开关、`[0.0, max_scroll]` 钳制、非有限/负值/`-0.0`/`1e308` 网格与端到端 `FenwickHeights` 集成场景上三后端 100% 通过（证据：`evidence/cycle-2/span-anchor-tests.txt`）。
- **进度量的本步值及来源**：待 Cycle 2 验收者独立复验确认；若 `M-02` 通过，`remaining-milestones(down)` 将由 `2` 推进至 `1`（仅剩 `M-03` 合入 `main` 与干净克隆终验）。
- **下一步提案及理由**：建议 Cycle 2 验收者在代码检查点 `ce5247a6aad84042ef11295afa93ff669e9b871a` 的独立干净克隆上复验 `M-02`（`REQ-03`、`REQ-04`、`REQ-05`、`REQ-06` 本地边界与 CI）；若接受 `M-02`，下一步推进至 `M-03` / `M-03-S1`（合并最新 `origin/main`、本地全检、推分支、开 PR、等待 GitHub Actions `ubuntu-latest` & `macos-latest` 全绿并经 `--merge` 合入 `main`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无（设计 `D-01..D-06` 与验收记录不变量已完全明确，无需额外澄清）。
- **偏离说明**：沿用 Cycle 1 经独立验收者接受的 `D-05` 做法，将 `fn SpanMaxTree::last_op_steps(self : SpanMaxTree) -> Int32` 放在 `src/fenwick/fenwick_wbtest.mbt` 中直接读取 `span_max_tree.mbt` 中的 `priv mut last_op_steps`，避免 `moon check --deny-warn` 报 `unused_value` 警告，同时完整保持「真实生产循环记录步数、无影子副本、不暴露于 `.mbti`」的原定目的。
