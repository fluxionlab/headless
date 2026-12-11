# FluxionLab L2 全局架构与跨层拼接契约（L2 Panorama & Seam Specification）

> **权威契约声明**：本文档在 `fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 三个 L2 仓库中字节级完全一致地同步维护，是独立开发会话（Agent Session）并行实现 L2 各模块、并确保后续构建 L3（Web `facet`、Desktop `macOS + Windows`、Mobile `basis`）时**零接口错位、零坐标/类型阻抗、零循环依赖**的最高跨仓规范。任何修改跨包边界类型的提案必须首先对照本文档核验并同步更新三仓副本。

---

## 1. 全栈分层拓扑与单向依赖铁律（Vertical Unification & Tri-Group L3）

FluxionLab 采用 **「纵向 L0~L2 五端 100% 纯 MoonBit 同构统一 + 横向 L3 按物理宿主本质拆分为三组」** 的终极架构：

```
┌───────────────────────────────────────────────────────────────────────────────┐
│                   应用业务代码：状态与领域逻辑 100% 跨五端共享                   │
├───────────────────────────────────────────────────────────────────────────────┤
│ L1: fluxionlab/axiom    — 声明式实体关系引擎、业务规则、端云同构增量 Patch 同步   │
├───────────────────────────────────────────────────────────────────────────────┤
│ L0: fluxionlab/delta    — Arena 无环响应式信号 + O(|Δ|) 集合 Patch 代数内核     │
├───────────────────────────────────────────────────────────────────────────────┤
│ L2: 跨端无头与几何/图形共核 (100% 纯 MoonBit，native / js / wasm-gc 三后端全绿)  │
│     ├─ fluxionlab/layout   : 增量 Flexbox/Grid 布局求解器与文本测量缓存         │
│     ├─ fluxionlab/locus    : 保留模式 2D 矢量场景图、脏矩形追踪与几何命中测试     │
│     └─ fluxionlab/headless : 跨端无头集合/区间投影与逆 Patch 事务交互状态机       │
├───────────────────────┬───────────────────────────┬───────────────────────────┤
│   L3-Group 1: Web     │   L3-Group 2: Desktop     │   L3-Group 3: Mobile      │
│   (fluxionlab/facet)  │     (macOS + Windows)     │   (fluxionlab/basis)      │
│  --target js/wasm-gc  │     --target native       │     --target native       │
├───────────────────────┼───────────────────────────┼───────────────────────────┤
│ • 语义化 DOM 细粒度直绑 │ • 桌面高密度鼠键组件与多窗口 │ • 触控手势与单视口导航契约  │
│ • 浏览器原生 CSS 引擎   │ • GPU 保留模式场景图统一渲染 │ • 帧级扁平 CommandBuffer   │
│ • SSR / Hydration     │   (layout + locus 直驱)   │   直驱 UIKit / AndroidView│
│ • 局部嵌入 locus 画布   │ • 深度原生系统外骨骼对接：   │ • 100% 原生输入特权与混排  │
│   (Canvas2D / WebGPU) │   窗口/菜单/IME/无障碍/字体  │ • 局部嵌入 locus GPU 画布  │
└───────────────────────┴─────────────┬─────────────┴───────────────────────────┘
                                      │
          L4 系统驱动复用：macOS 与 iOS 在底层共享 CoreText + Metal + ObjC C-FFI 驱动
```

### 1.1 仓库间单向依赖 DAG（严禁越界引用）

1. **`fluxionlab/layout` → 仅依赖 `fluxionlab/delta`**：
   - **严禁**依赖 `fluxionlab/locus`、`fluxionlab/headless` 或任何浏览器/OS 宿主包。
2. **`fluxionlab/locus` → 仅依赖 `fluxionlab/delta`**：
   - **严禁**反向依赖 `fluxionlab/headless` 或硬绑定 `fluxionlab/layout`。
   - **解耦设计原因**：`locus` 既要在 Desktop L3 中作为受 `layout` 驱动的 UI 控件渲染树，也要在 Web (`facet`) 和 Mobile (`basis`) 中作为独立的 `<LocusSurface>` 自由矢量画布（海量图形图元无需承担 Flexbox/Grid 样式开销）。两者通过本文档第 2、3 节规定的统一几何标量、64 位代数句柄映射（`user_tag : UInt64`）与 `ShapedTextId` 在 L3 帧协调器中实现零转换对接。
3. **`fluxionlab/headless` → 仅依赖 `fluxionlab/delta`**：
   - **严禁**依赖 `fluxionlab/layout`、`fluxionlab/locus` 或任何 DOM / Native FFI API。它只消费与产出 `@delta` 原语（`Atom`、`Computed`、`RxList`、`RxMap`、`RxSet`、`PatchChannel`）。
4. **纯同构门禁**：三个 L2 仓库的核心代码**绝对禁止**出现 `extern "js"` 或平台专有 `extern "C"` 系统调用，必须在 `--target native`、`--target js`、`--target wasm-gc` 三个编译目标下 100% 编译零警告且单测全绿。

---

## 2. 统一标量、句柄、运动学矩阵与像素对齐契约

### 2.1 基础标量与句柄类型铁律

| 语义类别 | 强制 MoonBit 类型 | 规范说明与防坑设计依据 |
| :--- | :--- | :--- |
| **集合索引、长度与计数** | `Int32`（即 MoonBit `Int`） | 与 `@delta`（`RxList::at(Int32)`、`ListPatch::Splice(start~ : Int32, ...)`、`RetainedDiagnostics`）100% 对齐。 |
| **字符串与文本光标偏移** | `Int32`（**UTF-16 Code Unit** 偏移） | 统一采用 UTF-16 代码单元偏移（与 MoonBit `String`、JS/DOM、Apple `NSRange`、Windows DirectWrite、Android `CharSequence` 完全一致），严禁混用 UTF-8 字节偏移或 Unicode 码点索引导致 Emoji / CJK 扩展字符光标错位崩溃。 |
| **Arena 节点代数句柄** | `#valtype` 包装结构体 `{ priv index : Int32, priv gen : Int32 }` | 如 `LayoutNodeId`、`SceneNodeId`。**严禁对外暴露 `pub fn new(index, gen)`**（防止伪造裸下标句柄），仅暴露哨兵 `invalid()`（`gen == 0`）以及无损打包方法 `to_u64() -> UInt64` / `from_u64(UInt64)`（`((gen.reinterpret_as_uint().to_uint64()) << 32) \| index.reinterpret_as_uint().to_uint64()`）。 |
| **跨仓节点关联标签 (`user_tag`)** | `UInt64` | `LayoutNode` 的 `user_tag` 统一使用 64 位 `UInt64`，可无损存入完整的 `SceneNodeId::to_u64()`（含 32 位 `index` + 32 位 `gen`）或 Mobile `NativeViewId`。**彻底根除 32 位裸下标在同帧槽位销毁复用时的 ABA 悬垂误写漏洞**，且在二进制协议中与 `Double` 自然 8 字节对齐。 |
| **逻辑几何坐标、尺寸与滚动偏移** | `Double`（IEEE-754 `f64`） | 单位统一为**逻辑像素（Logical Pixels / CSS `px` / Apple `pt` / Android `dp`）**。采用 `Double` 根除 `Virtualizer` 千万像素长列表滚动（`> 1.67e7 px` 时 `f32` 精度劣化至 `> 1px`）与 `locus` 无限画布大坐标平移缩放时的亚像素抖动。注意：所有带 `Eq` 的样式/几何结构严禁存入 `NaN`（用 `Double? = None` 表达缺省），防止 `@delta.Atom` 相等短路失效触发死循环。 |
| **2D 空间坐标系** | 左上角原点 `(0.0, 0.0)`，`+X` 向右，`+Y` 向下 | 旋转角统一为**弧度（Radians，`Double`，顺时针为正）**。`Rect` 半开区间包含判定为 `[x, x + width) × [y, y + height)`，且 `width <= 0.0 \|\| height <= 0.0` 视为**空矩形（Empty Rect）**——`Rect::union` 遇到空矩形必须作为单位元跳过（绝不可将包围盒拉向 `(0, 0)`），`Rect::contains` 对空矩形恒返回 `false`。 |

### 2.2 `layout` ↔ `locus` ↔ `basis` 统一节点运动学与滚动变换复合律

为彻底消除“布局框 `(x, y)` 与局部变换 `Transform2D` 重复平移”以及“滚动偏移把自己背景/裁剪框一起滚走”的歧义，全栈强制执行以下唯一变换方程：

1. **未滚动的父相布局框（Unscrolled Parent-Relative Layout Box）**：
   - `@layout` 输出的 `LayoutFrame.rect = (x, y, width, height)` **永远表示未叠加父容器滚动偏移的父容器内容空间坐标**。
   - 在 Mobile `basis`（如 iOS `UIScrollView`，其通过修改自身 `bounds.origin` 实现滚动）中，子视图直接写入未滚动的 `rect`，绝不二次叠加滚动偏移。（注：当原生视图存在非单位矩阵动画变换时，iOS 宿主须写入 `bounds` + `center` 而非 `UIView.frame`。）
2. **`locus` 节点的局部盒空间与双矩阵分裂律（`W_self` vs `W_children`）**：
   - 每个 `locus` 场景节点的自身图元（背景、圆角边框、阴影、路径、文本段落，**以及 `ClipGroup` 自身的裁剪框 `ClipShape`！**）一律定义在以自身左上角为原点的局部盒空间 `[0.0, 0.0, rect.width, rect.height]` 中（自由画布节点不使用 `@layout` 时令 `rect.x = 0.0, rect.y = 0.0`）。
   - 设节点局部变换锚点偏移为 `origin : Vec2`（默认 `(0.0, 0.0)`），局部仿射矩阵为 `M_local : Transform2D`，自身滚动偏移为 `scroll : Vec2`（默认 `(0.0, 0.0)`）：
     - **局部定位复合矩阵**：`T_local(N) = Translate(N.rect.x + N.origin.x, N.rect.y + N.origin.y) * N.M_local * Translate(-N.origin.x, -N.origin.y)`
     - **自身世界矩阵（`W_self`）**：`W_self(N) = W_children(parent(N)) * T_local(N)` —— 用于绘制 `N` 自身视觉图元、计算 `N` 的 `ClipShape` 世界裁剪区、计算含描边/阴影外扩的 `self_world_visual_aabb`，以及对 `N` 自身做逆矩阵 `hit_test`。
     - **子级继承世界矩阵（`W_children`）**：`W_children(N) = W_self(N) * Translate(-N.scroll.x, -N.scroll.y)` —— **唯有 `N` 的子节点**继承 `(-scroll.x, -scroll.y)` 平移！命中测试时，必须先在 `W_self(N)` 下校验指针是否落入未滚动的 `ClipShape` 内，通过后再转入 `W_children(N)` 递归测试子节点。

### 2.3 高分屏累积边缘像素对齐律（Cumulative Edge Snapping）

- **严禁独立对 `x` 和 `width` 分别四舍五入**（否则两个 `50.5px` 的相邻 Flex 子项在 `1x` 下都会变成 `51px` 溢出父容器 `101px`，或产生 `1px` 露底裂缝）。
- **标准法则**：内部求解与世界矩阵级联全程保留精确 `Double`；在像素网格对齐阶段（给定 `scale_factor : Double`），先累加未舍入的绝对左/上/右/下边缘 `(abs_l, abs_t, abs_r, abs_b)`，对四条绝对边分别执行 `round(edge * scale_factor) / scale_factor`，再由 `snapped_r - snapped_l` 与 `snapped_b - snapped_t` 反推像素对齐后的宽高。
- **DPI / 显示器缩放比变更联动**：当窗口跨显示器导致 `scale_factor` 变化时，L3 必须通知 `@layout` 失效像素对齐帧缓存（与字体微调相关的 `MeasureCache`）并通知 `@locus` 标记全视口重绘。

---

## 3. 五大跨层核心拼接协议（L2 ↔ L2 & L2 ↔ L3/L4 Seams）

### 3.1 响应式输入绑定协议（打破 `@delta` `Atom` / `Computed` 类型墙）

在 `@delta` 中，`Atom[T]` 与 `Computed[T]` 是两个独立具体类型（无公共 Trait），而 L3 组件 90% 的动态样式、变换或滚动位置均来自派生表达式（如 `is_hovered.get() || is_selected.get()` 或 `facet` `RxDOMScroll` 派生的 `Computed[Double]`）。

- **契约规定**：`layout`、`locus`、`headless` 中所有接收单值响应式输入的绑定接口，**统一接收可追踪读取闭包 `() -> T`（并支持可选 `scheduler? : &@core.Scheduler` 对接帧级 `QueueScheduler`）**，而非仅限可变 `@core.Atom[T]`（仅在需要双向写入如表单字段 `value` 时暴露 `Atom[T]`）。调用方可直接传入 `() => my_atom.get()`、`() => my_computed.get()` 或任意内联派生闭包。
- **Run-Once 列表项防 `SetAt` 销毁铁律**：在 `facet`（`RxListHost`）与 Native Run-Once 列表宿主中，`RxList` 发出 `ListPatch::SetAt` 会销毁旧行 `OwnerScope` 并重建整行视图。因此 `headless` 的 `VirtualList`（`VirtualItem[T]`）与 `TreeProjection`（`FlatTreeNode[K, T]`）中随滚动/测量动态漂移的槽位元数据（如 `index`、`start_px`、`size_px`、`depth`、`has_children`、`is_expanded`）**必须设计为挂靠该可见槽位生命周期的细粒度响应式信号（只读 `Computed` 或受控信号）**，使上方行高变化仅触发 `O(1)` 坐标信号更新，零 `SetAt` 行重建！

### 3.2 文本测量、引用钉选生命周期与 IME 光标几何协议

1. **塑形句柄直通与引用钉选（严禁使用期 LRU 驱逐）**：
   - `fluxionlab/layout` 定义纯同步 `TextMeasurer` Trait：
     - `measure(Self, text_id : Int32, max_width : AvailableSpace, max_height : AvailableSpace) -> TextMeasureResult`（返回 `width`、`height`、`first_baseline`、`last_baseline` 及 `shaped_text : ShapedTextId`）；
     - `release(Self, ShapedTextId) -> Unit`（通知宿主释放已退役句柄）。
   - **铁律**：只要某个 `ShapedTextId`（`raw > 0`）仍被存活的 `LayoutNode` 或 `SceneNode` 持有，L4 宿主排版池**绝对禁止将其 LRU 淘汰或复用 ID**（因为静态文本节点在后续数百帧不会重跑 `layout`，但重叠动画脏区仍会触发 `locus` 重发 `DrawTextRun(shaped_text_id)`）。当节点文本变更、缓存替换或 `remove_node` 卸载时，`LayoutTree` 将旧 `ShapedTextId` 推入内部 `retired_shaped_texts` 队列，并在 `compute_incremental` / `flush_retired_texts` 时统一回调 `TextMeasurer::release`。
   - **唯一事实源**：在 `locus` 中，`shaped_text_id` 与 `first_baseline` 仅存储在 `SceneSlot` 几何槽位上（由 `apply_layout_frame` 或 `set_shaped_text` 写入），严禁在 `NodeVisual` 材质枚举中重复存储第二份 `shaped_text_id` 造成双源状态分裂。
2. **IME 候选窗定位、光标闪烁与选区命中查询（`TextLayoutQuery`）**：
   - Desktop L3（macOS `NSTextInputClient` / Windows `TSF`）及自绘富文本通过 L4 同一套 `ShapedTextId` 池实现同步几何查询接口 `TextLayoutQuery`（全部基于 **UTF-16 代码单元偏移 `Int32`**，坐标相对于文本节点局部 `[0, 0, w, h]` 空间）：
     - `caret_rect(Self, ShapedTextId, utf16_offset : Int32, affinity_upstream : Bool) -> Rect`；
     - `selection_rects(Self, ShapedTextId, start_utf16 : Int32, end_utf16 : Int32) -> Array[Rect]`；
     - `hit_test_point(Self, ShapedTextId, local_x : Double, local_y : Double) -> (Int32, Bool)`（返回 `(utf16_offset, is_trailing)`）。
   - Desktop L3 通过 `locus::SceneGraph::local_to_world_rect(text_node, caret_local_rect)` 即刻换算出窗口坐标喂给操作系统输入法候选框；闪烁光标与选区高亮作为文本节点的轻量级子 `Box` 节点渲染（光标闪烁仅切换 `2×18 px` 子节点的 `visible : Bool`，实现 `O(1)` 脏矩形重绘且零 `@layout` 重排）。

### 3.3 增量布局输出与同帧移除排序契约（`LayoutFrame` & `LayoutPatch`）

- **`LayoutFrame` 完整字段**：`rect : Rect`（未滚动父相框）、`content_size : Size`（子内容溢出总宽高，服务滚动条与 `UIScrollView`）、`first_baseline : Double?`、`last_baseline : Double?`、`shaped_text : ShapedTextId`。
- **同帧 `LayoutPatch` 严格顺序保证**：
  - `LayoutTree::remove_node` 在回收槽位前，若该节点曾发出过有效帧，必须将其 `(node_id, user_tag : UInt64)` 记入待发移除队列；
  - 每次 `compute_incremental` 返回的 `Array[LayoutPatch]` **保证所有 `Remove(node~, user_tag~)` 严格排在所有 `Upsert(node~, user_tag~, frame~)` 之前**，且同帧内新建又立即销毁的瞬态节点自动抵消不发任何 Patch；`Display::None` 子树隐藏时发出零尺寸或移除通知以彻底清除下游碰撞热区。

### 3.4 扁平二进制指令缓冲协议（8 字节自然对齐 Little-Endian ABI）

- **8 字节对齐铁律**：所有跨 Native C-FFI / JNI 的扁平字节缓冲（`Bytes` / `FixedArray[Byte]`）头部与每条指令记录长度必须是 **8 字节的整数倍（`sizeof % 8 == 0`）**，显式插入 `Int32` 填充字段，确保其中的 `UInt64`（`user_tag`）与 `Double`（IEEE-754 `f64`）在 ARM64 / x86_64 C 结构体映射中零隐式 Padding 错位。
  - `layout/wire` 帧头（**16 字节**）：`magic : UInt` (`0x59414C46` `"FLAY"`), `version : Int32`, `patch_count : Int32`, `byte_length : Int32`；坐标负载固定采用 **`f64` (`Double`)** 以保留千万像素虚拟列表定位精度。
  - `locus/display_list` 帧头（**24 字节**）：`magic : UInt` (`0x434F4C46` `"FLOC"`), `version : Int32`, `damage_count : Int32`, `command_count : Int32`, `byte_length : Int32`, `flags : Int32`，紧跟 `damage_count` 个 32 字节对齐 `Rect` 记录与 8 字节对齐绘制指令流（大坐标世界平移与缩放必须在 MoonBit 侧先以 `f64` 完成矩阵复合抵消，严禁把未抵消的大世界坐标拆成 `f32` 传过 FFI）。
- **FFI 借用生命周期铁律**：C / ObjC / JNI 宿主必须在单次 FFI 调用栈内同步消费或拷贝缓冲区内容，**绝对禁止跨帧缓存指向 MoonBit 管理内存的裸指针**。

### 3.5 确定性作用域生命周期、环境 Scope 自动吸附与双重 `RetainedDiagnostics`

1. **无环 Arena + 槽位自有订阅句柄**：禁止双向对象强引用；每个绑定了响应式闭包的 `LayoutTree` / `SceneGraph` 槽位必须在槽位自身持有 `EffectHandle?` / `PatchSubscription?`（配合幂等代数令牌）。**无论是外层 `OwnerScope::dispose()` 自动触发，还是调用方在 Scope 存活期手动调用 `remove_node(id)` 或重复调用 `bind_*` 覆盖旧绑定，都必须立即 `dispose()` 对应的 `@delta` Effect/Subscription 并精确扣减一次 `active_bindings`，严禁残留僵尸 Effect！**
2. **环境 `OwnerScope` 自动吸附**：所有节点/投影构造器（`create_node`、`HistoryStack::new`、`FieldState::new` 等）在未显式传入 `scope?` 时，必须检查 `rt.current_scope()`（若存在活跃环境 Scope 则自动通过 `rt.on_cleanup(...)` 注册销毁钩子）；若调用方显式传入已销毁的 `!scope.is_alive()`，必须拒绝分配或立即回收，绝不污染存活计数。
3. **三仓强制 `RetainedDiagnostics`**：`layout`、`locus`、`headless` **三个仓库全部必须暴露 `RetainedDiagnostics` 与 `is_clean() -> Bool`**；所有生命周期单测结尾必须同时断言本库 `diagnostics().is_clean()` **且** `rt.diagnostics().is_clean()`。

---

## 4. 三大 L3 宿主组的标准拼装流水线与职责归属（验收对表）

### 链路 A：Web 组（`fluxionlab/facet`）接入 L2
1. **常规 DOM UI**：`@axiom`/`@delta` 状态 → `@headless`（`VirtualList` 通过 `PatchTrackContext::track_atom_with` 追踪滚动偏移、接收 DOM 实测高度回填并输出可见窗口 `RxList`；`TreeProjection` / `TableModel` / `FormModel` / `HistoryStack`） → 直驱 `facet` 的 `RxListHost` 与 DOM 属性绑定（按键选区统一使用 `@delta/selection.Selector` 或 `@headless` 键控选区辅助，不强求含信号的投影行结构体实现 `Hash + Eq`）。
2. **高性能画布岛（`<LocusSurface>`）**：在 `facet` 中通过 `el("canvas")` 挂载画布，物理缓冲区按 `cssSize * devicePixelRatio` 设置，指针事件一律换算为 `(clientX - rect.left, clientY - rect.top)` CSS 逻辑像素喂给 `@locus`（规避 Pointer Capture 下 `offsetX/Y` 漂移）。

### 链路 B：Desktop 桌面组（`macOS + Windows`）接入 L2
1. **职责边界明确归属**：**窗口级键盘焦点环（Tab Focus Ring）、焦点陷阱（Focus Trap）、全局/窗口快捷键派发树以及活跃 IME 输入目标路由归属 Desktop L3 框架层**（利用 `@locus.SceneGraph` 提供的祖先链查询与 `local_to_world_rect` 几何换算）；而列表/树/表格**集合内部的活动游标步进（上下左右/展开折叠/Home/End）与 `anchor + active` Shift 区间多选状态机归属 L2 `fluxionlab/headless`**（Web `aria-activedescendant` 与 Desktop 共用）。
2. **组件挂载**：每个桌面组件节点分配 `SceneNodeId` 与 `LayoutNodeId`（设置 `user_tag = scene_node.to_u64()`）。
3. **VSync 帧循环（120Hz，配合帧级 `QueueScheduler`）**：
   - Step 1：刷清 `@delta` 帧队列，响应式闭包更新 `@layout` 脏节点与 `@locus` 脏材质/变换（`SceneGraph` 保留上一帧已提交的 `rendered_world_aabb` 不被覆盖）；
   - Step 2：运行 `@layout` 增量求解（若结合变高 `VirtualList` 实测高度回填导致视口未填满，允许同帧有界最多 2 趟稳定收敛），输出先 `Remove` 后 `Upsert` 的 `Array[LayoutPatch]`，并排空回收退役 `ShapedTextId`；
   - Step 3：遍历 `LayoutPatch`，用 `SceneNodeId::from_u64(user_tag)` 校验代数并以标量直通 `apply_layout_scalars` 写入 `@locus`；
   - Step 4：`@locus` 同步脏子树世界矩阵，对比 `rendered_world_aabb`（含同帧卸载节点的 `removed_world_aabbs` 及描边/阴影外扩）生成有界多矩形 `Array[Rect]` 脏区域列表（杜绝左上角光标与右下角指示器合并成 4K 全屏重绘！）；若列表为空则跳过 GPU 提交，否则单帧一次 C-FFI 提交给 Metal / Direct3D。

### 链路 C：Mobile 移动组（`fluxionlab/basis`：`iOS + Android`）接入 L2
1. **组件挂载**：每个原生控件对应 `NativeViewId` 与 `LayoutNodeId`（`user_tag = native_view_id.to_uint64()`）。
2. **VSync 帧循环与指令排序铁律**：
   - 合并 `@delta` 属性/子列表 `ListPatch` 与 `@layout` `Array[LayoutPatch]` 编码进同一块 8 字节对齐扁平 `ViewMutationBuffer`；
   - **严格指令序**：① `CreateView` 与父子拓扑挂载/重排指令 → ② `SetFrame`（未滚动父相 `Double` 坐标 + `content_size` + `shaped_text_id`）与视觉属性修改指令（已过滤同帧销毁节点） → ③ `DestroyView` 销毁指令；
   - **单帧一次 C-FFI / JNI** 提交给 `UIKit` / `Android Views`；局部图形节点 `<LocusView>` 独立运行 `@locus`。
