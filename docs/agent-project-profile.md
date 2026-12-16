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

`moon.mod` 设置 `source = "src"`，五大独立领域子包与统一根门面均已落地；子包依赖严格单向无环（五大子包彼此独立，仅依赖 `fluxionlab/delta` 或零外部依赖，根包只做单向 `pub using` 重导出）：

| 位置 | 包名 | 落地状态与核心导出 |
| --- | --- | --- |
| `src/fenwick/` | `fluxionlab/headless/fenwick` | 已落地：`FenwickHeights`、`SpanMaxTree`、`compute_anchor_scroll_adjustment`、`sanitize_size`、`validate_reorder_info` |
| `src/reconcile/` | `fluxionlab/headless/reconcile` | 已落地：`KeyedReconciler`（批末延迟销毁 `OwnerScope`）、非递归 `TreeProjection`、`FlattenedTreeNode`、`TreeNodeInput`、`TreeNodeSnapshot`、`KeyedMountCtx`、`MountedEntry`、`ReconcileError`、`ReconcilerStats`、`TreeProjectionStats`、`RetainedDiagnostics`、`validate_reorder_info` |
| `src/utf16/` | `fluxionlab/headless/utf16` | 已落地（零外部依赖）：UTF-16 偏移对齐、代理对/`CRLF`/扩展字素簇、CJK/ASCII 词边界、行边界与防溢出区间等 21 个纯函数 |
| `src/undo/` | `fluxionlab/headless/undo` | 已落地：绑定 `OwnerScope` 自动清零闭包的合并撤销/重做栈 `UndoStack` 与 `UndoDiagnostics` |
| `src/overlay/` | `fluxionlab/headless/overlay` | 已落地（零外部依赖）：`OverlayRect`、`OverlaySize`、`OverlayEdges`、`OverlayPlacement`（12 方位）、`FlipAxisPolicy`、`OverlayLayoutResult`、`compute_overlay_layout`、`compute_overlay_layout_for_point`、`sanitize_finite`、`sanitize_non_negative` |
| `src/` 根包 | `fluxionlab/headless` | 已落地：统一同构门面（`src/headless.mbt` 通过 `pub using` 零包装重导出五大子包全部 49 个不重复公开符号，保留 `version()`；同名 `validate_reorder_info` 指向 `@fenwick::validate_reorder_info`）；`src/README.mbt.md -> ../README.mbt.md` 相对符号链接保障 `README.mbt.md` doctests 在三后端真实编译与执行；`src/headless_test.mbt` 提供纯黑盒门面全量校验、十万级跨子包集成演练与 200 轮四层零泄漏长稳回归 |

## 5. 编码与门禁纪律

1. 顶层项以 `///|` 分隔，公开函数写明完整类型签名。
2. 修改源码后统一执行 `bash scripts/update-mbti.sh` 更新并提交 `pkg.generated.mbti`；严禁手工编辑 `.mbti` 或无路径裸跑 `moon info` 触碰只读上游 `.deps/delta`。
3. 改动提交前必须通过 `bash scripts/ci.sh`（覆盖格式、`.mbti` 零漂移、三后端 `--deny-warn` 检查与全量测试、`.deps/delta` 零污染），支持多 Git worktree 完全并行独立执行。

## 6. 调研入口

- **门面与实战示例**：[`README.mbt.md`](../README.mbt.md)（含三后端可执行 `mbt check` 联合示例）与 [`src/headless.mbt`](../src/headless.mbt)。
- **跨仓边界规范**：[`docs/l2-architecture-and-seam-contract.md`](l2-architecture-and-seam-contract.md)。
- **公开接口权威快照**：[`src/pkg.generated.mbti`](../src/pkg.generated.mbti) 及各子包 `src/{fenwick,reconcile,utf16,undo,overlay}/pkg.generated.mbti`。
- **黑盒集成与长稳回归**：[`src/headless_test.mbt`](../src/headless_test.mbt) 及各子包 `*_test.mbt`。
- **本地门禁与远端 CI 定义**：[`scripts/ensure-deps.sh`](../scripts/ensure-deps.sh)、[`scripts/update-mbti.sh`](../scripts/update-mbti.sh)、[`scripts/ci.sh`](../scripts/ci.sh)、[`.github/workflows/ci.yml`](../.github/workflows/ci.yml)。

## 7. 测试与运行环境

- **工具链与三后端**：MoonBit 工具链（`~/.moon/bin/moon`，与 `.github/workflows/ci.yml` 锁定版本一致）与 Node.js（供 `js` 后端执行测试）；全仓代码与 `README.mbt.md` doctests 统一在 `native`、`js`、`wasm-gc` 三后端执行 `--deny-warn` 类型检查与全量单测。
- **只读上游依赖（`.deps/delta`）**：通过 `bash scripts/ensure-deps.sh` 自动将同级 `fluxionlab/delta` 检出（或显式传入 `DELTA_DIR=/path/to/delta`）软链至 `.deps/delta`；远端 CI 按 `.github/workflows/ci.yml` 锁定 commit 检出 `.deps/delta`。`.deps/delta` 严格只读，严禁修改其工作树。
- **常用命令**：
  - 准备依赖：`bash scripts/ensure-deps.sh`（独立克隆环境可指定 `DELTA_DIR=/path/to/delta bash scripts/ensure-deps.sh`）
  - 格式化并同步接口：`bash scripts/update-mbti.sh`（底层仅对 `src/**/moon.pkg` 包路径执行 `moon info`，并格式化 `./src` 与 `README.mbt.md`）
  - 全量本地门禁：`bash scripts/ci.sh`（依次运行依赖检查、`moon fmt --check ./src`、`.mbti` 零漂移校验、三后端 `moon check --deny-warn` 与 `moon test`、`.deps/delta` 零污染校验）
  - 远端 CI：GitHub Actions `.github/workflows/ci.yml` 在 `ubuntu-latest` 与 `macos-latest` 双平台矩阵运行 `bash scripts/ci.sh`。
