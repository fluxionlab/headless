# FluxionLab L2 全局架构与跨层拼接契约（L2 Panorama & Seam Specification）

> **权威契约声明**：本文档在 `fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 三个 L2 仓库中同步维护，是独立开发会话（Agent Session）并行实现 L2 各模块、并确保后续构建 L3（Web `facet`、Desktop `macOS + Windows`、Mobile `basis`）时**零接口错位、零坐标/类型阻抗、零循环依赖**的最高跨仓规范。任何修改跨包边界类型的提案必须首先对照本文档核验。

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
   - **解耦设计原因**：`locus` 既要在 Desktop L3 中作为受 `layout` 驱动的 UI 控件渲染树，也要在 Web (`facet`) 和 Mobile (`basis`) 中作为独立的 `<LocusCanvas>` 自由矢量画布（百万级图形图元无需承担 Flexbox 样式内存开销）。两者通过本文档第 2、3 节规定的统一几何值协议（`Rect`、`ShapedTextId`、`Int32` 节点句柄）在 L3 帧协调器中实现零转换对接。
3. **`fluxionlab/headless` → 仅依赖 `fluxionlab/delta`**：
   - **严禁**依赖 `fluxionlab/layout`、`fluxionlab/locus` 或任何 DOM / Native FFI API。它只消费与产出 `@delta` 原语（`Atom`、`Computed`、`RxList`、`RxMap`、`RxSet`、`PatchChannel`）。
4. **纯同构门禁**：三个 L2 仓库的核心代码**绝对禁止**出现 `extern "js"` 或平台专有 `extern "C"` 系统调用，必须在 `--target native`、`--target js`、`--target wasm-gc` 三个编译目标下 100% 编译零警告且单测全绿。

---

## 2. 统一标量、句柄与几何坐标系契约（消除跨仓类型阻抗）

为防止三个独立仓库在数值精度、集合索引或坐标系方向上各自为政，所有 L2 公开 API 必须严格遵守以下类型契约：

| 语义类别 | 强制 MoonBit 类型 | 规范说明与设计依据 |
| :--- | :--- | :--- |
| **集合索引、长度与计数** | `Int32` | 与 `@delta`（`RxList::at(Int32)`、`ListPatch::Splice(start~ : Int32, ...)`、`RetainedDiagnostics`）100% 对齐，杜绝跨包 `.to_int()` 转换噪音。 |
| **Arena 节点与资源句柄** | `#valtype` 包装结构体（内部含 `index : Int32`, `gen : Int32`）或单字段 `#valtype Int32` | 如 `LayoutNodeId`、`SceneNodeId`、`ShapedTextId`。必须带代数（Generation）或显式存活校验以防止槽位复用后的悬垂句柄误写，且严禁暴露内部裸数组下标运算。 |
| **逻辑几何坐标、尺寸与滚动偏移** | `Double`（IEEE-754 `f64`） | 单位统一为**逻辑像素（Logical Pixels / CSS `px` / Apple `pt` / Android `dp`）**。采用 `Double` 而非 `Float`（`f32`），是为了彻底根除 `Virtualizer` 千万像素长列表滚动（`> 1.67e7 px` 时 `f32` 精度劣化至 `> 1px`）及 `locus` 无限画布高倍率缩放平移时的亚像素抖动（Jitter），并与 `@delta` `RxTime`、浏览器 `DOMRect`、64 位 `CGFloat` 对齐。 |
| **2D 空间坐标系** | 左上角原点 `(0.0, 0.0)`，`+X` 向右，`+Y` 向下 | 角度与旋转统一使用**弧度（Radians，`Double`，顺时针为正，与 Canvas2D / Skia / Direct2D / CoreGraphics 翻转视图一致）**。矩形统一以 `(x : Double, y : Double, width : Double, height : Double)` 表达，其中 `width >= 0.0`、`height >= 0.0`。 |
| **高分屏物理像素对齐（Pixel Snapping）** | `scale_factor : Double`（默认 `1.0`，Retina 为 `2.0` / `3.0`） | 布局求解与场景图世界矩阵在内部保持精确 `Double` 运算；在输出最终屏幕框或生成 FFI 指令前，支持按 `round(v * scale_factor) / scale_factor` 对齐物理像素网格，消除半像素模糊缝隙。 |
| **颜色编码** | `#valtype` `Color`（紧凑 `UInt` / `Int32` RGBA8 或预乘线性通道） | 跨包与 FFI 指令流统一支持 `0xRRGGBBAA`（或明确标记的预乘 Alpha 线性空间转换方法），零堆分配。 |

---

## 3. 四大跨层核心拼接协议（L2 ↔ L2 & L2 ↔ L3/L4 Seams）

### 3.1 文本测量与塑形句柄直通协议（`TextMeasurer` & `ShapedTextId`）

**防止经典返工点**：许多自研引擎在 `layout` 阶段调一次 `CoreText`/`DirectWrite` 测宽高，到了 `locus` 或原生绘制阶段又把同一段字符串重新塑形（Shaping）一遍，导致文本 CPU 开销翻倍且折行宽度出现微米级不一致。

- **契约规定**：
  1. `fluxionlab/layout` 定义纯同步可注入的 `TextMeasurer` Trait：
     - 输入：文本内容/样式键与最大可用折行约束（`AvailableSpace`：`Definite(max_w)` / `MinContent` / `MaxContent`）。
     - 输出：`TextMeasureResult { width : Double, height : Double, first_baseline : Double, shaped_text_id : Int32 }`。
  2. `shaped_text_id : Int32`（`<= 0` 表示无宿主缓存句柄，`> 0` 表示宿主 L4 排版缓存池中的不透明 `CTFrame` / `IDWriteTextLayout` / `StaticLayout` 句柄 ID）：
     - `layout` 将最终采纳的 `shaped_text_id` 与 `first_baseline` 直接写入该节点的 `LayoutFrame` 及增量 `LayoutPatch`；
     - L3 协调器直接将该 `shaped_text_id` 传给 `locus` 的 `TextRunPrimitive` 或 Mobile `basis` 的文本绘制指令，实现 **「一次测量塑形，布局与渲染双端零重复计算复用」**。
  3. `layout` 内部必须维护按 `(LayoutNodeId, text_generation : Int32, quantized_constraint)` 索引的测量缓存；当宿主缓存淘汰或文本 `Atom` 更新时，通过生命周期钩子通知回收旧 `shaped_text_id`。

### 3.2 增量布局输出契约（`LayoutFrame` 与 `LayoutPatch`）

**防止经典返工点**：滚动容器（Desktop 自绘滚动条、Mobile `UIScrollView.contentSize`、`headless` `Virtualizer`）不仅需要节点自身的视口框 `rect`，还必须知道内部子内容撑开的溢出总尺寸 `content_size`！

- **`fluxionlab/layout` 每个节点的输出 `LayoutFrame` 必须包含**：
  - `rect : Rect` — 相对父节点坐标系的布局框 `(x, y, width, height)`；
  - `content_size : Size` — 子内容实际撑开的滚动域尺寸 `(scroll_width, scroll_height)`；
  - `first_baseline : Double?` — 首行文本基线偏移（供 `AlignItems::Baseline` 与富文本混排对齐）；
  - `shaped_text_id : Int32` — 关联的已塑形段落句柄（非文本节点为 `0`）。
- **增量输出 `LayoutPatch`**：
  - `compute_incremental` 严禁要求调用方每帧 `O(N)` 全树遍历拉取坐标；必须直接返回本帧 `LayoutFrame` 发生实质变化的最小增量切片 `Array[LayoutPatch]`（含 `node_id`、`user_tag : Int32`、最新 `LayoutFrame`），复杂度与实际发生几何变化的节点数 `O(|Δ_layout|)` 成正比。
  - 每个 `LayoutNode` 支持绑定一个调用方传入的 `user_tag : Int32`（例如 Desktop L3 存入对应的 `SceneNodeId` 索引，Mobile `basis` 存入对应的 `NativeViewId`），使 L3 消费 `LayoutPatch` 时无需额外查哈希表即可 `O(1)` 直达目标渲染节点！

### 3.3 扁平二进制指令缓冲协议（Flat Little-Endian Binary ABI）

**防止经典返工点**：在 `--target native`（macOS / Windows / iOS / Android）中，如果每改一个节点属性就跨一次 C-FFI 或 Android JNI，跨界调用开销会彻底吞噬 MoonBit 的原生性能。

- **契约规定**：
  - `fluxionlab/layout/wire` 与 `fluxionlab/locus/display_list` 均必须提供将当帧增量输出（`Array[LayoutPatch]` / `RenderCommand` 序列 + `DamageRect` 列表）编码进**连续小端序字节缓冲区（`Bytes` / 可复用 `FixedArray[Byte]` 写入器）**的标准编码器：
    - 帧头固定包含：`magic : UInt`、`version : Int32`、`command_count : Int32`、`byte_length : Int32`；
    - 内部严禁夹带任何 MoonBit GC/Perceus 堆指针，所有指令操作码（Opcode）、节点标签（`Int32`）与坐标标量（支持编码为紧凑 IEEE-754 `f32` 或 `f64`）按 4/8 字节自然对齐平铺；
  - 在 `--target js` / `wasm-gc`（如 `facet` Web Canvas 适配层）下，同时保留零序列化开销的结构化 MoonBit 切片视图（`Array[RenderOp]` / `Array[LayoutPatch]`）供同语言直接遍历。

### 3.4 确定性作用域生命周期与 Perceus 零泄漏契约

所有 L2 模块与 `@delta`、`@facet` 严格遵守同一套内存铁律：
1. **无环图存储**：禁止在任何节点、空间索引或订阅器之间构建 MoonBit 对象双向强引用环；所有拓扑关系一律以 `#valtype` 整型 ID 存于 Arena 槽位数组。
2. **`@delta.OwnerScope` 自动托管**：所有绑定了 `@delta` 信号或 `RxList` 的布局子树、场景图子树、无头投影算子（`VirtualList`、`TreeProjection`、`TableModel`、`FormModel`），在构造时若处于活跃 `OwnerScope` 中，必须自动通过 `scope.on_cleanup(...)` 注册确定性销毁钩子；作用域 `dispose()` 后，内部 Arena 槽位、测量缓存与 `@delta` 订阅边必须 100% 归零。
3. **双重 `RetainedDiagnostics` 门禁**：每个 L2 仓库必须内置 `diagnostics()` 存活计数器；所有生命周期单测结尾必须同时断言本库 `diagnostics().is_clean()` **且** `@delta.Runtime::diagnostics().is_clean()`。

---

## 4. 三大 L3 宿主组的标准拼装流水线（验收对表）

在实现 L2 任何子包时，开发者/Agent 必须时刻对照以下三条 L3 真实消费链路检验 API 是否顺手、完备：

### 链路 A：Web 组（`fluxionlab/facet`）接入 L2
1. **常规 DOM UI**：`@axiom` / `@delta` 状态 → `@headless`（`VirtualList` 接收 DOM 实测高度回填产出可见窗口 `RxList`；`TreeProjection` 产出扁平树节点 `RxList`；`FormModel` / `UndoRedo` 管理表单与历史） → 直接喂给 `facet` 的 `RxListHost` 与响应式 DOM 属性绑定（布局由浏览器 CSS 引擎原生完成，不经过 `@layout`）。
2. **高性能画布岛（`<LocusSurface>`）**：`facet` 挂载 `<canvas>`，将 DOM 鼠标/滚轮/缩放事件喂给 `@locus.SceneGraph::dispatch_pointer`，每帧读取 `@locus` 的 `DamageRect` 与结构化 `Array[RenderOp]` 调用 Canvas2D / WebGPU 绘制。

### 链路 B：Desktop 桌面组（`macOS + Windows`）接入 L2
1. **组件挂载（Run-Once in `@delta.OwnerScope`）**：每个桌面 UI 组件创建对应的 `@layout` 节点（设置 `user_tag = scene_node_raw_id`）与 `@locus` 场景节点，长列表/树/表格经由 `@headless` 投影为增量 `RxList`。
2. **VSync 帧循环（`CADisplayLink` / `DWM` 120Hz）**：
   - Step 1：刷清 `@delta` 脏队列，响应式更新 `@layout` 脏节点与 `@locus` 视觉材质槽位；
   - Step 2：调用 `@layout` 增量求解（通过宿主 `CoreText` / `DirectWrite` 实现 `TextMeasurer`），拿到 `Array[LayoutPatch]`；
   - Step 3：遍历 `Array[LayoutPatch]`，通过 `user_tag` 以 `O(1)` 更新 `@locus` 对应节点的布局框 `Rect`、滚动裁剪域与 `ShapedTextId`；
   - Step 4：`@locus` 增量重算脏子树世界变换矩阵，合并输出本帧 `DamageRect`；若 `DamageRect` 为空则本帧直接跳过 GPU 提交（静态零功耗）；否则编码扁平 `RenderCommandBuffer` **单帧跨一次 C-FFI** 提交给 macOS `Metal` 或 Windows `Direct3D 12 / Direct2D`。
3. **输入反向路由**：OS 窗口鼠标移动/点击/滚轮坐标 `(x, y)` → `@locus` 空间索引 `hit_test` 与 `dispatch_pointer` → 自动触发节点 `hover` / `active` 信号变更与冒泡回调。

### 链路 C：Mobile 移动组（`fluxionlab/basis`：`iOS + Android`）接入 L2
1. **组件挂载（Run-Once in `@delta.OwnerScope`）**：每个移动原生控件对应一个 `@layout` 节点（设置 `user_tag = native_view_id`），长列表可结合原生复用容器或 `@headless.VirtualList`。
2. **VSync 帧循环**：
   - `@delta` 属性与 `RxList` `ListPatch` 将视图创建/属性修改/子节点增删移动指令写入帧级扁平 `ViewMutationBuffer`；
   - `@layout`（对接 iOS `CoreText` / Android `StaticLayout` `TextMeasurer`）产出 `Array[LayoutPatch]`，将 `SetFrame(native_view_id, rect, content_size, shaped_text_id)` 追加进同一块 `ViewMutationBuffer`；
   - **单帧跨一次 C-FFI / JNI** 交给 `UIKit` / `Android Views` 批量应用；局部自定义图形区域挂载 `<LocusView>`（`CAMetalLayer` / `Vulkan`）直接运行 `@locus`。
