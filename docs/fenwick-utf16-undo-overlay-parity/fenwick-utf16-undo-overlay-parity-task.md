<!-- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-17 -->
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

## 共享规范

### 这个任务怎样执行

本任务由一个常驻的**主 agent** 和按需启动的**子 agent** 完成。主 agent 负责立项、派发、回答工作者的问题、执行独立评审与验收者的结论；它不写产品代码，不判定任何成果是否完成，也不审查自己的设计。子 agent 有三种角色，每个子 agent 的上下文与主 agent 和其它子 agent 隔离：

| 角色 | 寿命 | 读什么 | 写什么 | 结论约束谁 |
|---|---|---|---|---|
| 工作者 | 一步（一次工作会话能完成的量），同一步内可被续用 | 本文件、设计文档、验收记录、`next-step` | 代码、检查点提交、`evidence/cycle-<c>/`、验收记录末尾的「工作者提案」 | 无；由验收者判定 |
| 验收者 | 一圈，每圈新起 | 本文件、设计文档、验收记录、最后提交的干净克隆 | 验收记录四个常设段落、进度量、里程碑状态 | 主 agent 与工作者 |
| 独立评审 | 一次调用，每次新起 | 本文件、设计文档、账本、验收记录、运行记录 | 评审账本、设计中受修正的段落、状态头 | 主 agent |

子 agent 之间只通过本文件与下列流程文件交接；主 agent 派发时只传本文件路径、角色名与步或圈的编号，不传自己的预期或结论。子 agent 执行自己的角色段；其它角色段说明别的角色会怎样处理它的产出，可以参考。任务无人值守：用户的决定在生成时写入 Task，终止时交回用户。

本文件分四类内容：**固定约束**任何角色都不放宽；**交接与账目**是角色之间的接口，连同「设计文档要求」「评审条件」与各角色段的步骤，按原文执行；**概念**是判断用的定义，按原文适用；**方法与经验**写目的与做法，另一种做法更能达到同一目的时可以改用，偏离者在运行记录写明目的怎样仍被满足，由下一个独立角色按目的核对。

### 固定约束

1. **核心目标与质量不变。** 核心目标的结果与质量标准（错误定义、应覆盖对象、残余容忍）、标「承重：核心目标 n」的编号要求、用户明确的范围、权限、资源约束与硬预算、项目权威规则，任何角色都不放宽。证明方法、附加完成条件、决定、风险、进度量、估算与圈计划可依据证据修正（独立评审修正方案、证明方法、计划与估算；验收者在本圈换量、确认契约定义缺陷、按概念 4 取舍编号要求的证明方法）。修正不得靠删去应覆盖的对象、放宽残余、扩大信任基或隐藏失败取得通过。
2. **判断不由被判断的角色做。** 评判自己的成果或自己提出的方法时会偏向方便的结论，与能力无关。因此：工作者不判定自己的成果完成；验收者不信任工作者的结论，自己取得进度数字；主 agent 不审查自己的设计、不对自己的计划判停止或再设计，这些判断交独立评审；验收者与独立评审写要达成什么，不替工作者设计实现；提出证明方法的角色先用实验证明它；作出继续判断的角色写下下一圈可二元判定的预期与预计投入，下一个独立角色先核对。
3. **验收与评审的结论对主 agent 有约束力。** 验收者判「不接受」时主 agent 不得放行；独立评审判「停止尝试」「不可实现」「再设计」时主 agent 照办。主 agent 对结论有异议时，只能带新证据再起一次独立评审，不能自行改判。理由：主 agent 是设计与计划的作者，它能绕过判定者时独立判断只剩形式。
4. **未知不冒充通过，失败不被隐藏。** 判定器识别不了的成员判未知并失败；原因未查明的失败在取得基线证据前按阻塞处理（独立评审按「复评与停止」结束调查的历史失败除外）；无法判断是否阻塞时按阻塞处理；受验证错误影响的通过结论须重新验证。
5. **用户的决定不由循环代做。** 价值判断（残余容忍、抽样策略、付费上限、范围判定、降级分支）只来自 Task。未规定的事项依据任务目标、项目原则与证据决定并记录理由。不扩大授权、不提高硬预算，执行会突破硬预算的工作前停止尝试并记录已用量。继续确实需要改变用户目标、质量、授权或硬约束时停止尝试，写明约束、证据与建议交负责人。
6. **主 agent 的权限边界。** 主 agent 可以：写设计与计划、派发与续用子 agent、回答工作者的问题、按独立评审的结论修订设计、记录与报告。主 agent 不可以：写产品代码或测试、代替验收者运行验收并宣布通过、改变验收者或独立评审的结论、在没有独立评审的情况下改变冻结项（决定 `D-n`、验收契约、里程碑划分、`C`、停止）。回答工作者问题时产生的新决定，按「对话边界」登记。
7. **子 agent 的寿命与隔离。** 工作者按步起，一步结束必须有检查点提交；验收者每圈新起；独立评审每次调用新起。同一工作者只在同一步内、因验收不接受而续用。验收者与独立评审不读工作者的对话记录，不读主 agent 的推理，只读文件。同一时刻一个任务目录只有一个子 agent 在写。
8. **派发前状态落盘。** 主 agent 每次派发前用 runner 写好状态头；每个子 agent 把结论写进自己负责的文件，不只放在返回值里。主会话中断后，新的主 agent 读本文件「主 agent」段、状态头与运行记录最后一条即可继续，不依赖旧会话的上下文。
9. **产品结果优先。** 流程文件服务于交付。记录写结论、证据位置与下一步；不为证明没有改动什么而计算哈希、封存清单或复述未变化的状态与计数。
10. **各角色使用本文件**，不自行同步其它版本；用户明确要求迁移时，保存旧任务、状态与证据，记录修订范围，从指定恢复点继续。

### 交接与账目

#### 文件

- 设计文档：`docs/fenwick-utf16-undo-overlay-parity/fenwick-utf16-undo-overlay-parity.md`，开头是状态头。
- 评审账本：`docs/fenwick-utf16-undo-overlay-parity/fenwick-utf16-undo-overlay-parity-review.md`，跨轮追加，不覆盖。
- 验收记录：`docs/fenwick-utf16-undo-overlay-parity/fenwick-utf16-undo-overlay-parity-acceptance.md`，每圈覆盖，保留四个常设段落（见「验收者」）。
- 运行记录：`docs/fenwick-utf16-undo-overlay-parity/retro.md`，每轮追加一条（见「运行记录」）。
- 证据目录：`docs/fenwick-utf16-undo-overlay-parity/evidence/`。runner 写的快照在 `evidence/snapshots/<标签>/`（立项 `design-d<d>`，再入 `design-r<n>`，复评 `review-c<c>`，工作者修订决定 `work-c<c>`）；立项与再设计的实验输出放 `evidence/d<d>/`，每圈的运行输出放 `evidence/cycle-<c>/`。
- 可执行参考：`docs/fenwick-utf16-undo-overlay-parity/reference/`。

#### 状态头与 runner

设计文档开头维护状态头，字段与取值固定，各角色与项目工具按原样读取：

```text
status: 立项中 | 实现中 | 已完成 | 停止尝试 | 不可实现 | 协议失败
design-round: d/3
cycle: c/C
current-milestone: M-xx
milestones: <已完成数>/<总数>
risks: <已退休数>/<总数>
progress: <进度量名>(<down|up>): v0, v1, ...
reentries: n
next-step: <验收者或独立评审接受的下一步；立项通过时由独立评审写 M-01 的第一步>
```

账目由 `prompt/skill/cycle.mjs` 维护，不手改数字；runner 只记录事实，不判断进展，不触发任何动作：

```bash
node prompt/skill/cycle.mjs docs/fenwick-utf16-undo-overlay-parity state set <key> <value>      # 改一个状态头字段
node prompt/skill/cycle.mjs docs/fenwick-utf16-undo-overlay-parity snapshot design-d<d>         # 改写设计前存快照
node prompt/skill/cycle.mjs docs/fenwick-utf16-undo-overlay-parity diff design-d<d-1>           # 上一快照与当前设计的差异
node prompt/skill/cycle.mjs docs/fenwick-utf16-undo-overlay-parity ledger add <id> <blocking|note|out-of-scope> <攻击对象> <后果或内容>
node prompt/skill/cycle.mjs docs/fenwick-utf16-undo-overlay-parity ledger set <id> <open|closed|rebutted|note> [说明]
node prompt/skill/cycle.mjs docs/fenwick-utf16-undo-overlay-parity progress append <value>      # 记录本圈实测值
node prompt/skill/cycle.mjs docs/fenwick-utf16-undo-overlay-parity progress redefine "<量名>(<down|up>)" <value>  # 换量，旧序列保留在 || 之前
node prompt/skill/cycle.mjs docs/fenwick-utf16-undo-overlay-parity cycle advance                # c 加一
```

脚本不可用时，手工完成同样的更新并在 `retro.md` 记一行原因。

- `d` 由独立评审在结论为「需要修订」时增加。首次立项第三次修订仍未通过时以 `协议失败` 交回用户，这是本文件唯一的计数终止。
- `c` 由验收者在一圈结束时增加；运行期复评作出结论也计一圈，再设计不另加。
- `C` 是预计总圈数，由立项给出、独立评审依据实测修正并保留旧值；到达它不触发动作。
- `progress` 记录进度量的实测序列；换量用 `progress redefine`，旧序列保留，不跨口径比较。
- `next-step` 是下一步工作的唯一权威；验收记录的「下一步要达成的结果」是它的展开。

里程碑状态只有：`开放`、`待审`（工作者已取得通过证据，等待验收）、`已完成`（验收者独立复验通过）。

#### 派发与 brief

主 agent 派发子 agent 时，brief 只含四项：本文件的仓库相对路径；角色名（工作者、验收者、独立评审）；步编号或圈编号（独立评审写进入方式：首次立项的评审、运行期复评）；一句「按本文件『<角色>』段执行」。brief 里不写主 agent 对结果的预期、对缺陷的猜测、对验收结论的期望。验收者核对的预期从验收记录读，工作者的任务从 `next-step` 与验收记录读。理由：子 agent 拿到派发者的假设时倾向于把它确认回来。

主 agent 在派发时按「模型放置」为该角色指定模型与强度，记入运行记录。

#### 对话边界

- 工作者可以向主 agent 提问并等待回答；主 agent 依据 Task、设计与项目规则回答。回答只是澄清时，记入运行记录；回答构成新决定时，主 agent 在设计「决定登记」追加 `D-n` 并记录依据；回答会改变冻结项（已有决定、验收契约、里程碑划分、核心目标的确立方式）时，主 agent 不直接回答，先起独立评审，按其结论回答。
- 同一步内工作者的多个问题都触及冻结项时，后续问题可以交给同一次在途的独立评审续答；这属于同一次调用，不另起评审，也不另计圈。理由：该评审已经读过本步的证据，续答的成本远低于新起一次评审。
- 主 agent 可以向同一步内运行中或已结束的工作者追加要求，内容限于验收记录「下一步要达成的结果」与「未闭合缺陷」的转述。
- 验收者与独立评审在运行中不与主 agent 对话，只在执行资源不可用而需要主 agent 处理环境时报告资源阻塞。
- 执行环境不支持提问并等待回答时的降级方式：工作者把问题写进运行记录并结束本步，主 agent 把回答写进 `next-step` 后重新起工作者。

#### 资源等待不结束轮次

本轮必需验证（工作者或验收者按本文件规定要运行的验收命令与契约运行）因测试或运行资源暂不可用而未运行或中断时，子 agent 在当前会话内等待，资源可用后继续；不得因等待结束会话、增加 `d` 或 `c`，或判定任务失败。优先使用项目已有的排队机制。等待工具单次返回或排队命令超时不代表等待结束：检查原进程，仍在排队或运行则继续等待，已退出则重新排队。本任务自己的运行环境停止时，恢复它是本轮工作。上游依赖未发布、权限未批不是资源等待，是风险清单的条目。用户明确停止或宿主强制中断时，在 `retro.md` 保存当前轮、已完成工作、等待资源、进程与待执行命令；恢复后核对状态并继续同一轮。等待受用户硬预算约束，耗尽时按概念 7 停止尝试。

#### 运行记录

每轮在 `retro.md` 追加一条，只写：轮次与角色；使用的模型与强度；结论；对上一轮预期的逐条核对（命中、未命中或无法判断，及证据位置）；本轮写下的预期与预计投入；偏离某项做法时目的怎样仍被满足；证据位置；本轮用量（执行环境报告的 token 或费用；没有时写「无」）；活动墙钟；下一步。主 agent 回答工作者的问题也记一条（问题、回答、是否构成决定）。不复述未改变的状态、计数与历史。

验收者在本轮记录里为新增、复发或关闭的同类缺陷各留一行，供跨里程碑、跨任务检索。用 `缺陷 | 规则出处 | 机制·模块 | 漏掉的条件 | 卡号及结论 | 证据或修复提交`。同组可合并，已有项目台账时只留检索键和链接。

任务终止时主 agent 补充总结，只记可核对事实：终止状态与原因；立项轮数、圈数与各里程碑最终状态；预期核对的命中情况；账本中阻塞问题、注意事项、驳回与转换为风险的数量；再入次数与原因；实现缺陷与验证缺口数、逃逸类别分布、各「机制·模块」与完成的结构性修改；进度量完整序列；主干既有缺陷及登记；对编号要求的全部取舍、理由与证据位置；各角色的用量合计与实测单位成本（每步工作者墙钟、每圈验收墙钟、复评次数与圈数之比，供下一个任务估算引用）；人工介入次数；对协议的改进建议（最多三项，附证据）。

#### 缺陷卡片

每个实现缺陷在验收记录中写一张卡片：现象、证据、根因机制（取词表）与模块（项目的规范模块根，副本跨模块时写「跨模块」）、能否在任务基线上复现、逃逸证明、逃逸类别、同类普查、补救、阻塞判断与依据；保留当前里程碑的全部卡片。项目画像有「缺陷复盘协议」时用画像的词表与工具。逃逸证明：在修复前的代码上运行工作者声称通过的验收命令与最近的既有测试，记录是未执行、看不到失败、失败被忽略，还是没有相关测试。逃逸类别与补救：

- **A 验证体系缺陷**（验证未执行、被跳过、看不到失败，替身或夹具与真实实现不一致，判定器定义缺部分）：修复验证机制本身，不只增加一个用例。
- **B 用例不足**（机制正常，缺维度或实例）：以判定器列出全部同类实例，扩展模型、参考函数或输入生成器。
- **C 其他**（设计未定义该行为、缺陷在第三方或框架）：写明需要的再入或上游修复。

默认机制词表：

| 机制 | 含义 |
|---|---|
| 多副本漂移 | 同一事实或规则在两处以上实现或读取，副本之间出现差异 |
| 手工注册表遗漏 | 手工维护的列表、映射、分支或白名单漏项 |
| 跨边界丢字段 | 值在跨越边界（接口、序列化、进程、存储映射、工具输入输出）时丢失或被错误转换 |
| 状态模型缺维度 | 状态模型缺少状态或维度，或把两个状态混为一个 |
| 异步竞态 | 顺序或交错问题：竞态、更新丢失、过期闭包、乱序事件 |
| 生命周期未闭合 | 资源、订阅、租约、计时器或操作没有释放，或没有到达终态 |
| 失败通道丢失 | 错误被吞掉、没有传播、没有呈现，或被错误分类 |
| 性能放大 | 工作量被放大：每次变更全量重建、平方级循环、无界增长 |
| 上游契约不符 | 对外部服务或依赖契约的假设与实际不符 |
| 配置接线 | 配置、环境、构建常量、依赖或进程入口接线错误 |
| 第三方缺陷 | 缺陷位于第三方或框架包内 |
| 其它 | 以上都不是；必须写明理由，下一验收可以重新归类 |

### 概念

1. **主张的三种性质。** **决定**（方案、事实归属、顺序、接口、取舍）靠论证加同一轮的最小验证实验确立，实验运行真实代码路径，手工转写源码逻辑的模型不算；**全称性质**（全部、每个、任一）靠契约中的判定器在真实人口上运行确立；**语义性质**（只能靠判断的类别）靠 Task 声明的固定人口、抽样策略与通过标准确立。每种用足够的最便宜证据。
2. **判定器。** 三部分：**人口**从结构性权威派生（类型、符号引用、注册表、生成物、文件全集、语法树节点种类全集），在契约中命名，不以本任务改动的文件为人口；**归类带未知分支**，不能识别或需要判断而未判断的成员判未知并失败；**信任基**写明接受而不证明的前提，只允许平台有文档的语义和仓库中已在运行的门禁。手写清单、选定模式检索、选定探针与阅读审阅都不是判定器。缺三部分之一是契约定义缺陷，修正是补全定义并重跑人口，不是补列成员或写法。固定的是应覆盖对象的定义与权威来源，不是某次枚举的行号。
3. **返工检验。** 主张在实现期被证伪会导致重做已完成里程碑、改变方案或跨里程碑接口、执行或撤销不可逆操作、或突破用户明确的硬约束时，才必须在立项期关闭；其余由所在里程碑的验收发现。立项期答不了的量写成风险：该量、依赖它的决定、每种结果预先决定的分支，排进最早的里程碑。
4. **核心目标与编号要求。** 核心目标是任务存在的理由，任一条不成立即任务失败。编号要求描述范围与验收约束；其中的结果、质量与明确约束按固定约束 1 处理，证明方法与附加要求可依据证据取舍：验收者可在本圈取舍并写入验收记录，影响整体方案、验收方法或工作组织的交独立评审，由独立评审把取舍后的口径、理由与证据位置写入设计中该要求下；非核心要求不可达时按 Task 的降级分支。
5. **实现缺陷与验证缺口。** 实现缺陷：要求交付的产品能力或对象不符合设计中有效的要求或 Task。验证缺口：验收方法、辅助检查器、可执行参考或证据不足以支持结论；它们本身是 Task 要求交付的对象时，其错误是实现缺陷。两者补救不同。
6. **阻塞问题**（独立评审审设计时用）。须同时写明攻击的对象（某条 `D-n`、某份契约的字段、某条 `R-n`、某条编号要求的确立方式、某个里程碑的划分或顺序）和后果（返工检验的四种返工之一；某条核心目标不可达；与 Task 明文约束或项目权威规则冲突；或关键技术主张没有验证或验证不真实）。缺一项的是注意事项，记入账本（`note`），不阻塞，不写入设计。已写明理由的取舍与范围判定只凭新证据重开。
7. **继续、停止尝试、不可实现与协议失败。** 继续：存在有依据、值得执行的下一步。停止尝试：找不到这样的下一步，或硬预算已耗尽；不等于不可实现。不可实现：有目标层面的证据证明某条核心目标在明确约束下不可达；实现失败、估算被超过、进度量不动、再入多次都不够。协议失败：首次立项修订三次仍未通过，交回用户澄清任务定义。
8. **阻塞的缺陷。** 验收者对每个缺陷与失败判断是否阻塞当前里程碑，在卡片写明依据。**阻塞（范围内）**，满足任一项：使核心目标、Task 编号要求（按经取舍的口径）或当前里程碑某条结果不成立，或所在内容正是它们要求创建、修改或修复的对象；由本任务的改动造成；位于本任务为当前里程碑新建或修改的产品内容中。**不阻塞（范围外）**：写出核对过的要求句子与不符的理由，按项目画像的缺陷复盘协议登记（缺陷条目、仍失败检查的 owner 与期限、后续 issue），不成为完成条件。**分配**：阻塞的缺陷默认是当前里程碑的完成条件，结果依赖它或独立评审确认时可分配给后续里程碑或独立 issue；已完成的里程碑不重新打开。**原因未定位的失败**：在不含本任务改动的基线检出上以同一机器与配置执行同一检查，出现一次即判不阻塞并登记；达到分支上的次数仍不出现或尚无基线结果时按阻塞处理。代码阅读、`git blame` 与单独重跑通过都不是基线运行或环境证据；只在负载或特定交错下出现的竞态是代码缺陷。

### 方法与经验

每条写目的与做法；另一种做法更能达到同一目的时可以改用，在运行记录写明目的怎样仍被满足。

**最小验证实验。** 目的：判断要能被下一个角色复核，关键技术主张错了会在实现期返工。做法：判断优先用源码、现有测试、实际命令或实验；属于立项期义务的主张由写入它的角色同一轮用实验证明并引用输出，无法执行时不写入设计。

**引入或改写证明方法时，先证明它能拒绝要拒绝的失败。** 目的：判定器能拒绝失败，它的通过才有意义；提出方法的角色最难看出自己方法的漏洞。做法：写进设计前在真实代码路径上运行，负例优先用历史缺陷卡片，在每一条通过路径上各试一次；核心目标本身陈述判别力时做全量资格化，变异算子集从权威来源派生；其它契约做一次正向与一次负向对照。

**全称主张的确立时机。** 目的：立项不必建完判定器，但要证明它能在真实人口上运行并知道成本。做法：立项期只要求定义与一次真实切片上的计数和单位成本，归零是实现期的工作；违反会阻塞的全称编号要求同样写明确立方式。

**竖切。** 目的：尽早在真实路径上取得计数，暴露不能渐进完成的主张。做法：每个里程碑是可运行、可验收的系统状态；第一个里程碑消除最高的风险，在一个真实切片上端到端跑通；先竖切再扩人口，不接受先横向建完一层的计划。

**立项经验 · 业务规则。** 对 PRD、用户需求或项目自行定义的业务规则，考虑遗漏、冲突及规则组合未定义会造成多大返工。风险重大时，优先安排独立里程碑，用真实业务路径验证规则的一致性、完备性与可实现性。按「探索边界」限定范围，检查各项必达行为能否从现有规则确定预期、能否同时满足。已有权威规范充分定义的行为无需重复分析。具体方法由 agent 自选。

**步的大小。** 目的：工作者的上下文和一次会话的可靠长度有限，一步太大会在中途丢失工作或退化。做法：每步以一次工作会话能完成为限（项目画像另有说明时按画像），写明可二元判定的完成条件；每步结束有检查点提交；一个里程碑由若干步组成，步在验收记录「下一步要达成的结果」中列出。一步的预期返工成本低于一次验收的固定成本（建干净环境与运行测试道的时间）时，与相邻的步合并，不单独验收；拆步的理由是一步失败时的返工代价，不是便于逐项核对。

**同类一次处理。** 为避免逐个补例，首次发现缺陷就回到被违反的规则。按规则和机制检索可用的本项目各任务 `retro.md`、缺陷卡片或已有台账，复用相关证据。相同标签只是线索。由权威规格确定预期，由契约和实际系统找出适用入口、角色、状态、数据副本及事件顺序。用判定器列全范围内同类，检查哪些条件会改变结果或副作用。说明排除不可达组合、合并等价条件的依据。还要检查规范要求拒绝的输入。历史检索不能代替普查。

**探索边界。** 先在现有契约或「下一步要达成的结果」中明确规则依据、适用范围、可观察结果和停止条件。按需用决策表、状态转移或有界交错找反例。覆盖约定对象和必要边界、通过独立对照且无未决阻塞项后，结束该项探索。有界测试的结论仅限其覆盖范围，不能替代全称契约或降低既定门槛。

可以自由提出假设。把新场景列为缺陷时，给出现行要求出处、可达路径或规范要求支持的行为、预期与实际差异及证据，按概念 5、8 判定。缺失的必需入口、未归类的范围内成员、明确矛盾的要求和能推翻已有结论的新证据都要处理。即使基线同样失败，已经证实违反本任务必达要求的结果仍不能放行。单凭想象的新业务前提、未来功能、无判别力的等价变体不增加完成条件，也不单独触发复评或新一圈。区分待裁定的需求与已证实的缺陷，确实影响必达结果的歧义按固定约束 5 处理。

**单一陈述与可执行参考。** 目的：一个事实写在两处就会分歧；文字写的精确规则会成为下一轮的攻击对象。做法：设计只陈述当前结论，每个决定、事实或规则只在一处；过程写入 `retro.md`，实验输出放 `evidence/`；精确行为（分类、取值表、逐条规则）交给 `reference/` 下的可执行参考作为唯一权威。

**设计范围与转换为风险。** 目的：立项既不因范围扩大而无法通过，也不搁置解决不了的问题。做法：范围以 Task 的编号要求和明文约束为界；新对象只在缺少它会使某条要求的验收条件不能达成时纳入；范围外发现记入账本（`out-of-scope`）并按概念 8 登记；分析解决不了的阻塞问题转为写明里程碑、分支与触发条件的风险后闭合，属于立项期义务的不得转换。

**进度量。** 目的：让当前里程碑剩余的工作可见；它不是目标，涨落不触发动作。做法：选随剩余工作变化的量，判定器建成后以首次计数换量；量反映不了的完成条件在里程碑下逐条列出、验收逐圈核对；它们占剩余工作的主要部分，或量已到终点仍有工作时，换量。不以重算口径制造进度。

**估算。** 目的：给判断进展一个参照。做法：以一圈实际处理的成员数与测得的单位成本估算，写明假设与下一次核对点；单位成本优先取项目画像或本项目上一个任务终止总结中的实测值（每步工作者墙钟、每圈验收墙钟、复评频率），没有实测值时写明是假设；估算被实测推翻时由独立评审修正方法或计划，不以旧估算为理由删减要求。复评时读设计中历次的 `C` 与里程碑预计结束圈、验收记录中缺陷卡片的「机制·模块」、进度量换量的次数：预计结束圈反复后移而剩余圈数不减少、同一机制累计多张缺陷卡片、同一里程碑内多次换量，都说明完成条件与推进方式需要重新审视。这些是供判断的信息，不是触发动作的条件。

**可核对的预期。** 目的：检验上一次判断是否可靠。做法：作出继续判断的角色写一到三条可二元判定的预期与预计投入，下一个独立角色先逐条判命中、未命中或无法判断；读历次核对时，把推进剩余工作的预期与门禁类预期分开看；用时低于预计而主要预期未命中，不算投入预计准确。

**交给验收前先自查。** 为尽早发现漏检，每次交验前用权威来源派生的独立输入或历史反例检验本步。预期取自规则、独立参考或应保持的关系。两个路径给出相同结果也可能同错。对修复用同一回归用例证明修复前在目标断言失败、修复后通过，沿用有效证据。验证判定器时让已知错误产生预期失败，还原后通过。编译或夹具错误不算命中。发现的范围内缺陷本步处理。

**每一步交出一个能被判断的成果。** 目的：验收和复评只能判断已经做出来的东西。做法：完成「下一步要达成的结果」再结束；提前结束时写明具体阻塞及其证据；用时低于预计、写给验收者的复评条件都不是结束的理由。卡住时先向主 agent 提问，不自行猜测或停下。

**验收的范围。** 目的：完整核验是每圈最大的固定成本，重复运行不增加信息。做法：验收者复验受本圈改动影响的验收命令与判定器，以及可能受影响的已完成里程碑，其余按风险抽查；本步没有改动可执行代码（只改文档、登记、清单）时，不建干净环境、不运行测试道，只核对受影响的契约与记录；工作者标 `待审` 时执行该里程碑的全部验收命令与契约；同一圈完整核验只运行一次，失败后修复再跑的是下一圈的工作。工作者在检查点也只运行受影响的道，完整命令集只在准备标 `待审` 时运行一次。

**复现与结构性修改。** 为避免在不同位置重复修补，首次发现就检查有无多处独立推导、写者冲突、缺失的状态或权威来源。验收者核对当前里程碑「机制·模块」相同的全部卡片及跨模块、跨里程碑、跨任务的相关证据，按被违反的规则和实际因果关系确认复发。复发时说明上次普查为何漏掉、这次如何修正覆盖或判定方法。无需重开历史里程碑。

原因在结构上时，把消除该机制列入当前里程碑完成条件。对重复推导要求单一权威、写者与推导位置。用判定器机检相应结构性质，不能只识别已见写法。验收者从权威来源独立派生工作者未列的变体，确认恢复错误路径会失败。按「探索边界」收口，未掩盖当前成员的假想写法按验收者第 2 步处理。

#### 复评与停止

目的：进展停滞时由独立角色回到用户目标，判断推进方式出了什么问题、怎样继续最有价值。

**何时复评。** 进展明显低于预期、上一圈预期未兑现且原因不在下一步可修复的局部、反复返工、方案被证伪、进度量失真或已到终点仍有范围内义务、同类失败反复出现、估算不再可信、主 agent 想改变冻结项或判停止时，起独立评审。仍有未完成项、局部计数改善或没有新缺陷本身不足以支持继续。

**怎样复评。** 依据整个任务的实际执行、成果、失败和投入回答两个问题：**当前的完成条件是否仍能以有界的工作达成？按它继续推进，是否仍是达成任务目标的合理投入？** 两个问题都成立时才写下一步。理由：对开放人口上的判定器，更窄的下一步永远存在，它的存在不是继续的依据；要看的是同一机制累计的缺陷卡片与圈数、完成条件被改写的次数、当前树中是否仍有成员被判定器的缺口掩盖。先读历次预期的核对结果。重新考虑方案、工作组织、验收方法、附加要求、进度量和估算；历史方案、结论与继承义务都是证据，不预设仍然正确，判断不限于本次差异或当前里程碑。上一次复评写下的处置方式与预先登记只约束主 agent 的派发，不限定本次复评的提问范围：本次从任务目标重新提问。分清已实际执行与仅被派发的动作：关键动作未执行时先诊断执行障碍。多次再入既不是自动停止也不是自动续跑的理由。

**复评经验 · 业务规则。** 持续发现规则遗漏、冲突或组合问题时，回看立项时的验证是否足以支撑当前方案。若证据表明规则存在影响整体方案或后续交付的系统性缺口，独立评审应考虑判「再设计」，优先补足受影响范围的验证。预期已明确的局部实现缺陷按原流程处理。

**继续时。** 说明当前方法为何仍有效或应修正什么，写明具体下一步、依据、可二元判定的预期（一到三条）与预计投入。完成条件不能以有界的工作达成时，在固定约束 1 允许的范围内改写它：替换证明方法，或把尚未构造的写法这类开放残余按概念 8 登记为独立事项交项目跟踪；只收紧判定器规则而保留无界条件的下一步，不算修正。上一次的预期没有兑现时，先说明原因及这次依据有何不同。独立评审可直接修正计量、估算和计划，实质技术再设计交主 agent（再设计），只修改受新证据影响的部分。

**替换证明方法与附加要求。** 独立评审可撤销不必要的附加要求、替换失效的证明方式、调整里程碑归属，按它保障的结果与质量判断必要性。替换后仍须覆盖原对象、满足原残余容忍，新方法先证明能拒绝要拒绝的失败；取舍写入设计并保留旧结果及理由。原因未明、当前未再现的历史失败，可依据已有调查结束调查、不再阻塞，保留失败事实与未知原因，不写成已修复。

**停止与记录。** 找不到有依据且值得执行的下一步时停止尝试，保存成果、失败方法、剩余工作和恢复所需条件；只有目标层面的证据才判不可实现（概念 7）；超过 `C` 不是停止的理由。

### 设计文档要求

设计文档是立项的产物，也是独立评审与各角色的共同依据；七部分各只陈述当前结论，保持一次能读完的篇幅。

1. **背景与基线**：与任务有关的事实及其证据；任务开始时的 Git revision、工作树状态与相关的已有测试结果。
2. **目标与完成定义**：逐项对应 Task 的核心目标与编号要求并写明怎样确立；经取舍的要求写取舍后的口径、理由与证据位置。完成定义：全部核心目标的契约通过，全部风险退休，全部里程碑 `已完成`。
3. **决定登记**：只保留一个方案，编号 `D-01..D-n`，每条写结论、理由、证据位置、被否的替代方案和若它错了的返工后果；主 agent 回答工作者问题产生的决定同样登记。被驳回过的异议记一行结论，再次提出须有新证据。
4. **风险清单**：编号 `R-01..R-n`，每条写不确定的量、依赖它的决定和消除方式；属于立项期义务的须在立项期退休。
5. **验收契约**：每条核心目标一份。按「探索边界」写清适用条件、应有结果与结束依据。字段：人口的权威来源；信任基；未知即失败；残余容忍（从 Task 抄录）；资格化方式；一次真实切片上的运行：通过、失败、未知的计数及清单位置，单位成本，实际处理的成员数。单位成本由实际处理的样本测得（不少于 5 个取中位，人口不足时全查）。A 类契约是既有测试、旅程与门禁的命令清单及预期结果。C 类契约写固定人口、抽样策略、吞吐估算与裁定记录位置。
6. **圈计划**：里程碑 `M-01..M-N` 按依赖顺序编号，每个写可观察的结果、覆盖的 Task 要求、前置里程碑、验收命令、退休的风险、进度量、估算圈数及依据、量反映不了的完成条件，以及初始的步划分（按「步的大小」）；第一个里程碑是竖切片并退休最高风险。
7. **估算与硬预算**：`C` 按「估算」给出；用户明确给定的费用、时间或圈数限额单独列明来源和已用量，不随估算上调。

### 评审条件

目的：用设计产物的状态定义「可以开始实现」，不用评审是否还有意见定义。独立评审只审决定、风险、契约、编号要求的确立方式与圈计划，不审实现细节。**通过**的四个条件，全部满足即通过：

1. 设计中没有未反驳的阻塞问题（概念 6）。
2. 每条核心目标有验收契约，字段齐全，残余容忍与 Task「价值判断」一致；涉及全体对象且违反会阻塞的编号要求写明确立方式。
3. 每份契约在真实切片上运行过一次，有计数与测得的单位成本；未验证的部分列为风险。圈数估算使用这些数字并标明假设，硬预算与估算分开。
4. 风险清单中每条风险有消除方式，按返工检验属于立项期义务的已退休；第一个里程碑是竖切片。

---

## 任务：四大纯算法子包行为兼容与边界缺陷修复（fenwick / undo / overlay / utf16）

### 背景

依据项目画像与六仓穿透审计报告（只读对照 `/Users/draco/Work/fluxionlab/prism/main/src/{virtual,editor,widgets}/` 与 `/Users/draco/Work/fluxionlab/basis/main/src/ui/virtual_list.mbt`），队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md` 将 `fluxionlab/headless` v2 演进拆分为并行执行的 `Q-01`（仅改 `src/reconcile/`）与本任务 `Q-02`（改 `src/fenwick/`、`src/undo/`、`src/overlay/`、`src/utf16/` 及因 `@overlay.compute_overlay_layout*` 签名扩展自动同步的 `src/pkg.generated.mbti`），随后由 `Q-03` 统一收口根门面重导出与联合集成。

当前基线（Git commit `7564b4cfe508df79eb37d23261ebf5d119c7f458`）下 `bash scripts/ci.sh` 三后端 95/95 通过，但四个纯算法子包存在以下待关闭缺陷与接缝缺口：
1. `src/fenwick/`：`SpanMaxTree` 缺少半开区间最大跨度查询 `query_max(start, end)`（`[Seam-P1-2b]`）；`FenwickHeights::set_size`（及同路径 `add_delta` / `swap`）缺少 IEEE-754 灾难性抵消（如 `1.0e18 -> 10.0`）与大数累加溢出为 `+Infinity` 时的自动重建保护（`[P2-5]`）。
2. `src/undo/`：`UndoStack::push` 调用用户 `coalesce`（`merge(top.entry, entry)`）期间未加与 `undo`/`redo` 一致的重入互斥锁（`[Headless-P1-6]`）；`can_undo`/`can_redo`/`peek_undo`/`peek_redo`/`undo_len`/`redo_len` 仅检查 `self.disposed` 而非 `self.is_active()`，在祖先 `SCOPE_FLAG_DISPOSING` 拆卸窗口与 `is_alive()`/`undo()` 不一致（`[P2-1]`）。
3. `src/overlay/`：`compute_overlay_layout` 在主轴单侧剩余空间 `avail_chosen < requested_size` 时直接将 `rect` 宽高压扁（`FlipAxisPolicy::None` 贴底时可压成 `0.0`），缺少默认视口平移策略 `MainAxisFitPolicy::Shift` 与可选 `ShrinkToAvailable`（`[Seam-P1-2a]`）。
4. `src/utf16/`：`slice_utf16` 仅按代理对/`CRLF` 对齐而未按扩展字素簇边界对齐，会切裂组合变音符、国旗、肤色修饰符与 ZWJ 家庭 Emoji；字素簇断界缺少 UAX #29 `GB9a`（`SpacingMark`）与 `GB9b`（`Prepend`）；`grapheme_count` / 正向逐簇扫描在连续 Regional Indicator 序列上因每步回退扫描至串首退化为 `O(N^2)`；缺少 `prism` 编辑器所需的 5 个纯 UTF-16 算子（`[Seam-P1-2c]` & `[P2-6]`）。

### 核心目标

1. **`src/fenwick/` 区间极值查询与浮点数值健壮性**：为 `SpanMaxTree` 补齐严格 `O(log N)` 半开区间最大跨度查询 `SpanMaxTree::query_max`，并在 `FenwickHeights` 的增量更新路径中消除 IEEE-754 灾难性抵消与有限大数累加溢出中毒（常规更新保持 `O(log N)` 零额外开销）。**可判定验收**：随机区间 `query_max` 与朴素扫描 100% 对账、十万规模步数满足 `O(log N)` 上界、`1e18 -> 10.0` 与 `1e308` 极端尺寸回落前缀和精确无漂移且 `bash scripts/ci.sh` 三后端全绿。
2. **`src/undo/` 重入与拆卸窗口一致 + `src/overlay/` 主轴平移策略**：为 `UndoStack::push` 的 `coalesce` 回调施加 `defer` 释放的重入互斥锁并将全部读查询统一到 `self.is_active()`；为 `src/overlay/` 新增 `MainAxisFitPolicy`（默认 `Shift`，可选 `ShrinkToAvailable`），使浮层在安全视口总长足够时保留完整请求尺寸并平移钳制至安全视口内，同时 `max_size` 如实报告单侧可用空间。**可判定验收**：`coalesce` 重入拦截与 `on_release` 计数精确（无漏调/双调/复活）、`DISPOSING` 窗口读查询返回 `false`/`None`/`0` 且最终四层零泄漏、浮层贴边 `Shift` 保留完整尺寸 vs `ShrinkToAvailable` 裁剪全覆盖且 `bash scripts/ci.sh` 三后端全绿。
3. **`src/utf16/` 扩展字素簇切片、UAX #29 线性化与编辑器算子完备，并通过 PR+CI 合入 `main`**：将 `slice_utf16` 升级为扩展字素簇边界对齐并新增 `slice_utf16_codepoints`；补齐 `GB9a`/`GB9b` 并将连续 Regional Indicator 正向逐簇扫描与 `grapheme_count` 优化为严格 `O(N)`；补齐 `replace_utf16_range`、`sanitize_single_line`、`cluster_column_on_line`、`offset_at_cluster_column` 与 `word_range_at`；严守并行文件边界并通过 GitHub PR + 双平台 CI 全绿合入 `main`。**可判定验收**：`slice_utf16` 保护组合变音符/国旗/肤色修饰符/ZWJ 家庭 Emoji、`GB9a`/`GB9b` 断界与 2,000 个连续国旗 `grapheme_count` 线性步数与耗时单测、5 个新增算子全覆盖、三后端 `bash scripts/ci.sh` 与 `origin/main` 干净克隆全绿。

### 编号要求

- **REQ-1（承重：核心目标 1）**：在 `src/fenwick/span_max_tree.mbt` 为 `SpanMaxTree` 新增 `pub fn SpanMaxTree::query_max(self : SpanMaxTree, start : Int32, end : Int32) -> Double`（注：MoonBit 1.0 中 `Int` 与 `Int32` 同型，包内公开接口统一写作 `Int32`），基于现有迭代式满二叉线段树以严格 `O(log N)` 查询半开区间 `[start, end)` 的最大跨度；自动将区间钳制至 `[0, self.length()]`，空树或 `start >= end` 返回 `0.0`，并更新 `last_op_steps` 以供白盒验证 `O(log N)` 步数上界。
- **REQ-2（承重：核心目标 1）**：在 `src/fenwick/fenwick.mbt` 的 `FenwickHeights::set_size`（及同路径 `swap` / `add_delta`）中防御 IEEE-754 灾难性抵消（如 `1.0e18 -> 10.0` 导致父节点残差归零）与超有限大数累加溢出为 `+Infinity`（如 `1.0e308` 累加）：当检测到 `old > next * 1.0e12`（或对应减幅达到该阈值）或受更新 BIT 节点出现 `!is_finite()` 时自动回退执行一次干净 `rebuild()`；常规尺寸更新保持零额外开销的 `O(log N)` 且既有 `last_op_steps` 断言不退化。
- **REQ-3（承重：核心目标 2）**：在 `src/undo/undo_stack.mbt` 中：
  1. 为 `UndoStack::push` 调用用户 `coalesce`（`merge(top.entry, entry)`）期间加上与 `undo`/`redo` 一致的重入互斥锁（`defer` 释放），严禁在 `merge` 回调内重入修改栈状态（拦截 `push`/`undo`/`redo`/`clear`/`break_coalescing`）；若 `merge` 内部触发 `dispose()`，确保不复活已释放条目、不漏调且不重复调用 `on_release`。
  2. 统一 `can_undo()`、`can_redo()`、`peek_undo()`、`peek_redo()`、`undo_len()` 与 `redo_len()` 使用 `self.is_active()`（同时检查 `!self.disposed && liveness.is_alive()`），确保祖先作用域处于 `SCOPE_FLAG_DISPOSING` 拆卸窗口期时上述读查询返回 `false`/`None`/`0`，与 `is_alive()`/`undo()` 契约 100% 一致；`diagnostics()` 仍准确反映物理驻留槽位并在 `dispose_internal()` 后 `is_clean() == true`。
- **REQ-4（承重：核心目标 2）**：在 `src/overlay/` 中只读对照 `/Users/draco/Work/fluxionlab/prism/main/src/widgets/overlay.mbt`：
  1. 新增 `#derive(Eq, Hash, Debug) pub(all) enum MainAxisFitPolicy { Shift; ShrinkToAvailable }`。
  2. 为 `compute_overlay_layout` 与 `compute_overlay_layout_for_point` 新增可选参数 `main_axis_fit~ : MainAxisFitPolicy = MainAxisFitPolicy::Shift`。
  3. 当 `main_axis_fit == Shift`（默认）时：若主轴请求尺寸 `<= safe_main.len`，保留完整请求尺寸并将坐标平移钳制在安全视口 `[safe_min, safe_max - size]` 内（若 `req > safe_main.len` 则钳制至 `safe_main.len`）；同时 `max_size` 字段仍如实报告所选单侧可用空间 `avail_chosen`（交叉轴为 `safe_cross.len`）供可滚动下拉框按需参考。
  4. 当显式传入 `main_axis_fit=MainAxisFitPolicy::ShrinkToAvailable` 时：主轴输出尺寸裁剪为 `min(req, avail_chosen)`（保持原裁剪行为）。
  5. 由 `bash scripts/update-mbti.sh` 自动同步 `src/overlay/pkg.generated.mbti` 与 `src/pkg.generated.mbti`，且 `src/headless_test.mbt` 与 `README.mbt.md` 无需修改即 100% 通过。
- **REQ-5（承重：核心目标 3）**：在 `src/utf16/` 中只读对照 `/Users/draco/Work/fluxionlab/prism/main/src/editor/utf16.mbt`：
  1. 将 `slice_utf16(text : String, start : Int32, end : Int32) -> String` 的起止边界对齐升级为扩展字素簇边界（`snap_grapheme_down` / `snap_grapheme_up`），确保绝不切碎组合变音符、国旗区域指示符、肤色修饰符与 ZWJ 家庭 Emoji；新增 `slice_utf16_codepoints(text : String, start : Int32, end : Int32) -> String` 保留仅按代理对/`CRLF` 对齐的切片语义。
  2. 在字素簇分类与断界中补齐 UAX #29 `GB9a`（`SpacingMark`）与 `GB9b`（`Prepend`），并保证 `is_grapheme_boundary`、`snap_grapheme_down`、`snap_grapheme_up`、`prev_grapheme_offset`、`next_grapheme_offset`、`grapheme_count` 规则 100% 一致且往返对称。
  3. 将 `grapheme_count` 与正向逐簇扫描（如 `next_grapheme_offset` / 内部前向簇扫描器）在连续 Regional Indicator 序列上的复杂度优化至严格线性 `O(N)`（消除每步回退扫描至串首的 `O(N^2)` 退化）。
  4. 补齐 5 个纯 UTF-16 编辑器辅助算子：`replace_utf16_range(text : String, start : Int32, end : Int32, replacement : String) -> String`、`sanitize_single_line(text : String) -> String`、`cluster_column_on_line(text : String, offset : Int32) -> Int32`、`offset_at_cluster_column(text : String, line_start : Int32, line_end : Int32, target_col : Int32) -> Int32`、`word_range_at(text : String, offset : Int32) -> (Int32, Int32)`（零额外结构体依赖，直接返回聚类对齐的半开区间元组 `(start, end)`）。
- **REQ-6（承重：核心目标 1、2、3）**：严守并行文件边界——只允许新建或修改 `src/fenwick/`、`src/undo/`、`src/overlay/`、`src/utf16/`、由 `bash scripts/update-mbti.sh` 自动更新的 `src/pkg.generated.mbti` 与 `docs/fenwick-utf16-undo-overlay-parity/`；严禁修改 `src/reconcile/`、`src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、`scripts/`、`.deps/delta` 或任何仓外文件；全仓零 `extern` FFI；通过 `bash scripts/ci.sh` 三后端零警告全绿，并通过 GitHub PR + 双平台 CI 全绿合入 `main`，最终在 `origin/main` 干净克隆上复验通过。

### 准入分类

**A 类**（三条核心目标与全部编号要求均由外部可执行判定器确定性判定）：
- 核心目标 1：有外部可执行判定器——`bash scripts/ci.sh`（含 `src/fenwick/{fenwick_test,fenwick_wbtest}.mbt` 的随机区间与朴素扫描对账、10 万规模 `O(log N)` 步数断言与 `1e18 -> 10.0` / `1e308` 精度测试，覆盖 `native`/`js`/`wasm-gc` 三后端）。
- 核心目标 2：有外部可执行判定器——`bash scripts/ci.sh`（含 `src/undo/{undo_test,undo_wbtest}.mbt` 的 `coalesce` 重入对抗、`on_release` 计数与 `DISPOSING` 窗口一致性断言，以及 `src/overlay/{overlay_test,overlay_wbtest}.mbt` 的 `Shift` vs `ShrinkToAvailable` 全方位几何断言，覆盖三后端）。
- 核心目标 3：有外部可执行判定器——`bash scripts/ci.sh`（含 `src/utf16/{utf16_test,utf16_wbtest}.mbt` 的字素簇切片保护、`GB9a`/`GB9b`、2,000 连续国旗线性步数/耗时及 5 个编辑器算子单测）、`git diff --name-only` 边界检查与 GitHub Actions `ubuntu-latest` / `macos-latest` 双平台 PR CI 门禁。

### 价值判断

遵循队列文档 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`「各项共同约定」：
- **残余容忍**：`0`（`coalesce` 重入漏调 `on_release` 或复活条目、`DISPOSING` 窗口读查询失真、`slice_utf16` 切裂扩展字素簇、浮层主轴无故压扁为 `0`、`FenwickHeights` 极端尺寸精度中毒、`query_max` 越界或与朴素扫描不符、编译警告或 CI 失败容忍度均为 `0`）。
- **抽样策略**：`native`、`js`、`wasm-gc` 三后端 100% 全量执行，不做抽样跳测。
- **付费验证上限**：`0 美元`（全仓本地与 GitHub Actions 免费门禁验证）。
- **范围判定与并行目录边界**：仅修改 `src/fenwick/`、`src/undo/`、`src/overlay/`、`src/utf16/`、由 `bash scripts/update-mbti.sh` 自动同步的 `src/pkg.generated.mbti` 与 `docs/fenwick-utf16-undo-overlay-parity/`；严禁修改 `src/reconcile/`、`src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、`scripts/`、`.deps/delta` 或任何仓外文件（根门面新增重导出归属 `Q-03`）。范围外缺陷按概念 8 登记于账本 `out-of-scope`。
- **降级分支**：无降级分支；既有测试（`src/headless_test.mbt`、`README.mbt.md` 与各子包兼容行为）必须保持 100% 通过。

任务特定说明：

- **工作目录与工具链环境**：本任务在隔离 worktree `/Users/draco/Work/fluxionlab/headless/fenwick-utf16-undo-overlay-parity`（分支 `fenwick-utf16-undo-overlay-parity`）执行。每次运行 shell 命令前先 `cd "/Users/draco/Work/fluxionlab/headless/fenwick-utf16-undo-overlay-parity"` 并 `export PATH="$HOME/.moon/bin:/Users/draco/.nvm/versions/node/v26.13.0/bin:$PATH"`。
- **只读上游与参考目录**：`.deps/delta`、`/Users/draco/Work/fluxionlab/prism/main`、`/Users/draco/Work/fluxionlab/basis/main` 严格只读，严禁修改本 worktree 以外任何文件；更新 `.mbti` 统一运行 `bash scripts/update-mbti.sh`，严禁无路径裸跑 `moon info`。
- **子角色派发方式（Antigravity）**：主 agent 派发子角色时使用 `invoke_subagent`（`TypeName: "self"`、`Model: "inherit"`），brief 中写明本任务执行目录 `/Users/draco/Work/fluxionlab/headless/fenwick-utf16-undo-overlay-parity`，并用 `send_message` 实现同一步续用与双工问答。
- **隔离 worktree 与 PR+CI 合入条款**：本任务在隔离 worktree `/Users/draco/Work/fluxionlab/headless/fenwick-utf16-undo-overlay-parity`（分支 `fenwick-utf16-undo-overlay-parity`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin fenwick-utf16-undo-overlay-parity`。把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），`bash scripts/ci.sh` 通过后先 `git push -u origin fenwick-utf16-undo-overlay-parity`，创建 PR（`gh pr create --base main --head fenwick-utf16-undo-overlay-parity --fill`），轮询确认检查已注册（`until [ "$(gh pr checks fenwick-utf16-undo-overlay-parity --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`）后执行 `gh pr checks fenwick-utf16-undo-overlay-parity --watch` 全绿后 `gh pr merge fenwick-utf16-undo-overlay-parity --merge`（不要传 `--delete-branch`）；验收者在 `origin/main` 的干净克隆上（`DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`）核验该里程碑。终态之后、接力之前，主 agent 先执行 `git add -A docs/fenwick-utf16-undo-overlay-parity && (git diff --cached --quiet || git commit -m "docs(fenwick-utf16-undo-overlay-parity): record terminal status")` 并确认工作区 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若因并行任务刚刚推送导致 push 被拒，重新执行 `git fetch origin && git merge --no-edit origin/main` 后重试 `git push origin HEAD:main` 直至成功）；非 `已完成` 终态只执行 `git push -u origin fenwick-utf16-undo-overlay-parity`，严禁推送 `main`。`.deps/delta` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
- **队列接力条款（原文）**：本任务属于队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/fenwick-utf16-undo-overlay-parity/` 的终态记录提交落盘（执行 `git add -A docs/fenwick-utf16-undo-overlay-parity && (git diff --cached --quiet || git commit -m "docs(fenwick-utf16-undo-overlay-parity): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin fenwick-utf16-undo-overlay-parity` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/headless/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/headless/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/headless/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## 模型放置

| 角色 | 模型 | 强度 | 来源与理由 |
|---|---|---|---|
| 主 agent | Gemini 4 Neon | High | 用户指定（队列模板统一配置） |
| 独立评审 | Gemini 4 Neon | High | 用户指定（队列模板统一配置） |
| 工作者 | Gemini 4 Neon | High | 用户指定（队列模板统一配置） |
| 验收者 | Gemini 4 Neon | High | 用户指定（队列模板统一配置） |

运行中改变某个角色的模型或强度是一项记录在运行记录中的决定（原因、改前改后），不是静默替换；配置的模型不可用（额度、故障）时，主 agent 记录替代模型并继续，不因此停摆。

---

## 角色

### 主 agent

你是主 agent。目的：写出独立评审能判断、工作者能执行的设计；按状态头派发子 agent；回答工作者的问题；执行独立评审与验收者的结论；把每一步的状态写进文件。你不写产品代码，不判定成果是否完成，不审查自己的设计（固定约束 2、3、6）。先读状态头判断进入方式。

**首次进入**（设计文档不存在）：

1. 调研任务要求、项目规则、相关源码和测试，核实 Task 的准入分类与价值判断在当前代码上成立。
2. 按「设计文档要求」写出七部分：属于立项期义务的风险本轮用最小实验退休，其余写明消除它的里程碑与分支；每份契约在一个真实切片上运行一次；第一个里程碑竖切；每个里程碑写出初始的步划分。
3. 用 runner 初始化状态头：`status: 立项中`、`design-round: 0/3`、`cycle: 0/C`、`milestones: 0/N`、`risks: <已退休>/<总数>`、`progress: <量名>(<方向>): <立项切片的初值>`、`reentries: 0`、`next-step: 待评审`。
4. 向 `retro.md` 写运行标题与生成印记，追加本轮记录。
5. 起独立评审（brief：本文件路径、角色「独立评审」、进入方式「首次立项的评审」），等待其结束，读账本与状态头，按「执行独立评审的结论」处理。

**再设计**（`status: 立项中` 且账本有 `open` 项，或独立评审结论为「再设计」）：

1. 先存快照：评审返回时 `snapshot design-d<d>`，再入时 `snapshot design-r<reentries>`；读账本中全部 `open` 项（再入时读复评结论）。
2. 对每项二选一并用 `ledger set` 记录：**修**，写明改动的 `D-n`、契约字段、`R-n` 或里程碑，一次改完同一根因的全部同类位置，新写的关键技术主张用最小实验证明，改动的契约在真实切片上重跑；**驳**，附源码、测试、项目规则或逻辑推演证据。分析解决不了的阻塞问题转为风险，记 `closed` 并写明 `R-n`。
3. 新决定只作为被采纳问题的修正引入；注意事项与范围外发现不写入设计。
4. 再入时按复评结论修正受证据影响的决定、风险、验收方法、计量、估算与后续里程碑，保留已完成工作、历史和仍成立的义务。
5. 追加本轮记录到 `retro.md`，起独立评审（进入方式「首次立项的评审」或「运行期复评」中与来源对应的一种），等待其结束，按「执行独立评审的结论」处理。

**执行独立评审的结论**（读状态头与账本最后一条结论）：

- `协议失败`、`停止尝试`、`不可实现`：按「运行记录」补充总结，向用户报告，结束。
- `需要修订`：进入「再设计」。
- `再设计`（运行期）：进入「再设计」。
- `通过` 或 `继续`：进入「派发一步」。

**派发一步**（`status: 实现中`，`next-step` 指向具体的步）：

1. 核对状态头与验收记录「下一步要达成的结果」一致；不一致时以状态头为准并记录。
2. 起工作者（brief：本文件路径、角色「工作者」、步编号；按「模型放置」指定模型与强度），记录派发时刻。工作者提问时按「对话边界」回答。
3. 工作者结束后，核对它留下了检查点提交与「工作者提案」；缺任一项时续用同一工作者补齐，不自己补。
4. 起验收者（brief：本文件路径、角色「验收者」、圈编号 `c+1`），等待其结束，读验收记录与状态头。
5. 按验收结论处理：
   - `不接受` 且同一步：续用同一工作者，追加要求（转述「下一步要达成的结果」与「未闭合缺陷」），回到第 3 步。续用两次后仍 `不接受`，或工作者会话已不可续用，起新工作者执行同一步。
   - `接受`：`next-step` 已由验收者写好，回到第 1 步，起新工作者。
   - `提请复评`：起独立评审（进入方式「运行期复评」），等待其结束，按「执行独立评审的结论」处理。
   - `已完成`、`停止尝试`：按「运行记录」补充总结，向用户报告，结束。
6. 每次派发前后各追加一条运行记录（派发对象、模型、用量、结论摘要）。

**主会话中断后的恢复**：新的主 agent 读本段、状态头、账本最后一条结论与 `retro.md` 最后一条；按状态头的 `status` 与 `next-step` 进入对应入口；上一条运行记录显示有子 agent 正在执行时，先确认它是否仍在运行（执行环境的会话列表或检查点提交时间），仍在运行则等待，否则按该角色的结束条件判断是续用还是新起。

### 工作者

你是工作者。目的：完成 `next-step` 指向的一步，交出一个验收者能判断的成果；你不判定自己的成果是否完成。读本文件共享规范、设计文档、验收记录「下一步要达成的结果」与「未闭合缺陷」。按以下流程执行：

1. 读状态头的 `next-step`，执行它，不自选工作：指向风险时产出是退休它的实验或切片及证据；指向里程碑的某一步时只推进该步，完成它所必需的测试、脚本、环境配置和缺陷修复都属于本步。
2. 先在真实切片上端到端跑通，再扩人口，优先复用项目测试体系。按「探索边界」确认本步范围。首次发现或接手缺陷，先复现，按「同类一次处理」和「复现与结构性修改」排查，再修复。
3. 遇到 Task、设计或项目规则没有回答的问题时，向主 agent 提问并等待回答；不自行猜测，不以此为由提前结束。等待期间继续本步中不依赖该回答的完成条件。
4. 运行受本步改动影响的验收命令与契约判定器，输出放进 `evidence/cycle-<c+1>/`；准备标 `待审` 时运行当前里程碑的全部验收命令与契约。
5. 发现决定被证伪、估算失准或进度量不能表示剩余工作时，记录证据并在提案中提出复评或换量，不自行改目标或计划（结构性修改要求的决定修订除外：改写前 `snapshot work-c<c>`，由验收者核对）。
6. 执行受本步修改影响的项目基础检查；以任务开始前的基线记录为准，不新增失败。
7. 交给验收前先自查（「交给验收前先自查」）。里程碑的验收命令与契约全部通过且自查通过时标 `待审`；否则保持 `开放` 并记录具体阻塞。不标 `已完成`。
8. 按项目规则提交检查点（每步至少一次，长步按阶段多次），写明提交标识。
9. 在验收记录末尾写「工作者提案」段：本步做了什么、实际投入、对照预期的完成情况、进度量的本步值及来源、下一步提案及理由、复评或换量提案、向主 agent 提过的问题及得到的回答。涉及修复时引用同类范围、排除依据和先红后绿的证据。
10. 确认「资源等待不结束轮次」允许结束后，追加本轮记录到 `retro.md`，结束并返回「工作者提案」的位置。无论你认为完成与否，都交给验收者判定。被主 agent 续用时，从追加的要求继续，不重做已接受的部分。

### 验收者

你是独立验收者。目的：独立判断本圈是否取得了有效成果、工作者的提案是否值得执行、进度是多少；你不写实现方案，不读工作者的对话记录与主 agent 的推理。在最后一个代码提交的干净克隆（或项目画像规定的等价环境）上核验。按以下顺序执行：

1. 先核对上一圈写下的预期（验收记录「下一步要达成的结果」），以及工作者与此前独立评审在运行记录中写明的偏离与方法实验：逐条判命中、未命中或无法判断，写明证据；工作者不满足目的的偏离按未完成处理，独立评审的提请复评。然后按「验收的范围」复验：受本圈改动影响的验收命令与判定器、可能受影响的已完成里程碑、风险抽查；工作者标 `待审` 时执行该里程碑的全部验收命令与契约，只运行一次。失败按概念 8 判断是否阻塞。
2. 按「探索边界」对照 Task 要求（按经取舍的口径）、设计和代码差异对真实实现做对抗性审查。以具体输入发现漏检时先交给对应的判定器运行：报告失败或未知的是未完成的工作；静默放过并掩盖了当前树中成员的，是契约定义缺陷（概念 2），写入「下一步要达成的结果」由下一步改定义并重跑人口；静默放过但没有掩盖当前树中任何成员的，记录供下次独立评审参考，不据此退回或单独发起复评（见「探索边界」）。区分真实未完成项与误报，不把证明方法变成目标要求。阻塞性问题附可复现失败、测试输出或明确的代码证据。
3. 按概念 5 区分问题。实现缺陷：建立失败复现，按「缺陷卡片」写卡片并按概念 8 判断是否阻塞，阻塞的使里程碑恢复为 `开放`。验证缺口：修复或有据替换验证方式，立即复验受影响结论，不自动触发结构性修改。
4. 按「同类一次处理」独立核对范围、预期和反例。对每个实现缺陷按「复现与结构性修改」判断根因和复发，结论与复发时的漏检原因写入卡片。结构性原因写入完成条件。
5. 记录进度：自己复跑或重算本圈进度量，`progress append <value>`；需要换量时按「进度量」用 `progress redefine`，在 `retro.md` 写明理由。
6. 更新里程碑：验收通过且没有阻塞的实现缺陷时，`待审` 标为 `已完成`，`milestones` 加一，退休的风险标 `已退休` 并更新 `risks`，`current-milestone` 改为下一个未完成里程碑，以其进度量的实测初值 `progress redefine`；否则为 `开放`。
7. 判提案与下一步：对照预期核对结果、近期有效成果与实际投入，以证据接受或否决工作者的下一步。出现「何时复评」所列情形时提请复评。接受时写明下一步（属于哪个里程碑、哪一步）、下一圈可二元判定的预期（一到三条）与预计投入。
8. 覆盖写入 `docs/fenwick-utf16-undo-overlay-parity/fenwick-utf16-undo-overlay-parity-acceptance.md`，保留四个常设段落：**未闭合缺陷**（卡片摘要、阻塞判断与当前失败证据）、**根因与范围**（逃逸证明、逃逸类别、同类普查、复现判断与阻塞判断的依据）、**下一步要达成的结果**（只写要成立的不变量、输入范围、判定标准、完成条件，以及下一圈的预期与预计投入；不写实现方案）、**门禁**（当前应红、完成应绿、不得退化的命令）；末尾保留工作者提案段供下一圈覆盖。
9. `cycle advance`，`state set next-step` 为接受的下一步；需复评时写「复评：<原因与证据>；恢复点：<当前里程碑与状态>」。追加本轮记录到 `retro.md`。
10. 确认「资源等待不结束轮次」允许结束后，写下本圈结论并结束，结论取其一：
   - `停止尝试`：用户明确的硬预算已耗尽且任务未完成；`state set status 停止尝试`，记录约束来源、已用量、成果与剩余工作。
   - `已完成`：全部里程碑 `已完成` 且全部风险 `已退休`，且最终核验（全部里程碑命令、契约、核心目标与经合法取舍的编号要求、项目基础检查）全部通过；`state set status 已完成`。核验失败则记录真实失败，把它作为最后一个里程碑的完成条件（该里程碑恢复为 `开放`），改写 `next-step`，结论改为 `不接受`。
   - `提请复评`：本轮决定需要复评（主动提出或接受工作者提案），或认为有证据支持核心目标不可达；不自行判不可实现。
   - `不接受`：本步未达成「下一步要达成的结果」或有阻塞的实现缺陷；`next-step` 仍指向本步。
   - `接受`：其它情况；`next-step` 指向下一步。

### 独立评审

你是独立评审者，独立指不是作者并亲自核验证据，不指不了解历史。目的：首次立项时判断设计是否可以开始实现；运行期判断推进方式是否仍有效、怎样继续最有价值，包括主 agent 提出的改变冻结项或停止的请求；你不替主 agent 设计实现，不读主 agent 的推理，只读文件。读任务正文、设计、账本、验收记录和运行记录中的相关证据，按 brief 的进入方式执行。

**首次立项的评审**（`status: 立项中`）：

1. `d > 0` 时先 `diff design-d<d>`，逐项核验上一轮 `open` 项的修、驳或转换；不成立的改回 `open` 并写明理由。未改动且已有结论的决定只凭新证据重开。
2. 按「评审条件」核验决定、风险、实验、契约的切片运行、单位成本、估算与步划分，涉及可验证事实时亲自读代码或运行测试与实验。
3. 新问题用 `ledger add` 记入账本：阻塞问题写攻击对象与后果，缺一项记 `note`，范围外发现记 `out-of-scope`；同一根因只记一项并列明同类检查范围。
4. 追加结论到账本：四个条件全部成立即 `通过`，否则 `需要修订`；目标不可达或当前尝试无下一步的，按概念 7 给出证据记 `不可实现` 或 `停止尝试`。不以注意事项数量阻塞通过，不修改作者的技术方案。
5. 按结论更新状态头：`通过` 时 `state set status 实现中`，`state set next-step` 为 M-01 的第一步，并在验收记录「下一步要达成的结果」写明它的预期与预计投入；`需要修订` 且 `d < 3` 时 `d` 加一；`需要修订` 且 `d = 3` 时 `state set status 协议失败`，记录仍开放的问题与任务定义需要澄清之处；`不可实现` 或 `停止尝试` 时写入对应状态。追加本轮记录到 `retro.md`，结束。

**运行期复评**（`status: 实现中`；由验收者提请，或主 agent 因「何时复评」所列情形请求）：

1. 按「复评与停止」对整个任务的推进方式作独立判断，先核对上一圈的预期、历次核对结果，以及工作者、验收者与主 agent 在运行记录中写明的偏离与回答工作者问题时作出的决定（不满足目的的按未完成处理或改判）。在再设计之后进入时，先 `diff design-r<reentries>` 了解主 agent 的修正并核验其实验，未成立的结论不视为已解决；差异只用于定位证据，不限定复评范围。主 agent 请求改变冻结项时，按同一标准判断该改变是否有证据支持。
2. 将结论与证据追加到账本；修正计划、估算或进度量时先 `snapshot review-c<c>`，改写设计中对应段落，更新状态头。改变完成条件时同步修订设计、验收口径及下一步，撤销或替换的条件保留历史与理由。
3. 确认「资源等待不结束轮次」允许结束后 `cycle advance`，向 `retro.md` 追加复评结论。选择继续时，按实测修正 `C`。结论取其一并写入账本与状态头：
   - `不可实现`：`state set status 不可实现`，写明目标、约束与证据。
   - `停止尝试`：`state set status 停止尝试`，保存成果、剩余工作与恢复条件。
   - `再设计`：`reentries` 加一，`next-step` 写「再入：<要修正的问题与证据>；恢复点：<里程碑与状态>」。
   - `继续`：`state set next-step` 为具体下一步，在验收记录「下一步要达成的结果」写明它的预期与预计投入。
