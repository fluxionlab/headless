# headless 项目画像

## 1. 项目定位

`fluxionlab/headless` 是 FluxionLab 全栈跨端技术栈的 **L2 纯 MoonBit 跨端无头集合/区间投影与逆 Patch 事务状态机库**，直接构建在 L0 无环响应式与集合代数内核 `fluxionlab/delta`（`@delta`）之上，并严格遵循跨仓规范 [`docs/l2-architecture-and-seam-contract.md`](l2-architecture-and-seam-contract.md)。

它在整个五端体系中的核心职责是：**将与端物理输入模态（鼠标 vs 触屏）和渲染宿主（DOM vs GPU 场景图 vs 原生控件树）100% 正交的复杂 UI 数据结构投影与事务状态机——包括百万级虚拟滚动窗口切片、层级树拍平投影、多维数据表格模型、基于代数逆 Patch 的撤销/重做栈以及细粒度表单校验依赖图——统一沉淀为纯粹的 `@delta` 响应式信号与 `O(|Δ|)` 增量派生集合，供三大 L3 宿主组（Web `fluxionlab/facet`、Desktop `macOS + Windows`、Mobile `fluxionlab/basis`）直接绑定复用。**

---

## 2. 准入边界纪律：「白名单先行」与「黑名单禁令（防过度抽象）」

为彻底杜绝在尚未跑通全部 L3 原生宿主前“闭门臆造通用组件”导致后续构造 L3 时接口错位，本仓库严格执行**准入黑白名单制**：

### 2.1 首期白名单（100% 纯集合/区间/代数状态变换，无视口宿主耦合）

1. **增量虚拟滚动与网格切片器（`VirtualList` / `VirtualGrid`）**：
   - 输入：源列表 `@delta.RxList[T]`、视口尺寸 `Atom[Double]`、滚动偏移 `Atom[Double]`（采用 `Double` 确保千万像素列表零 `f32` 精度崩塌）、预加载缓冲 `overscan : Int32` 以及定高或动态实测高度表（接收 Web `ResizeObserver` 或 Native `@layout` 回填的真实尺寸，内部以树状数组 Fenwick Tree 维护 `O(log N)` 前缀偏移与二分索引定位）；
   - 输出：可见窗口派生 `@delta.RxList[VirtualItem[T]]`（滚动步进时严格发出最小 `ListPatch::Splice` 增量增删首尾进出项，严禁发出全量 `ReplaceAll`！）及总滚动域尺寸 `total_size : Atom[Double]`。
2. **层级树增量拍平投影（`TreeProjection`）**：
   - 输入：响应式嵌套树节点源 + 展开键集合 `@delta.RxSet[K]`；
   - 输出：可见扁平列表 `@delta.RxList[FlatTreeNode[K, T]]`（携带 `depth : Int32`、`has_children : Atom[Bool]`、`is_expanded : Atom[Bool]`）。折叠或展开任意节点仅产生对应可见子树区间的单次 `ListPatch::Splice`，复杂度严格为 `O(|Δ_visible|)`，可与 `VirtualList` 及 `@delta.create_selection` 无缝管道串联。
3. **多维数据表格投影模型（`TableModel`）**：
   - 响应式列规格（列宽 `Atom[Double]`、显隐、左/右钉选 `ColumnPin`、基于 `ListPatch::Reorder` 的列顺序重排）、多列排序/过滤组合管道，以及行级/单元格级 `O(1)` 选区坐标管理。
4. **基于代数逆 Patch 的事务撤销/重做栈（`HistoryStack` / `UndoRedo`）**：
   - 发挥 `@delta` 结构化 `ListPatch`、`MapPatch`、`SetPatch` 与 `Atom` 变更记录可求逆的代数优势，定义逆操作 `invert`、事务分组与高频连续操作合并窗口（Coalescing Window），实现零全量状态深拷贝的 `O(|Δ|)` 内存级撤销/重做。
5. **细粒度响应式表单与联动校验模型（`FormModel` / `FieldState`）**：
   - 逐字段独立追踪 `value`、`touched`、`dirty`（相对初始值自动相等短路）与校验错误信号；动态字段数组基于 `@delta.RxList` 增量聚合表单级 `is_valid : Atom[Bool]` 与 `dirty_count : Atom[Int32]`，字段随 `@delta.OwnerScope` 卸载时自动剥离校验图。

### 2.2 首期黑名单（严禁闭门凭空设计，须遵循 Rule of Two 后置下沉）

以下强耦合具体操作系统窗口、输入设备物理特性或浏览器原生行为的模块，**首期严禁写入本仓库**：
- 浮层锚点定位与视口碰撞翻转（Popover / Tooltip Positioning — Web 有原生 Popover API / CSS Anchor，Desktop 有多屏窗口溢出，Mobile 用 BottomSheet 替代）；
- 键盘焦点环与焦点陷阱（Focus Ring / Focus Trap — Web 依赖 DOM `tabindex`，Mobile 无键盘焦点环）；
- 触摸手势速度继承与弹簧物理动画中断控制器；
- 多窗口全局菜单栏与系统快捷键路由；
- 页面路由与移动端手势导航栈生命周期。

> **演进准则**：黑名单能力必须等首个 Native L3（如 Desktop macOS）与既有 Web L3（`fluxionlab/facet`）均跑通真实业务实现后，对照两端真实代码，确认存在 `>= 2` 处完全同构的状态机逻辑（Rule of Two）时，再立项提取入本仓。

---

## 3. 技术目标与不变量

1. **零外部平台依赖**：本仓**仅依赖** `fluxionlab/delta`（严禁依赖 `fluxionlab/layout`、`fluxionlab/locus` 或任何 `extern "js"` / `extern "C"` FFI）。
2. **严格的 `O(|Δ|)` / `O(log N)` 增量复杂度断言**：
   - `VirtualList` 在百万项源列表中滚动 1 行高度时，下游可见 `RxList` 发出的 `ListPatch` 增删项数必须严格等于进出视口的行数（`O(|Δ_window|)`），严禁 `O(N)` 扫描全表；
   - `TreeProjection` 折叠一个含 `k` 个可见后代的节点时，必须只发出一条删除 `k` 项的 `Splice` Patch，其余兄弟子树映射闭包调用次数严格为 `0`。
3. **Perceus 零内存泄漏**：所有无头投影实例必须支持 `@delta.OwnerScope` 自动销毁清理；单测结尾断言 `rt.diagnostics().is_clean()` 且内部无悬垂订阅。
4. **跨仓标量契约一致**：所有列表索引、树深度、计数统一为 `Int32`；所有滚动像素偏移、行高、列宽统一为 `Double`（逻辑像素），100% 遵守 [`docs/l2-architecture-and-seam-contract.md`](l2-architecture-and-seam-contract.md)。
5. **三后端一等公民门禁**：`--target native`、`--target js`、`--target wasm-gc` 编译零警告、测试 100% 全绿。

---

## 4. 子包分层与代码职责

5 个子包彼此相互独立（均仅依赖 `fluxionlab/delta`），天然支持多个 Agent 工作树完全并行开发且零 `.mbti` 冲突：

- `src/virtualizer/`（`fluxionlab/headless/virtualizer`）：定高与动态变高 `VirtualList`、二维 `VirtualGrid`、Fenwick 前缀偏移索引树与可见区间 `RxList` 增量派生器。
- `src/tree_view/`（`fluxionlab/headless/tree_view`）：`TreeProjection` 响应式层级树增量拍平算子、展开态联动与路径定位辅助。
- `src/table/`（`fluxionlab/headless/table`）：`TableModel` 响应式列宽/钉选/重排、多列排序过滤组合与表格二维选区坐标。
- `src/history/`（`fluxionlab/headless/history`）：`HistoryStack` 逆 Patch 代数求逆、事务合并窗口与 `can_undo` / `can_redo` 响应式信号。
- `src/form/`（`fluxionlab/headless/form`）：`FieldState`、`FormModel`、动态 `FieldArray` 与增量聚合脏值/校验图。
- `src/`（根门面 `fluxionlab/headless`）：轻量门面重导出各子包核心公开类型与构造器。

---

## 5. 推荐演进里程碑（支持并行扇出开发）

由于 5 个子包互不依赖、仅共同依赖 `@delta`，既可串行推进，也可直接通过 `parallel-supervisor` 一次性并行扇出：

1. **M1 — `virtualizer`**：定高 `O(1)` 与动态实测变高 `O(log N)` Fenwick 索引虚拟列表 + 二维虚拟网格，含百万行 `Double` 精度滚动无抖动测试与最小 `Splice` Patch 计数断言。
2. **M2 — `tree_view`**：响应式层级树 `O(|Δ_visible|)` 增量拍平投影，含深层子树展开/折叠/源子节点动态增删重排组合测试。
3. **M3 — `history`**：支持 `Atom`、`RxList`（`ListPatch` 求逆）、`RxMap`（`MapPatch` 求逆）、`RxSet` 的事务级 `UndoRedo` 历史栈与合并窗口。
4. **M4 — `form` & `table`**：细粒度表单依赖校验聚合器与多列数据表格投影模型，以及 `tree_view |> virtualizer` 大纲虚拟滚动联合集成测试。

---

## 6. 编码原则、上游入口与 CI 门禁

- **上游只读契约**：`../delta/src/pkg.generated.mbti` 及 `../delta/src/{core,patch,list,list_ops,map,set,selection}/pkg.generated.mbti`（重点使用 `@list.RxList::derived`、`@patch.PatchableComputed` 与 `@selection` 选区原语，严禁手写低效全量 `autorun` 重建数组冒充增量派生！）。
- **统一本地门禁（A 类验收契约）**：
  ```bash
  bash scripts/ci.sh
  ```
