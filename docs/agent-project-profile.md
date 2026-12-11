# headless 项目画像

## 1. 项目定位

`fluxionlab/headless` 是 FluxionLab 全栈跨端软件栈的 **L2 纯 MoonBit 跨端无头集合/区间投影与事务交互状态机库**，直接建立在 L0 增量响应式与集合代数底座 `fluxionlab/delta`（`@delta`）之上，并遵循跨仓接缝规范 [`docs/l2-architecture-and-seam-contract.md`](l2-architecture-and-seam-contract.md)。

它将与物理输入硬件及具体渲染宿主完全正交的高阶 UI 数据投影、集合游标/区间选区、逆 Patch 撤销历史栈与表单依赖校验模型，沉淀为纯粹的 `@delta` 响应式信号与增量派生集合，供 L3 Web（`fluxionlab/facet`）、Desktop（`macOS + Windows`）与 Mobile（`fluxionlab/basis`）直接复用。

本仓库的权威工程规则为 `docs/agent-project-profile.md`（本文件）、跨仓契约 `docs/l2-architecture-and-seam-contract.md` 与门禁脚本 `scripts/ci.sh`。

## 2. 功能目标与准入边界

### 长期产品目标与核心概念（首期白名单）

1. **增量虚拟滚动与二维网格切片（Virtualizer）**：面向海量源集合，支持定高与动态实测尺寸回填、千万像素无精度抖动的窗口切片计算、`scroll_to_index` 与尺寸变动滚动锚定补偿，增量派生可见窗口 `RxList`（仅对进出视口项发出最小结构化增删 Patch，且不因上方高度微调无谓触发存活可见行的 `SetAt` 重建）。
2. **层级树增量拍平投影（Tree Projection）**：将响应式层级树与展开键集合以 `O(|Δ_visible|)` 复杂度增量投影为可见扁平 `RxList`，折叠或展开子树仅产生对应可见区间的局部 Patch 且绝不泄漏已折叠分支的响应式订阅。
3. **集合内部游标导航与键控区间选区（Collection Cursor & Range Selection）**：提供跨 Web `aria-activedescendant` 与 Desktop 场景图通用的有序集合/树形游标步进代数（上下项、父子层级进退、首尾翻页）以及基于业务键的 单选 / 多选 / `anchor + active` 连续区间选区状态机。
4. **多维数据表格无头模型（Table Model）**：响应式列宽、显隐、左/右钉选、列顺序重排，以及多列组合排序与过滤投影管道。
5. **逆 Patch 事务历史栈（Undo / Redo History）**：基于 `@delta` 变更事件与逆操作构建支持高频连续变更合并窗口、回放防重入保护与作用域销毁自动清空驻留闭包的撤销/重做引擎。
6. **细粒度响应式表单校验模型（Form Model）**：支持逐字段独立值、触碰态、支持保存后原位重锚定基准值的脏态（`dirty`）、跨字段联动校验及动态字段数组的增量聚合状态。

### 明确的非目标（首期黑名单——防过早空对空抽象）

- 严禁依赖 `fluxionlab/layout`、`fluxionlab/locus`、浏览器 DOM 或任何操作系统原生 API；
- **首期严禁闭门设计强耦合宿主窗口或输入硬件物理特性的交互模块**——包括窗口级 Tab 焦点环与焦点陷阱（归属 Desktop L3 与浏览器 DOM）、浮层视口碰撞定位（Popover Positioning）、触摸手势弹簧物理中断控制器以及原生页面导航栈。此类能力须待首个 Native L3 与 Web `facet` 均跑出真实业务实现后，严格按 Rule of Two（出现两处以上同构状态机）再行下沉。

## 3. 技术目标

1. **Perceus 零泄漏保证**：所有投影实例、历史栈与表单模型必须支持挂靠 `@delta.OwnerScope` 确定性清理（包括清空历史栈驻留闭包与退订动态子集合监听）；单测须同时验证本库 `RetainedDiagnostics` 与 `@delta.Runtime::diagnostics()` 严格归零。
2. **严格的增量时间复杂度**：虚拟窗口步进、树节点折叠展开、选区切换与单字段表单编辑的派生重算次数必须严格与可见变更规模 `O(|Δ|)`（或动态尺寸索引的 `O(log N)`）成正比，严禁以 `ReplaceAll` 全量重算冒充增量投影；每类算子须有显式的闭包执行计数与 Patch 断言测试。
3. **跨仓度量衡与极值鲁棒性**：严格遵守 [`docs/l2-architecture-and-seam-contract.md`](l2-architecture-and-seam-contract.md)（索引/深度采用 `Int32`、滚动像素与尺寸采用 `Double`），并对 `NaN`、`±Infinity`、整型边界溢出与越界橡皮筋滚动保持完全免疫。
4. **三后端一等公民全绿**：全部源码与测试必须在 `--target native`、`--target js`、`--target wasm-gc` 三个后端下编译零警告且测试 100% 通过。

## 4. 代码职责

各业务投影领域彼此正交（均仅依赖 `fluxionlab/delta` 与基础存活诊断包），支持在 `src/` 下按独立子包完全并行演进且互不产生 `.mbti` 合并冲突：

- 基础存活诊断计数层（`RetainedDiagnostics`）；
- 虚拟滚动与二维网格窗口投影子包；
- 层级树增量拍平与树游标子包；
- 多维数据表格与键控区间选区子包；
- 逆 Patch 事务撤销/重做历史栈子包；
- 细粒度响应式表单与校验聚合子包；
- `src/`（根包 `fluxionlab/headless`）：轻量统一门面（Facade）。

## 5. 编码与修改原则

1. **根因修复原则**：遇到多余的 `ReplaceAll` / `SetAt` Patch、重复订阅或边界下标偏移时，必须在增量 Patch 状态转移层面定位根因，不得退回全量快照重算。
2. **生成文件纪律**：所有 `pkg.generated.mbti` 由 `bash scripts/update-mbti.sh` 自动生成并纳入 Git 跟踪，严禁手工编辑，亦严禁不带路径裸跑 `moon info` 触碰 `.deps/delta`。
3. **只读状态保护**：对外暴露的派生状态信号不得泄露可被调用方直接 `.set()` 篡改从而破坏容器内部不变量的底层私有缓存句柄。
4. **外部仓库只读纪律**：上游 `fluxionlab/delta`（工作区软链 `.deps/delta`）对本仓库严格只读，严禁修改本仓库之外的任何文件。

## 6. 调研入口

- **本仓与跨仓权威规范**：`docs/agent-project-profile.md`、`docs/l2-architecture-and-seam-contract.md`、`AGENTS.md`、`scripts/ci.sh`。
- **上游 `@delta` 接口契约（严格只读）**：`.deps/delta/src/pkg.generated.mbti` 及 `.deps/delta/src/{core,patch,list,list_ops,map,set,selection}/pkg.generated.mbti`（运行 `bash scripts/ensure-deps.sh` 后自动就绪；立项设计时注意核对 `RxList::derived` 与 `PatchTrackContext` 各追踪方法的全量回退 vs 增量路由差异、`track_channel` 的作用域绑定生命周期、`Selection` 的 `Hash + Eq` 类型约束，以及 `RxMap`/`RxSet` 插入序与删除 Patch 的信息边界）。

## 7. 测试与运行环境

- **标准门禁命令（A 类可执行验收契约）**：
  ```bash
  bash scripts/ci.sh
  ```
  依次强制检查：`.deps/delta` 工作区链接、`moon fmt --check`、全子包 `.mbti` 接口零漂移且无未跟踪残留、三后端（`native` / `js` / `wasm-gc`）`moon check --deny-warn` 与 `moon test` 全量通过，以及上游 `.deps/delta` 零改动。
- **外部资源与并发说明**：全部测试均为纯内存确定性响应式与集合代数断言，支持多个 Git worktree 完全并行独立运行 `bash scripts/ci.sh`。
