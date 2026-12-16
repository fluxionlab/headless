# headless-fenwick-and-span 设计文档

```text
status: 实现中
design-round: 0/3
cycle: 2/3
current-milestone: M-03
milestones: 2/3
risks: 2/2
progress: remaining-milestones(down): 3, 2, 1
reentries: 0
next-step: M-03-S1：合并最新 origin/main（git fetch origin && git merge --no-edit origin/main，不用 rebase），确认本地 bash scripts/ci.sh 与目录边界全绿后推送 origin headless-fenwick-and-span，创建 PR 并轮询等待 gh pr checks headless-fenwick-and-span --watch 全绿后执行 gh pr merge headless-fenwick-and-span --merge 合入 main
```

## 1. 背景与基线

- **任务定位**：在 `fluxionlab/headless` 的 `src/fenwick/`（包 `fluxionlab/headless/fenwick`）实现跨 Web / Desktop / Mobile 三端 100% 同构的一维可变尺寸前缀索引（`FenwickHeights`）、重排合法性校验（`validate_reorder_info`）、动态最大跨度线段树（`SpanMaxTree`）与视觉滚动锚点补偿算术（`compute_anchor_scroll_adjustment`）。
- **Git 基线**：
  - 分支：`headless-fenwick-and-span`（隔离 worktree `/Users/draco/Work/fluxionlab/headless/headless-fenwick-and-span`）
  - 起点提交：`5330cb4d2877aa77361cbd47a67f2b063afb6b5f`（与 `origin/main` 的 merge-base 为同一提交）
  - 初始工作树：无已跟踪修改；仅新增 `docs/headless-fenwick-and-span/`
  - 工具链：`moon 0.1.20261207`、`moonc v1.0.0-rc2+ca74ebe6d`、`moonrun 0.1.20261207`
- **基线验证与证据**（见 `docs/headless-fenwick-and-span/evidence/d0/baseline.txt`）：
  - `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端全部通过（1/1 根包测试），5 次连续运行中位耗时 **285 ms**（271–292 ms）。
  - 分支相对 `merge-base(origin/main, HEAD)` 的改动文件数为 `0`。
  - GitHub CLI（`gh auth status`）已登录且远端 `origin`（`git@github.com:fluxionlab/headless.git`）可达。
- **权威依赖事实**：
  - 上游只读包 `.deps/delta/src/patch/types.mbt` 与 `pkg.generated.mbti` 导出 `@delta.ReorderInfo`，其内部包含 4 种表示（`EXPLICIT`、`REPOSITION`、`SWAP`、`PERM`）：`from_permutation` 在构造期已校验 `[0, perm.length())` 双射；`from_moves` 不校验越界/重复/封闭性，且对 `old_idx == new_idx` 记 `moved_count = 0` 但仍保留于 `moves()` 中；`apply_to_array` 在 `moved_count == 0` 时直接返回。

## 2. 目标与完成定义

| 要求 | 对应核心目标 | 确立方式 |
|---|---|---|
| 核心目标 1 / `REQ-01` | 一维动态尺寸前缀索引 `FenwickHeights` | `bash scripts/ci.sh` 三后端单测：构造/查询/`set_size`/`swap`/`splice`/`apply_reorder`/`replace_all`/`clear`/`offset_of`/`total_size`/`index_at_offset`/`visible_range` 全覆盖；`100,000` 行规模白盒步数断言 `last_op_steps <= 18`；与朴素前缀和逐项对照 100% 一致；`1e7 px` 大坐标精度与 `NaN`/`±Infinity`/负值净化断言 |
| 核心目标 1 / `REQ-02` | `validate_reorder_info` 合法性校验 | 三后端单测覆盖负长度、空表重排、`affected_range` 越界、排列长度大于列表长度（含 `moved_count == 0` 的超长恒等排列）、规范 `Swap`/`Reposition` 越界与重叠、显式 `moves` 越界/重复源/重复目标/非封闭置换/越界恒等项；`apply_reorder` 拒绝非法输入且保持原状态不变 |
| 核心目标 2 / `REQ-03` | 动态最大跨度线段树 `SpanMaxTree` | 三后端单测覆盖 `new`/`from_spans`/`length`/`is_empty`/`span_at`/`set_span`/`max_span`/`splice`/`replace_all`/`clear`/`swap`/`apply_reorder`；`100,000` 规模白盒步数断言 `last_op_steps <= 17`；`max_span` 为 `O(1)` 根读取；最大值缩小/清零/删除精确回退至次大值；固定种子随机交错操作与朴素最大值 100% 一致；非有限/负值净化为 `0.0` |
| 核心目标 2 / `REQ-04` | 视觉滚动锚点补偿 `compute_anchor_scroll_adjustment` | 三后端单测覆盖头插、上方删除、上方行高增长/缩小、下方变化（零漂移）、`[0.0, max_scroll]` 钳制、`max_scroll <= 0.0` 归零、`preserve_at_top` 开关以及 `NaN`/`±Infinity`/负值防御 |
| 核心目标 1、2 / `REQ-05` | 综合压力、精度与确定性随机测试矩阵 | `src/fenwick/fenwick_wbtest.mbt` + `src/fenwick/fenwick_test.mbt` 全部使用固定确定性种子，在 `native`/`js`/`wasm-gc` 三后端 100% 运行并零失败 |
| 核心目标 3 / `REQ-06` | 包边界隔离、三后端零警告与 PR+CI 合入 `main` | 目录边界命令确认分支仅触及 `src/fenwick/` 与 `docs/headless-fenwick-and-span/`；`src/fenwick/moon.pkg` 仅依赖 `fluxionlab/delta`；`bash scripts/ci.sh` 全绿；`gh pr checks --watch` 全绿后 `--merge` 合入 `main`；在 `origin/main` 干净克隆上通过 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` |

**完成定义**：核心目标 1、2、3 全部验收契约通过，风险清单 `R-01..R-02` 全部退休，里程碑 `M-01..M-03` 全部 `已完成`。

## 3. 决定登记

### D-01：数值净化与非有限防御规范
- **结论**：
  1. 公开 `pub fn sanitize_size(size : Double) -> Double`：若 `size.is_nan() || size.is_inf() || size <= 0.0`，返回 `0.0`（同步消除 `-0.0`），否则返回 `size`。`FenwickHeights` 与 `SpanMaxTree` 的所有输入尺寸（构造、单点更新、`splice`、`replace_all`）统一经 `sanitize_size` 净化。
  2. `FenwickHeights::index_at_offset(offset)`：空表返回 `0`；`offset.is_nan() || offset <= 0.0`（含 `-Inf`）返回 `0`；`offset.is_inf()`（即 `+Inf`）返回 `length - 1`；其余由 BIT 上二分 `upper_bound_le(offset)` 返回 `min(pos, length - 1)`。
  3. `FenwickHeights::visible_range(scroll_offset, viewport_size, overscan? = 0)`：空表或 `sanitize_size(viewport_size) <= 0.0` 返回 `(0, 0)`；`scroll_offset` 经 `sanitize_size` 净化（`NaN`/`±Inf`/`<= 0.0` 归一化为 `0.0`）；`overscan < 0` 钳制为 `0`；算术加减使用防 `Int32` 溢出比较（`vis_start > ov` 与 `n - vis_end > ov`）；当 `total > 0.0 && sy >= total` 时返回 `(max(0, n - ov), n)`。
  4. `compute_anchor_scroll_adjustment`：`max_s = sanitize_size(max_scroll)`；`cur = sanitize_size(current_scroll_offset)`；若 `anchor_old_offset` 或 `anchor_new_offset` 非有限（`is_nan() || is_inf()`），则不施加偏移差（仅将 `cur` 钳制于 `[0.0, max_s]`）；否则对两者取 `max(0.0, v)`，当 `cur <= 0.0 && !preserve_at_top` 时保持 `0.0`，否则返回 `clamp(cur + (new_off - old_off), 0.0, max_s)`。
- **理由**：统一遵循跨仓度量衡契约（`Double` 禁存 `NaN`），避免 `Inf - Inf = NaN` 污染 BIT/线段树或造成锚点误跳转，同时与 `prism` 已有 `FenwickHeights` 边界语义一致。
- **证据位置**：`docs/l2-architecture-and-seam-contract.md` §2、`/Users/draco/Work/fluxionlab/prism/main/src/virtual/fenwick.mbt` L1-L31 & L453-L508。
- **被否替代方案**：对 `NaN`/`±Inf` 触发 `abort` 或返回 `Result`（会破坏热路径零分配且违背 Q-01「确定性净化」要求）；对非有限 `anchor_new_offset` 盲目替换为 `0.0` 再做差（会造成虚假大跳变）。
- **错了的返工后果**：仅需在 `src/fenwick/sanitize.mbt` 与 `scroll_anchor.mbt` 局部修订并更新单测，不跨子包。

### D-02：`src/fenwick/` 公开 API 命名与签名
- **结论**：严格采用 Q-01 指定名称并保持轴向中立（兼容垂直行高与水平列宽）：
  - `pub fn sanitize_size(size : Double) -> Double`
  - `pub struct FenwickHeights`：
    - `FenwickHeights::new(count : Int32, default_size : Double) -> FenwickHeights`
    - `FenwickHeights::from_sizes(sizes : Array[Double]) -> FenwickHeights`
    - `length(self) -> Int32`、`is_empty(self) -> Bool`、`size_at(self, index : Int32) -> Double?`
    - `set_size(self, index : Int32, new_size : Double) -> Bool`
    - `offset_of(self, index : Int32) -> Double`、`total_size(self) -> Double`
    - `index_at_offset(self, offset : Double) -> Int32`
    - `visible_range(self, scroll_offset : Double, viewport_size : Double, overscan? : Int32 = 0) -> (Int32, Int32)`
    - `swap(self, a : Int32, b : Int32) -> Bool`
    - `splice(self, start : Int32, delete_count : Int32, inserted_sizes : Array[Double]) -> Bool`
    - `apply_reorder(self, info : @delta.ReorderInfo) -> Bool`
    - `replace_all(self, sizes : Array[Double]) -> Unit`、`clear(self) -> Unit`
  - `pub fn validate_reorder_info(info : @delta.ReorderInfo, length : Int32) -> Result[Unit, String]`
  - `pub struct SpanMaxTree`：
    - `SpanMaxTree::new(count : Int32, default_span : Double) -> SpanMaxTree`
    - `SpanMaxTree::from_spans(spans : Array[Double]) -> SpanMaxTree`
    - `length(self) -> Int32`、`is_empty(self) -> Bool`、`span_at(self, index : Int32) -> Double?`
    - `set_span(self, index : Int32, new_span : Double) -> Bool`
    - `max_span(self) -> Double`
    - `swap(self, a : Int32, b : Int32) -> Bool`
    - `splice(self, start : Int32, delete_count : Int32, inserted_spans : Array[Double]) -> Bool`
    - `apply_reorder(self, info : @delta.ReorderInfo) -> Bool`
    - `replace_all(self, spans : Array[Double]) -> Unit`、`clear(self) -> Unit`
  - `pub fn compute_anchor_scroll_adjustment(current_scroll_offset~ : Double, anchor_old_offset~ : Double, anchor_new_offset~ : Double, max_scroll~ : Double, preserve_at_top? : Bool = true) -> Double`
- **理由**：与 Q-01 逐名对齐；`compute_anchor_scroll_adjustment` 的四个同类型 `Double` 参数采用具名标签避免调用端错位；`SpanMaxTree` 与 `FenwickHeights` 提供对称结构操作便于 `Q-05` 及上层虚拟列表配对使用。
- **证据位置**：`docs/headless/headless.md` Q-01 正文。
- **被否替代方案**：沿用 `prism` 的垂直专用命名（`update`/`total_height`/`find_index_at_offset`）会偏离 Q-01 明确给出的接口名；对 4 个 `Double` 使用位置参数易引发静默错位 bug。
- **错了的返工后果**：修改导出签名及 `.mbti` 仅限 `src/fenwick/` 内部，在合入 `Q-05` 前零跨包影响。

### D-03：`validate_reorder_info` 对 `@delta.ReorderInfo` 全分支校验
- **结论**：按以下顺序校验 `validate_reorder_info(info, length)`：
  1. `length < 0` → `Err`；
  2. `info.is_permutation()`：无论 `moved_count` 是否为 0，校验 `0 <= info.permutation_length() <= length`（捕获超长恒等排列）；若 `moved_count > 0 && length == 0` 返回 `Err`；
  3. `info.is_canonical_swap() || info.is_canonical_reposition()`：校验 `(start, new_start, limit)` 非空、`limit >= 0`，`limit > 0` 时 `0 <= s <= length - limit` 且 `0 <= ns <= length - limit`，且 `Swap` 时 `|s - ns| >= limit`；
  4. 一般显式 `moves`：检查 `affected_range` 边界（若为 `Some((lo, hi))`，需 `0 <= lo <= hi < length`），并对 `info.moves()` 逐项校验 `0 <= old_idx < length`、`0 <= new_idx < length`、无重复源索引、无重复目标索引且源集合等于目标集合（即使 `moved_count == 0` 但 `moves` 含越界或重复恒等项如 `[(99, 99)]` 或 `[(0, 0), (0, 0)]` 亦拦截）。
- **理由**：通过读取 `.deps/delta/src/patch/types.mbt` 证实 `from_moves` 允许构造 `moved_count == 0` 但含越界/重复恒等项的 `ReorderInfo`，`from_permutation` 允许构造超长恒等排列；上述顺序全部封闭，无漏检。
- **证据位置**：`.deps/delta/src/patch/types.mbt` L103-L164、L276-L331、L550-L654。
- **被否替代方案**：在 `moved_count == 0` 时直接返回 `Ok(())`（会漏拦越界恒等 `moves` 与超长恒等排列）。
- **错了的返工后果**：低，仅局部函数修改。

### D-04：`SpanMaxTree` 迭代式二叉线段树布局
- **结论**：使用单数组 1-indexed 迭代式完全二叉线段树：`n : Int32`、`leaf_cap : Int32`（`n == 0` 时为 `0`，否则为 `>= n` 的最小 2 的幂）、`tree : Array[Double]`（长度 `2 * leaf_cap`，根在 `tree[1]`，叶节点在 `tree[leaf_cap + i]`，空余叶槽填 `0.0`）。
  - `max_span()`：`O(1)` 直接返回 `if n == 0 { 0.0 } else { tree[1] }`；
  - `span_at(i)`：`O(1)` 读取 `tree[leaf_cap + i]`；
  - `set_span(i, v)`：写入叶槽后自底向上 `pos >>= 1` 更新父节点 `max(tree[2*pos], tree[2*pos+1])`，遇父节点值未变化可提前终止（最多 `log2(leaf_cap)` 步，对 `N = 100,000` 最多 17 步）；
  - `splice` / `replace_all` / 一般 `apply_reorder`：重构叶数组并自底向上 `O(N)` 建树（`for i = leaf_cap - 1; i >= 1; i -= 1`）。
- **理由**：零递归（杜绝爆栈）、零额外叶副本内存开销、缓存局部性优异、`max_span()` 严格 `O(1)`、`set_span()` 严格 `O(log N)`。
- **证据位置**：标准迭代式线段树结构分析；与 `docs/agent-project-profile.md` §2/§3 一致。
- **被否替代方案**：递归指针线段树（存在对象分配与 GC/RC 压力）；最大堆 + 懒删除（`splice`/索引映射复杂且存在最坏堆膨胀）。
- **错了的返工后果**：中，需重写 `span_max_tree.mbt`，但接口与测试完全不变。

### D-05：`O(log N)` 真实执行路径步数观测机制
- **结论**：在 `FenwickHeights` 与 `SpanMaxTree` 结构体内部维护包私有字段 `priv mut last_op_steps : Int32`（及包私有只读方法 `fn last_op_steps(self) -> Int32`），在真实生产循环（`add_delta`、`prefix_sum`、`upper_bound_le`、`lower_bound_lt`、`set_span`）中精确累加循环迭代次数并写回 `self.last_op_steps`。白盒测试（`src/fenwick/fenwick_wbtest.mbt`）在 `N = 100,000` 规模下对生产方法调用后直接断言 `last_op_steps` 满足 `O(log N)` 上界（BIT 更新/前缀/二分 `<= 18`，线段树更新 `<= 17`），无独立“影子计数副本”。
- **理由**：避免为测试复制一套独立实现造成多副本漂移，同时单次热路径仅增加寄存器递增与 1 次字段写入，对生产性能影响可忽略。
- **证据位置**：任务模板「同类一次处理 / 单一陈述」原则、`docs/headless/headless.md` Q-01 验收约束。
- **被否替代方案**：单靠墙钟时间断言（CI 机器抖动易误报且不能严格证明访问复杂度）；写测试专用带计数副本（违反单一权威原则，易与主实现漂移）。
- **错了的返工后果**：极低，字段不进入公开 `.mbti`。

### D-06：文件切分与零越界包边界
- **结论**：仅在 `src/fenwick/` 内新建 `moon.pkg`（仅导入 `fluxionlab/delta`）、`sanitize.mbt`、`fenwick.mbt`、`span_max_tree.mbt`、`scroll_anchor.mbt`、`fenwick_wbtest.mbt`、`fenwick_test.mbt`，并通过 `bash scripts/update-mbti.sh` 生成 `src/fenwick/pkg.generated.mbti`；绝不触碰 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包或 `.deps/delta`。
- **理由**：满足 Q-01 与队列「各项共同约定」强隔离单向包边界，确保 3 路并行 worktree 合入 `main` 零冲突。
- **证据位置**：`docs/headless/headless.md` 各项共同约定 & Q-01 边界、`scripts/ci.sh`（自动扫描 `find ./src -name "moon.pkg"`）。
- **被否替代方案**：提前在 `src/headless.mbt` 做门面重导出（违反 Q-01 边界并与 Q-05 冲突）。
- **错了的返工后果**：违反硬边界会在 PR 合入与验收阶段被立即阻断。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| `R-01` | `100,000` 行、`1e7 px` 大坐标下，BIT `add_delta` 经多轮随机单点更新后，在 `native`/`js`/`wasm-gc` 三后端上的浮点累加误差是否超出可接受精度（`< 1e-6 px`）或导致 `index_at_offset` 边界偏移 | `D-01`、`D-02` | **消除里程碑：`M-01`**。在 `M-01` 单测中构造 `100,000` 行 × `100.0 px`（总高 `1e7 px`）及含非二进小数变高的 1,000+ 轮随机单点更新，在三后端逐项与朴素前缀和比对；若非二进小数高频反复增减出现显著漂移（`> 1e-6 px`），则引入定期阈值重建或整数/高精度补偿（按实测触发，不提前过度设计）。实测 2,000 轮随机 + 2,000 轮热行 0 更新后三后端误差 `< 1e-6 px`，无需额外补偿（见 `evidence/cycle-1/verifier-clean-clone.txt`）。 | 已退休 |
| `R-02` | `@delta.ReorderInfo` 各类构造路径（`from_swap`、`from_reposition`、`from_permutation`、`from_moves` 含 `moved_count == 0` 与越界情形）在 `validate_reorder_info` 与 `apply_reorder` 中是否存在未预见的运行时 `abort` 或静默漏拦 | `D-03` | **消除里程碑：`M-01`**。在 `M-01` 构造覆盖全部 4 类 `ReorderInfo` 正常与非法变体的黑盒测试并在三后端运行；若某分支行为与 `.deps/delta` 源码不符，立即在 `validate_reorder_info` 补全校验分支。实测全部 4 类表示的正负与对抗变体在三后端 100% 通过且负向资格化拒绝漏拦（见 `evidence/cycle-1/verifier-clean-clone.txt`）。 | 已退休 |

注：按返工检验，两条风险的验证对象（`src/fenwick/` 代码）在立项期尚未创建，且消除它们均在 `M-01` 内局部闭环，不引发跨里程碑返工或改变整体方案，故排入首个里程碑 `M-01` 退休。

## 5. 验收契约

### 契约 C-01（对应核心目标 1：`FenwickHeights` 与 `validate_reorder_info`）
- **类别**：A 类（外部可执行判定器）
- **适用条件、应有结果与结束依据**：对 `src/fenwick/` 中的 `FenwickHeights` 与 `validate_reorder_info`，在 `native` / `js` / `wasm-gc` 三后端全部编译零警告并通过全量黑盒与白盒测试（含 `100,000` 规模随机单点变高与 `index_at_offset` 步数 `<= 18`、与朴素前缀和 100% 一致、`1e7 px` 精度稳定、全零/空表/非法 `splice`/非法 `ReorderInfo` 拦截及 `NaN`/`±Inf`/负值净化）后结束。
- **人口的权威来源**：`bash scripts/ci.sh` 自动枚举的 `./src/**/moon.pkg` 全部包及 `src/fenwick/*_{test,wbtest}.mbt` 全量测试用例。
- **信任基**：MoonBit 1.0 工具链（`moon fmt`、`moon info`、`moon check --deny-warn`、`moon test` 三后端）、`scripts/ci.sh` 与只读上游 `@delta`。
- **未知即失败**：任何测试失败、编译警告、`.mbti` 漂移或 `.deps/delta` 脏状态均导致 `scripts/ci.sh` 返回非零退出码并判失败。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：正向运行 `bash scripts/ci.sh` 全绿；在 `M-01` 验收时由独立验收者核验对抗输入与 `O(log N)` 步数上界在三后端均可拒绝退化实现。
- **立项基线切片运行**（`evidence/d0/baseline.txt`）：
  - 命令：`bash scripts/ci.sh`
  - 计数：通过 `1` 个包 / `1` 个既有根包测试，失败 `0`，未知 `0`（`src/fenwick/` 尚待创建）
  - 实测单位成本：5 次连续运行 `[292, 285, 276, 271, 287] ms`，中位 **285 ms**。

### 契约 C-02（对应核心目标 2：`SpanMaxTree` 与 `compute_anchor_scroll_adjustment`）
- **类别**：A 类（外部可执行判定器）
- **适用条件、应有结果与结束依据**：对 `src/fenwick/` 中的 `SpanMaxTree` 与 `compute_anchor_scroll_adjustment`，在 `native` / `js` / `wasm-gc` 三后端全部编译零警告并通过全量黑盒与白盒测试（含 `100,000` 规模 `set_span` 步数 `<= 17`、`max_span` `O(1)` 准确回退、固定种子随机交错操作与朴素最大值 100% 一致、头插/删除/上方变高/下方变高/边界钳制零跳变及 `NaN`/`±Inf`/负值免疫）后结束。
- **人口的权威来源**：同 C-01（`bash scripts/ci.sh` 覆盖 `src/fenwick/` 全量测试）。
- **信任基**：同 C-01。
- **未知即失败**：同 C-01。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：正向运行 `bash scripts/ci.sh` 全绿；`M-02` 验收时由独立验收者复验最大值回退、随机种子对照及锚点偏移不变量。
- **立项基线切片运行**（`evidence/d0/baseline.txt`）：同 C-01（`bash scripts/ci.sh` 中位 **285 ms**，当前 `1` 通过 / `0` 失败 / `0` 未知）。

### 契约 C-03（对应核心目标 3：包边界隔离与 PR+CI 合入 `main`）
- **类别**：A 类（外部可执行判定器）
- **适用条件、应有结果与结束依据**：
  1. 分支目录边界判定命令 `git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 输出的所有路径必须全部位于 `src/fenwick/` 或 `docs/headless-fenwick-and-span/` 下（0 条越界路径）；
  2. `bash scripts/ci.sh` 在工作树全绿；
  3. 合并最新 `origin/main` 后，PR Checks（`ubuntu-latest` & `macos-latest`）经 `gh pr checks headless-fenwick-and-span --watch` 100% 通过并经 `gh pr merge headless-fenwick-and-span --merge` 合入 `main`；
  4. 验收者在独立临时目录干净克隆 `origin/main`，执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿。
- **人口的权威来源**：Git 仓库提交树、GitHub Actions workflow（`.github/workflows/ci.yml`）与 `origin/main` 干净克隆。
- **信任基**：Git、`gh` CLI、GitHub Actions 及 `scripts/ci.sh`。
- **未知即失败**：任一越界文件、任一远端 Check 失败/未注册、或干净克隆 `ci.sh` 非零退出均判失败。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：目录边界命令 + `bash scripts/ci.sh` + `gh pr checks --watch` + 干净克隆验证。
- **立项基线切片运行**（`evidence/d0/baseline.txt`）：
  - 命令：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` → `0` 条越界文件（通过 `0` / 失败 `0` / 未知 `0`）；`gh auth status` 已认证；本地 `ci.sh` 中位 **285 ms**。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|
| `M-01` | `已完成` | 无 | `REQ-01`, `REQ-02`, `REQ-05(a,b,e)`, `REQ-06(本地边界与CI)` | `R-01`, `R-02` | `remaining-milestones(down)` | 1 |
| `M-02` | `已完成` | `M-01` | `REQ-03`, `REQ-04`, `REQ-05(a-e)`, `REQ-06(本地边界与CI)` | 无 | `remaining-milestones(down)` | 1 |
| `M-03` | `开放` | `M-02` | `REQ-06(合入main与干净克隆验收)` | 无 | `remaining-milestones(down)` | 1 |

### M-01（竖切：`FenwickHeights` + `validate_reorder_info` + 100k / `1e7 px` 验证）
- **可观察结果**：`src/fenwick/` 可独立编译并被 `scripts/ci.sh` 自动纳管；`FenwickHeights` 与 `validate_reorder_info` 实现全部 API 与净化规则；`100,000` 行随机更新与 `index_at_offset` 白盒步数 `<= 18` 且与朴素前缀和 100% 一致；`1e7 px` 大坐标精度与三后端行为一致；非法 `splice`/`ReorderInfo` 全部被拒。
- **验收命令**：
  - `bash scripts/ci.sh`
  - `git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD`（仅含 `src/fenwick/` 与 `docs/headless-fenwick-and-span/`）
- **量反映不了的完成条件**：
  1. `src/fenwick/moon.pkg` 仅导入 `fluxionlab/delta`；
  2. `src/fenwick/pkg.generated.mbti` 由 `bash scripts/update-mbti.sh` 生成且与源码零漂移；
  3. 风险 `R-01`（`1e7 px` 三后端误差 `< 1e-6 px`）与 `R-02`（4 类 `ReorderInfo` 正负用例）具备实测证据。
- **初始步划分**：
  - `M-01-S1`：创建 `src/fenwick/moon.pkg`、`sanitize.mbt`、`fenwick.mbt`、`fenwick_wbtest.mbt`、`fenwick_test.mbt`，运行 `bash scripts/update-mbti.sh` 与 `bash scripts/ci.sh`，核验边界后提交检查点并推送 `origin headless-fenwick-and-span`。

### M-02（完整能力：`SpanMaxTree` + `compute_anchor_scroll_adjustment` + 全量对抗矩阵）
- **可观察结果**：`SpanMaxTree` 实现 `O(log N)` 单点更新（`100,000` 规模白盒步数 `<= 17`）、`O(1)` 全局最大值查询、最大值缩小/删除精确回退与确定性随机序列朴素对照 100% 一致；`compute_anchor_scroll_adjustment` 在头插、上方删除、上方变高、下方变高、边界钳制及非有限输入下零跳变、零 `NaN`。
- **验收命令**：
  - `bash scripts/ci.sh`
  - `git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD`（仅含 `src/fenwick/` 与 `docs/headless-fenwick-and-span/`）
- **量反映不了的完成条件**：
  1. `SpanMaxTree` 与 `compute_anchor_scroll_adjustment` 全部公开签名反映于 `src/fenwick/pkg.generated.mbti` 且零漂移；
  2. 全量测试覆盖 Q-01 验收约束中的每一项且全部使用固定确定性种子；
  3. 严禁触碰 `src/fenwick/` 与 `docs/headless-fenwick-and-span/` 之外的任何文件。
- **初始步划分**：
  - `M-02-S1`：新增 `src/fenwick/span_max_tree.mbt`、`src/fenwick/scroll_anchor.mbt`，补齐 `fenwick_wbtest.mbt` 与 `fenwick_test.mbt` 的完整矩阵，运行 `bash scripts/update-mbti.sh` 与 `bash scripts/ci.sh`，提交检查点并推送 `origin headless-fenwick-and-span`。

### M-03（合入 `main` 与干净克隆终验）
- **可观察结果**：分支合并最新 `origin/main`（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），本地 `bash scripts/ci.sh` 全绿，推送至 `origin headless-fenwick-and-span`，创建 PR 并确认 GitHub Actions `ubuntu-latest` 与 `macos-latest` 检查全部通过后经 `gh pr merge headless-fenwick-and-span --merge`（不传 `--delete-branch`）合入 `main`；验收者在 `origin/main` 的独立干净克隆上运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿。
- **验收命令**：
  - `gh pr view headless-fenwick-and-span --json state,mergedAt,mergeCommit`（`state == "MERGED"`）
  - 独立临时目录干净克隆 `origin/main` 执行：`DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`
- **量反映不了的完成条件**：
  1. 合并后 `origin/main` 上无任何越界文件修改（相对于合并前的 `main`，本 PR 仅新增 `src/fenwick/` 与 `docs/headless-fenwick-and-span/`）；
  2. `.deps/delta` 零污染。
- **初始步划分**：
  - `M-03-S1`：合入最新 `origin/main`、本地全检、推分支、开 PR、轮询并等待 `gh pr checks --watch` 全绿、执行 `gh pr merge headless-fenwick-and-span --merge`。

## 7. 估算与硬预算

- **预计总圈数 `C = 3`**：
  - 依据：3 个高内聚里程碑各 1 步；本地 `bash scripts/ci.sh` 实测中位 **285 ms**（加入 100k 测试后预计 < 3s），假设每步工作者墙钟 2–5 分钟、每圈验收墙钟 1–3 分钟、M-03 含 GitHub Actions 远端 CI 约 2–5 分钟；下一次核对点为 `M-01` 验收完成后。
  - 注：项目尚无历史同类任务实测统计，以上工作者/验收墙钟为初始假设，将在各轮 `retro.md` 中用实测替换。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task 价值判断；已用量：`0 美元`）。
  - 首次立项修订上限：`3` 轮（来源：协议固定规则；已用量：`0/3`）。
  - 圈数与时间：Task 未规定额外硬上限。
