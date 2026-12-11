# headless 项目画像

## 1. 项目定位

`fluxionlab/headless` 是 FluxionLab 全栈跨端技术栈的 **L2 纯 MoonBit 跨端无头集合/区间投影与事务状态机库**，直接构建在 L0 无环响应式与集合代数内核 `fluxionlab/delta`（`@delta`）之上，并严格遵循跨仓规范 [`docs/l2-architecture-and-seam-contract.md`](l2-architecture-and-seam-contract.md)。

核心职责：**将与物理输入设备及渲染宿主 100% 正交的复杂数据结构投影、集合游标/区间选区代数、逆 Patch 撤销历史栈以及细粒度表单校验图，统一实现为纯粹的 `@delta` 响应式信号与 `O(|Δ|)` 增量派生集合，供三大 L3 宿主组（Web `fluxionlab/facet`、Desktop `macOS + Windows`、Mobile `fluxionlab/basis`）直接绑定复用。**

---

## 2. 准入边界纪律：「白名单先行」与「黑名单禁令」

### 2.1 首期白名单（100% 纯集合/区间/代数状态机，零宿主视口耦合）

1. **增量虚拟滚动与网格切片器（`VirtualList` / `VirtualGrid`）**：
   - 输入：源 `@delta.RxList[T]`、可追踪视口尺寸与滚动偏移读取闭包 `() -> Double`（千万像素 `Double` 精度，对 `NaN`/`±Infinity`/`Int32::MAX` 溢出与橡皮筋越界滚动完全免疫）、`overscan : Int32`、以及动态实测行高回填表（Fenwick 前缀树实现 `O(log N)` 单点测量更新与二分定位；结构性中部 `Splice` 复杂度明确界定为 `O(N)` 数组移位或分块索引优化），支持 `scroll_to_index` 与上方尺寸变化滚动锚定补偿（Scroll Anchoring）。
   - **`@delta` 实现铁律（防 `ReplaceAll` 与防 `SetAt` 行销毁）**：
     - 在 `@list.RxList::derived` 中追踪滚动偏移与视口信号时，**必须使用 `PatchTrackContext::track_atom_with` / 自定义增量信号通道**，严禁使用 `track_atom_fallback`（后者会触发 `FallbackFullRecompute` 并发出全量 `ListPatch::ReplaceAll`）；同帧批处理 `apply_patch` 中须基于批后 `source` 终态计算窗口净差分，避免中间下标错位。
     - `VirtualItem[T]` 的槽位坐标字段（`index`、`start_px`、`size_px`）**必须设计为挂靠该可见槽位子 `OwnerScope` 的只读 `@core.Computed` 信号**，确保上方某行实测高度变化导致后续 20 个可见行 `start_px` 平移时，仅触发 `O(1)` 坐标信号更新，**零 `ListPatch::SetAt` 行卸载重建**。
2. **层级树增量拍平投影（`TreeProjection`）**：
   - 输入：响应式层级子节点源 + 展开键集合；输出：`@delta.RxList[FlatTreeNode[K, T]]`。
   - **`@delta` 实现铁律（防动态订阅泄漏与 `RxSet` 状态撕裂）**：
     - `@delta` 的 `PatchTrackContext::track_channel` 绑定于 `eval_scope`，在 `apply_patch` 期间无法单独退订！因此 `TreeProjection` **必须**只通过 `ctx.track_channel_same` 追踪一个内部多路复用 `PatchChannel`，并在外部 `Map[K, @patch.PatchSubscription]` 中手动管理各展开子列表的 `on_change` 订阅——节点折叠或移除时立即 `sub.dispose()`！
     - `FlatTreeNode[K, T]` 的 `depth`、`has_children`、`is_expanded` 一律暴露为只读 `@core.Computed`（**严禁直接暴露 `@set.RxSet::has` 的内部可变 `Atom[Bool]`**，防止外部误调 `.set(true)` 破坏 `RxSet` 内部一致性），展开切换统一走 `TreeProjection::toggle(key)` / `set_expanded(key, Bool)`。
3. **集合游标步进与键控区间多选代数（`Selection & Collection Cursor`）**：
   - 由于 `FlatTreeNode[K, T]` 与 `VirtualItem[T]` 内含信号类型（不满足 `@delta.create_selection` 要求的 `T : Hash + Eq`），键控选区统一基于 `@delta/selection.Selector` 与键提取函数 `(Row) -> K` 构建；
   - 提供 Web `aria-activedescendant` 与 Desktop `@locus` 共用的**集合内部活动游标步进**（上下项、树节点左键收起/跳父级、右键展开/进首子级、`Home`/`End`/`PageUp`/`PageDown`）与 **`anchor + active` Shift 连续区间选区状态机**。
4. **多维数据表格投影模型（`TableModel` / `ColumnSpec`）**：
   - 列宽 `Atom[Double]`（非负有限值校验）、显隐 `Atom[Bool]`、**响应式左/右钉选 `Atom[ColumnPin]`**、基于 `ListPatch::Reorder` 的列顺序重排，以及多列排序过滤组合管道。
5. **受作用域托管的逆 Patch 撤销/重做栈（`HistoryStack`）**：
   - **生命周期与重入铁律**：`HistoryStack` 自带子 `OwnerScope`（自动吸附父级环境 `OwnerScope`），销毁时**立即清空 `past` 与 `future` 闭包数组并归零 `RetainedDiagnostics.retained_history_commands`**；`undo()` / `redo()` 全程受 `is_applying : Bool` 重入锁保护（防止自动录制监听器在回放逆变更时误清空 `future` 栈），`can_undo` / `can_redo` 暴露为只读 `@core.Computed[Bool]`。
   - **精确代数语义声明**：`Atom` 与 `RxList` 的 `Splice`/`SetAt`/`Swap`/`Reposition` 支持严格 `O(|Δ|)` 保序求逆（注：`RxList::sort_self` 产生的 `Sort` 置换因上游 `ReorderInfo` 仅暴露全排列遍历，求逆为 `O(N)`）；`@delta` 的 `RxMap` 与 `RxSet` 为插入序容器，但 `MapPatch::Delete` / `SetPatch::Delete` 不携带原始插入位置下标，因此对 `RxMap`/`RxSet` 的逆 Patch 恢复保证**键值/集合成员等价性**（对顺序敏感的数据源应建模为 `RxList`）。
6. **细粒度响应式表单与基准重锚定校验模型（`FormModel` / `FieldState`）**：
   - `FieldState[T]` 持有响应式基准值 `initial`（支持表单保存后调用 `commit_initial()` 原位重锚定 `dirty = false` 及 `reset()` 回滚，无需重建 UI 绑定），同时提供自定义相等比较器 `new_with_eq` 与确定性 `dispose()`。

### 2.2 首期黑名单（严禁闭门凭空设计，须遵循 Rule of Two 后置下沉）

以下强耦合操作系统窗口或输入硬件物理特性的模块首期严禁写入本仓：
- **窗口级 Tab 焦点环与焦点陷阱（Window Focus Ring / Trap）**（明确归属 Desktop L3 框架层与浏览器原生 DOM）；
- **浮层视口碰撞定位（Popover / Tooltip Positioning）**；
- **触摸手势速度继承与弹簧物理中断动画**；
- **系统菜单栏与原生页面路由导航栈**。

---

## 3. 子包分层与并行解耦架构

- `src/diag/`（`fluxionlab/headless/diag`）：`HeadlessTracker` 与 `RetainedDiagnostics`（统计存活投影/历史栈/字段实例数及驻留历史命令数，满足 L2 双重 `diagnostics().is_clean()` 门禁）。最底层包，零内部依赖。
- `src/virtualizer/`（`fluxionlab/headless/virtualizer`）：极值安全 `compute_fixed_virtual_range`、槽位响应式 `VirtualItem[T]`、Fenwick 动态高度 `VirtualList` / `VirtualGrid` 与滚动锚定。依赖 `@delta`、`src/diag`。
- `src/tree_view/`（`fluxionlab/headless/tree_view`）：只读信号 `FlatTreeNode[K, T]`、手动子列表订阅池 `TreeProjection` 与树游标导航。依赖 `@delta`、`src/diag`。
- `src/table/`（`fluxionlab/headless/table`）：全响应式 `ColumnSpec[K]`、`TableModel` 与键控区间选区。依赖 `@delta`、`src/diag`。
- `src/history/`（`fluxionlab/headless/history`）：作用域自动清理、防重入 `HistoryStack` 与 `@delta` 容器逆 Patch 录制器。依赖 `@delta`、`src/diag`。
- `src/form/`（`fluxionlab/headless/form`）：支持 `reset` / `commit_initial` 的 `FieldState[T]` 与增量聚合 `FormModel`。依赖 `@delta`、`src/diag`。
- `src/`（根门面 `fluxionlab/headless`）：统一重导出各子包核心公开类型与构造器。

---

## 4. 演进里程碑（5 个业务子包仅依赖 `delta` + `diag`，可完全并行扇出）

1. **M1 — `virtualizer`**：完成基于 `track_atom_with` 与槽位子 Scope 信号的定高/动态变高 `VirtualList`、`scroll_to_index` 与滚动锚定，验证滚动单步最小 `Splice` 与上方变高零 `SetAt` 不变量。
2. **M2 — `tree_view`**：完成多路复用通道 + `Map[K, PatchSubscription]` 的 `TreeProjection` 及树游标步进/键控区间选区，验证反复折叠/展开零订阅泄漏与 `O(|Δ_visible|)` Patch 复杂度。
3. **M3 — `history`**：完成 `Atom` / `RxList` / `RxMap` / `RxSet` 自动事务录制器、合并窗口（Coalescing Window）与重入安全回放测试。
4. **M4 — `form` & `table`**：完成动态 `FieldArray` 增量表单聚合校验器、`TableModel` 多列钉选/排序/过滤管道及 `tree_view |> virtualizer` 联合集成测试。

---

## 5. 开发纪律与门禁命令

- 接口更新：`bash scripts/update-mbti.sh`（严禁裸跑 `moon info`）。
- 标准验收门禁：`bash scripts/ci.sh`（三后端零警告编译与测试全绿）。
