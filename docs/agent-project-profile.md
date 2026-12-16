# headless 项目画像

## 1. 项目定位

`fluxionlab/headless` 是 FluxionLab 跨端技术栈的 **L2 纯 MoonBit 无宿主算法与增量状态结构工具箱**，建立在 L0 `fluxionlab/delta`（`@delta`）之上，遵循跨仓接缝规范 [`docs/l2-architecture-and-seam-contract.md`](l2-architecture-and-seam-contract.md)。

经过 L3 移动端（`fluxionlab/basis`）与桌面端（`fluxionlab/prism`）的实战检验，本仓库聚焦于**真正跨 Web（`facet`）、Desktop（`prism`）与 Mobile（`basis`）三端 100% 同构且与宿主视图生命周期完全解耦的 5 类核心纯算法与数据结构**，严禁对上层原生控件状态机做越界空想封装。

## 2. 功能目标与非目标

### 核心功能目标（实战提炼的 5 大同构模块）

1. **一维动态尺寸前缀索引与滚动锚点算术（`src/fenwick/`）**：提供 `O(log N)` 动态行高前缀和查询、二分下界视口区间定位（`index_at_offset` / `visible_range`）、批量增删（`splice`）、动态最大跨度线段树（`SpanMaxTree`，支撑离屏宽行撑开横向滚动域）以及上方行变高/头插时的视觉滚动锚点补偿算术。
2. **键控 `ListPatch` 批处理对账与层级树增量拍平（`src/reconcile/`）**：完整消费 `@delta.RxList` 的 5 类 `ListPatch`（`Splice`、`SetAt`、`Reorder`、`ReplaceAll`、`Clear`），强制校验唯一业务 key，实现**批末延迟销毁（同批次先删后插或重排时无损保活子项 `@delta.OwnerScope`）**；并提供非递归迭代式层级树展开/折叠增量拍平投影（`TreeProjection`，仅对可见变更区间发出 `O(|Δ_visible|)` 增量操作且零折叠分支订阅残留）。
3. **UTF-16 文本簇与词边界纯代数（`src/utf16/`）**：提供零平台依赖的 MoonBit UTF-16 代码单元安全步进（不劈裂代理对与 `CRLF`）、基础扩展字素簇（含 ZWJ / 组合变音符）前后游标吸附、中日韩（CJK）/ASCII/标点词边界扫描以及防溢出的区间钳制辅助函数。
4. **作用域自清零合并撤销/重做栈（`src/undo/`）**：提供支持时间窗/合并键连续编辑合并（Coalescing）、回放防重入锁、有界容量淘汰，并在绑定的 `@delta.OwnerScope` 销毁时**自动置空全部命令闭包槽位**（从根源切断 Perceus RC 闭包引用环）的泛型 `UndoStack`。
5. **12 方位浮层视口翻转与安全钳制纯几何（`src/overlay/`）**：以纯 `Double` 值结构计算锚定浮层（`Top`/`Bottom`/`Left`/`Right` × `Start`/`Center`/`End`）的主轴/交叉轴碰撞翻转、多显示器负坐标视口安全钳制、安全边距内缩与指示箭头偏移。

### 明确非目标

- 严禁依赖 `fluxionlab/layout`、`fluxionlab/locus`、浏览器 DOM 或任何操作系统原生 API / `extern "C"` / `extern "js"`。
- **不封装强耦合宿主物理机制的状态机**：不提供框架级 `Form` 表单校验模型（MoonBit 强类型结构体 + `@delta` 信号已天然覆盖），不强行输出接管宿主行视图卸载握手的“派生窗口 `RxList`”，不纳入桌面专有窗口 `FocusRing`/`FocusTrap`、移动端异步原生输入框版本号对账或平台无障碍树桥接。

## 3. 技术目标与验收口径

1. **Perceus RC 零泄漏保证**：所有持有 `@delta` 订阅、子作用域或命令闭包的实例必须绑定 `@delta.OwnerScope`（统一使用 `rt.try_create_child_scope(owner~)` 拒绝已销毁或 `DISPOSING` 父作用域）；销毁后本库 `RetainedDiagnostics::is_clean()` 与 `rt.diagnostics().is_clean()` 均须为真，且驻留命令/回调闭包引用计数归零。
2. **严格增量复杂度**：十万级规模下单点行高更新、偏移二分定位与最大跨度更新均为 `O(log N)`；键控列表单条插入/重排与树节点单子树折叠的回调执行次数严格正比于实际变更规模 `O(|Δ|)`，严禁退化为全量重建。
3. **数值鲁棒性与三后端全绿**：索引/UTF-16 偏移统一用 `Int32`，逻辑像素几何用 `Double`；所有实现 `Eq` 的结构严禁混入 `NaN`（对 `NaN`/`±Infinity`/负尺寸做有限值校验或规范化）；全仓代码与测试在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 零警告 100% 通过。

## 4. 代码职责

`moon.mod` 设置 `source = "src"`，子包依赖严格单向无环（各领域子包彼此独立，仅依赖 `fluxionlab/delta`）：

| 位置 | 职责与约束 |
| --- | --- |
| `src/fenwick/` | `FenwickHeights`、`SpanMaxTree` 与滚动锚点补偿算术 |
| `src/reconcile/` | `KeyedReconciler`（批末延迟销毁 `OwnerScope`）与非递归 `TreeProjection` |
| `src/utf16/` | UTF-16 代理对/`CRLF`/扩展字素簇与 CJK/ASCII 词边界纯函数 |
| `src/undo/` | 绑定 `OwnerScope` 自动清零闭包的合并撤销/重做栈 `UndoStack` |
| `src/overlay/` | 12 方位浮层翻转、负坐标多屏视口钳制与箭头偏移纯几何 |
| `src/` 根包 | 轻量同构统一门面（Facade），重导出各子包核心公开类型与构造器 |

## 5. 编码与门禁纪律

1. 顶层项以 `///|` 分隔，公开函数写明完整类型签名。
2. 修改源码后统一执行 `bash scripts/update-mbti.sh` 更新并提交 `pkg.generated.mbti`；严禁手工编辑 `.mbti` 或无路径裸跑 `moon info` 触碰只读上游 `.deps/delta`。
3. 每步与每个里程碑结束前必须通过 `bash scripts/ci.sh`（覆盖格式、`.mbti` 零漂移、三后端 `--deny-warn` 检查与全量测试、`.deps/delta` 零污染），支持多 Git worktree 完全并行独立执行。
