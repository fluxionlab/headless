```text
status: 已完成
design-round: 0/3
cycle: 3/4
current-milestone: M-03
milestones: 3/3
risks: 5/5
progress: milestones_completed(up): 0, 1, 2, 3
reentries: 0
next-step: 无（全部里程碑、风险与最终全量核验已完成；交主 agent 补充终态总结、同步终态记录并执行队列接力）
```

# 设计文档：`headless-utf16-and-undo`

## 1. 背景与基线

- **任务来源**：队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md` Q-03，目标是在 `fluxionlab/headless` 中交付两个严格隔离的 L2 纯 MoonBit 1.0 子包：`src/utf16/`（零外部依赖）与 `src/undo/`（仅依赖 `fluxionlab/delta`），并通过 `PR + CI` 合入 `main`。
- **基线 Git 状态**：
  - 分支：`headless-utf16-and-undo`（隔离 worktree `/Users/draco/Work/fluxionlab/headless/headless-utf16-and-undo`）
  - 基线 commit：`2b3ecddcb6d914aa74fb910772789f1790c5e45d`（`queue(headless): mark Q-03 headless-utf16-and-undo 修复中`）
  - 已有包：`./src/moon.pkg`（根包 `fluxionlab/headless` 脚手架，1 个测试）
  - 符号链接 `.deps/delta -> /Users/draco/Work/fluxionlab/delta`（只读上游，0 未提交改动）
- **基线门禁与环境验证**（证据：`docs/headless-utf16-and-undo/evidence/d0/baseline-ci.txt`、`evidence/d0/baseline-env.txt`）：
  - `moon 0.1.20261207`、`node v26.13.0`、`gh` 已登录 `sskyy`（SSH + `repo` 权限）。
  - `bash scripts/ci.sh` 连续 5 次采样全部退出 0：冷启动约 1.92s，热态 5 次耗时 `[290, 270, 271, 283, 267]` ms（中位 271 ms），`native` / `js` / `wasm-gc` 三后端 1/1 测试全绿、零警告、`.mbti` 零漂移、`.deps/delta` 零污染。
  - 源码核验 `.deps/delta/src/core/runtime.mbt:882-893` 与 `scope.mbt:33-52`：`Runtime::try_create_child_scope(owner?)` 检查 `(slot.flags & (SCOPE_FLAG_ALIVE | SCOPE_FLAG_DISPOSING)) == SCOPE_FLAG_ALIVE && slot.gen == gen` 且校验 `physical_equal(self, parent.rt)`，能以零分配拒绝已销毁、`DISPOSING`、跨 Runtime、回收复用及缺失父作用域。

## 2. 目标与完成定义

| 编号 | 对应要求 | 确立方式 |
|---|---|---|
| 核心目标 1 | `src/utf16/` 零依赖文本簇与词边界纯代数 | 验收契约 C-01（三后端确定性单测、往返对称性全量校验与固定种子序列对照 + `bash scripts/ci.sh`） |
| 核心目标 2 | `src/undo/` 强制 `@delta.OwnerScope` 绑定合并撤销/重做栈 | 验收契约 C-02（三后端确定性单测、闭包引用环释放归零、`UndoDiagnostics::is_clean() && rt.diagnostics().is_clean()` + `bash scripts/ci.sh`） |
| 核心目标 3 | 严格目录隔离并通过 `PR + CI` 合入 `main` | 验收契约 C-03（路径白名单检查 + `bash scripts/ci.sh` + GitHub PR Checks 全绿合并 + `origin/main` 干净克隆复验） |
| REQ-01 | `src/utf16/` 零外部依赖、全 `Int32` 偏移 | 检查 `src/utf16/moon.pkg` 无任何 `import` 且 `src/utf16/pkg.generated.mbti` 仅使用 `Int32`/`String`/`Bool` 等核心类型 |
| REQ-02 | UTF-16 光标钳制、对齐与代码点步进不劈裂代理对或 `\r\n` | `src/utf16/` 单测覆盖 BMP、代理对、孤立高低代理、`\r\n`、孤立 `\r`/`\n` 及越界偏移 |
| REQ-03 | 扩展字素簇（EGC）边界判定、吸附、步进与往返对称 | 单一边界谓词驱动全套 API；单测覆盖 `👨‍👩‍👧‍👦`、`👩🏽‍💻`、`🏳️‍🌈`、`1️⃣`、肤色修饰符、组合变音符、偶/奇国旗对及全边界 `prev(next(p))==p` / `next(prev(p))==p` 对称性 |
| REQ-04 | CJK/ASCII/空白/标点词边界跳转（`prev_word_offset`/`next_word_offset`）与行首/行尾扫描 | 单测覆盖中英日韩/非 BMP 汉字/标点/Emoji/空白/换行混排，断言每一步落于合法 EGC 边界且行首/行尾正确处理 `\n`/`\r\n`/`\r` |
| REQ-05 | 防 `Int32` 加法溢出的 `saturating_range_end` | 单测覆盖 `2147483647`、`-2147483648`、正负长度溢出、可选 `max_len` 钳制，三后端零环绕 |
| REQ-06 | `src/undo/` 仅依赖 `fluxionlab/delta`，`UndoStack[Entry]` 合并/截断 `redo`/`max_entries` 淘汰/`break_coalescing`/`clear` | 检查 `src/undo/moon.pkg` 仅导入 `fluxionlab/delta`；单测与白盒测试覆盖合并谓词、合并键、滑动时间窗、`NaN`/`±Inf`/负窗防御、淘汰即刻清槽 |
| REQ-07 | `undo`/`redo` 内置防重入锁 `is_replaying()` | 单测覆盖回放期重入 `push`/`undo`/`redo`/`clear` 拦截，及 `raise?` 异常退出后 `is_replaying()` 确定性复位为 `false` |
| REQ-08 | `rt.try_create_child_scope(owner~)` 生命周期挂靠、自动清空闭包槽位与 `UndoDiagnostics::is_clean()` | 单测覆盖已销毁/`DISPOSING`/跨 Runtime/缺失父作用域零分配拒绝、模拟引用环闭包在 `OwnerScope::dispose()` 与显式 `dispose()` 后全释放、白盒断言底层数组与闭包槽清空、双诊断归零 |
| REQ-09 | 目录隔离、`update-mbti.sh`、`ci.sh`、`PR + CI` 合入 `main` 与干净克隆复验 | `git diff --name-only` 路径校验、`bash scripts/ci.sh`、`gh pr checks --watch`、`gh pr merge --merge`、`origin/main` 干净克隆全绿 |

**完成定义**：全部核心目标的验收契约（C-01、C-02、C-03）通过，全部风险（`R-00..R-04`）状态为 `已退休`，全部里程碑（`M-01..M-03`）状态为 `已完成`，且最终核验全绿。

## 3. 决定登记

- **D-01（子包目录与依赖边界）**：新建两个独立子包 `src/utf16/`（`fluxionlab/headless/utf16`，`moon.pkg` 为零外部依赖）与 `src/undo/`（`fluxionlab/headless/undo`，`moon.pkg` 仅导入 `"fluxionlab/delta"`）。不触碰 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md` 或其它子包（由队列 Q-05 统一收口门面）。
  - **理由**：严格满足队列「各项共同约定」与 REQ-01/REQ-06/REQ-09，保证 3 路并行 worktree 合入 `main` 零冲突；且 `scripts/ci.sh` 与 `scripts/update-mbti.sh` 已通过 `find ./src -name "moon.pkg"` 自动发现所有子包。
  - **证据位置**：`scripts/ci.sh:15-18`、`scripts/update-mbti.sh:17-20`、`docs/headless/headless.md:131,166`。
  - **被否替代方案**：将两模块挂入根包 `src/moon.pkg` 重导出（违反强隔离约定，必与 Q-01/Q-02 冲突）。
  - **返工后果**：若越界修改根包，将在 M-03 合入 `main` 时冲突且违反 REQ-09，需回退重做。

- **D-02（`src/utf16/` 偏移量语义与防溢出 `saturating_range_end`）**：所有公开函数以 `Int32` 表示 UTF-16 代码单元偏移与长度；`clamp_offset(text, offset)` 钳制至 `[0, text.length()]`；`is_valid_offset(text, offset)` 判定合法边界（位于 `[0, len]` 且不落入有效高/低代理对中间，也不落入 `\r\n` 中间）；`snap_offset_down` / `snap_offset_up` 钳制并向低/高吸附至最近合法偏移；`saturating_range_end(start : Int32, length : Int32, max_len? : Int32) -> Int32` 使用 `Int64` 中间运算：先将 `start < 0` 钳为 `0`，`length <= 0` 时端值等于钳制后的 `start`，否则计算 `min(start.to_int64() + length.to_int64(), 2147483647L).to_int()`，若传入 `max_len` 则再钳制至 `[0, max(0, max_len)]`。
  - **理由**：对齐跨仓契约 `docs/l2-architecture-and-seam-contract.md` 第 2.4 节，使用 `Int64` 彻底消除 `native`/`js`/`wasm-gc` 三后端下 `Int32` 加法环绕溢出。
  - **证据位置**：`docs/l2-architecture-and-seam-contract.md:24,27`。
  - **被否替代方案**：用 `Int32` 减法比较 `INT32_MAX - start`（边界分支易漏负数，不如 `Int64` 直观无歧义）。
  - **返工后果**：若溢出在极值测试失败，仅局限于 `src/utf16/` 单函数修复，不影响跨里程碑接口。

- **D-03（单一权威 EGC 边界谓词与严格往返步进语义）**：在 `src/utf16/` 内以单一核心边界判定函数 `is_grapheme_boundary(text, offset)` 作为唯一权威实现 UAX #29 扩展字素簇规则（GB1/GB2 起止边界；GB3 `CR × LF`；GB4/GB5 控制/换行前后必断；GB9 `× (Extend | ZWJ)` 覆盖组合变音符、变体选择符 `U+FE00..=U+FE0F`/`U+E0100..=U+E01EF`、肤色修饰符 `U+1F3FB..=U+1F3FF`、键帽 `U+20E3`、`ZWNJ`、Tag 字符 `U+E0020..=U+E007F`；GB11 向前跳过 `Extend*` 识别 `Extended_Pictographic Extend* ZWJ × Extended_Pictographic`；GB12/GB13 向前统计连续区域指示符 `U+1F1E6..=U+1F1FF` 奇偶个数以精确配对国旗）。所有步进与吸附 API 统一由该谓词派生：
  - `prev_code_point_offset` / `next_code_point_offset`：返回严格小于 / 严格大于 `clamp_offset(text, offset)` 的最近合法 UTF-16 偏移（边界处返回 `0` / `len`）；
  - `prev_grapheme_offset` / `next_grapheme_offset`：返回严格小于 / 严格大于 `clamp_offset(text, offset)` 的最近合法 EGC 边界（边界处返回 `0` / `len`）；
  - `snap_grapheme_down` / `snap_grapheme_up`：在合法 EGC 边界上返回自身，落入簇内部时分别返回所在簇起点 / 终点；
  - `grapheme_count(text)`：统计簇数量；另提供 `slice_utf16(text, start, end)` 安全切片辅助。
  - **理由**：单一边界谓词彻底杜绝前向/后向实现漂移（多副本漂移），天然保证对任意合法 EGC 边界序列 `b_0 < b_1 < ... < b_m` 严格满足 `prev(next(b_k)) == b_k` 与 `next(prev(b_k)) == b_k`，且即使输入落在簇内部，左移落回当前簇首、右移落至当前簇尾，语义与 ICU `BreakIterator` 一致。
  - **证据位置**：UAX #29 GB1–GB13 标准规则；对照参考 `/Users/draco/Work/fluxionlab/prism/main/src/editor/utf16.mbt`（其仅支持代理对与 `\r\n`，本模块升级为完整 EGC）。
  - **被否替代方案**：分别手写独立的 forward 状态机与 backward 状态机（极易在 ZWJ + 肤色修饰符与奇数 RI 国旗序列上出现不对称 bug）。
  - **返工后果**：若分类表遗漏某个 Unicode 范围，只需在同一分类函数增补范围，所有前向/后向/吸附函数同步生效。

- **D-04（EGC 对齐的词边界与行边界定义）**：`prev_word_offset(text, offset)` 与 `next_word_offset(text, offset)` 以扩展字素簇为单位步进，按簇首代码点分为 5 类：`Newline`（`\r\n`、`\n`、孤立 `\r`）、`Whitespace`（`0x0020`、`0x0009`、`0x00A0`、`0x3000` 等水平空白）、`AsciiWord`（`0-9`/`A-Z`/`a-z`/`_`）、`CjkWord`（平假名/片假名 `0x3040..=0x30FF`/`0x31F0..=0x31FF`/`0xFF66..=0xFF9D`、CJK 扩展 A `0x3400..=0x4DBF`、CJK 统一表意 `0x4E00..=0x9FFF`、韩文音节 `0xAC00..=0xD7AF`、兼容表意 `0xF900..=0xFAFF`、非 BMP CJK 扩展 `0x20000..=0x2FA1F`/`0x30000..=0x323AF`）、`PunctOrSymbol`（其余符号、标点与 Emoji 簇）。`next_word_offset` 跳过前导水平空白（若遇到 `Newline` 则停在换行前或跨越单个换行）并消费连续同类词簇；`prev_word_offset` 对称反向跳过尾随水平空白并消费连续同类词簇。`line_start_offset` 与 `line_end_offset` 以 `\r\n`、`\n` 及孤立 `\r` 为硬换行边界，返回合法 UTF-16 偏移。
  - **理由**：以 EGC 为最小步进单元保证带组合重音的 ASCII 词（如 `cafe\u{0301}`）和 ZWJ Emoji 簇永不被词跳转劈裂；同时覆盖 CJK/ASCII/空白/标点与全类换行符。
  - **证据位置**：Q-03 正文要求；参考 `prism/main/src/editor/utf16.mbt:312-446`（在其基础上升级为 EGC 步进并补齐孤立 `\r` 一致性）。
  - **被否替代方案**：按代码单元逐个分类（会劈裂组合重音、肤色修饰符与 ZWJ Emoji）。
  - **返工后果**：局部词类调整不影响 `src/undo/`。

- **D-05（`UndoStack[Entry]` 强制 `OwnerScope` 生命周期构造与销毁契约）**：`src/undo/` 提供 `UndoStack::try_new(rt : @delta.Runtime, owner? : @delta.OwnerScope, max_entries? : Int32, coalesce_window_ms? : Double, coalesce? : (Entry, Entry) -> Entry?, on_release? : (Entry) -> Unit) -> UndoStack[Entry]?`：
  - 内部严格调用 `rt.try_create_child_scope(owner?)` 创建受控子作用域；若返回 `None`（父作用域已销毁、`DISPOSING`、跨 Runtime、回收复用或省略 `owner` 时无活跃作用域），直接返回 `None`，在 `Runtime` 内零分配。
  - 构造成功后在子作用域注册 `child_scope.on_cleanup(...)`：幂等将 `disposed = true`，先把内部 `undo` / `redo` 槽位全部置 `None` 并换为空数组 `[]`、`undo_head = 0`、`can_coalesce = false`，清空 `coalesce = None`、`on_release = None`、`scope = None`，最后对排出的旧条目逐一触发保存的 `on_release` 回调（若提供）。
  - 提供显式 `UndoStack::dispose(self)`：通过销毁所绑定的 `child_scope` 触发同一条幂等清理路径（与父 `OwnerScope::dispose()` 完全一致，无双写漂移）。
  - 已销毁的 `UndoStack` 上，所有写/回放操作（`push`、`undo`、`redo`）返回 `false`，`clear`/`break_coalescing`/`dispose` 为安全空操作，`peek_undo`/`peek_redo` 返回 `None`，`is_alive()` 为 `false`。
  - **理由**：满足 `docs/agent-project-profile.md` 第 3.1 节与 `docs/l2-architecture-and-seam-contract.md` 第 3.5 节双重零泄漏约束，彻底切断 `UndoStack <-> Entry(closure)` Perceus RC 引用环。
  - **证据位置**：`.deps/delta/src/core/scope.mbt:33-52`、`.deps/delta/src/core/runtime.mbt:882-893`。
  - **被否替代方案**：使用 `rt.create_scope()`（会在无活跃作用域时静默创建孤立作用域，且无法显式拒绝 `DISPOSING`/死父作用域）。
  - **返工后果**：若构造器签名变化将影响 `src/undo/` 测试与后续 Q-05 门面，因此在立项期冻结。

- **D-06（`UndoStack` 即刻清槽的有界存储与 `UndoDiagnostics`）**：内部采用 `undo : Array[UndoSlot[Entry]?]`（配 `undo_head : Int32` 均摊 `O(1)` 淘汰 + 定期紧缩）与 `redo : Array[UndoSlot[Entry]?]` 存储条目；任何时刻发生 `max_entries` 头部淘汰、`pop`、截断 `redo`、`clear()` 或 `dispose()`，均**立即**将对应数组槽位置为 `None`（并在截断/清空时释放底层数组），绝不在 `0..<undo_head` 中滞留已淘汰条目或闭包。默认 `max_entries = 100`；`max_entries <= 0` 时容许构造但不滞留条目（`push` 清空 `redo`、断合并并返回 `false`）。暴露 `#derive(Eq, Debug)` 结构体 `UndoDiagnostics`（字段：`alive`、`active_scope`、`retained_undo_entries`、`retained_redo_entries`、`retained_closures`、`replaying`、`evicted_entries`、`coalesced_entries`）及 `UndoDiagnostics::is_clean(self) -> Bool`（要求 `!alive && !active_scope && retained_undo_entries == 0 && retained_redo_entries == 0 && retained_closures == 0 && !replaying`）。
  - **理由**：修复 `prism/main/src/editor/undo.mbt` 中 `undo_head` 前移但旧槽未置空导致闭包延迟滞留的隐患；`retained_closures` 统计现存条目数加上仍持有的栈级 `coalesce`/`on_release` 闭包数，销毁后严格归 `0`。
  - **证据位置**：`prism/main/src/editor/undo.mbt:120-123`、`docs/agent-project-profile.md:26`。
  - **被否替代方案**：`Array[UndoSlot[Entry]]` 延迟紧缩（在两次紧缩之间会滞留已淘汰的命令闭包，违反 Perceus 即刻释放要求）。
  - **返工后果**：数据结构为私有字段，可在不破公开 API 的前提下微调，但诊断字段冻结。

- **D-07（连续编辑合并语义：自定义谓词/合并器、合并键与滑动时间窗口）**：`push(self, entry : Entry, timestamp_ms? : Double, coalesce_key? : String, coalesce? : (Entry, Entry) -> Entry?) -> Bool` 支持三重可组合条件：
  1. 必须 `can_coalesce == true` 且 `undo_len() > 0`（`break_coalescing()`、`undo`、`redo`、`clear` 均将 `can_coalesce` 置为 `false`）；
  2. 若配置了 `coalesce_window_ms`：构造期校验仅有限且 `>= 0.0` 的值有效（`NaN`、`±Infinity` 或负值统一视为无效并禁用窗口合并，绝不混入 `NaN`）；合并时要求前条与新条的 `timestamp_ms` 均为有限值且 `0.0 <= next_ts - prev_ts <= window`（合并后更新栈顶时间戳为 `next_ts`，形成标准连续打字/拖拽滑动窗口）；
  3. `coalesce_key` 匹配规则：双方同为 `None` 或同为 `Some(k)` 且键相等时允许合并，一有一无或键不等则不合并；
  4. 合并执行器优先取本次 `push` 传入的 `coalesce?`，否则取栈级默认 `self.coalesce`；调用 `merge(top_entry, entry)` 返回 `Some(merged)` 时原地替换栈顶条目（不增加 `undo_len`、不触发淘汰，若存在 `on_release` 不对已并入新条目的旧值误判为丢弃——仅真正淘汰/清空/截断/销毁时调用 `on_release`），返回 `None` 时作为新条目入栈。
  - **理由**：用单个 `(Entry, Entry) -> Entry?` 统一表达「自定义合并谓词 + 合并构造」，避免谓词与合并函数分离导致的契约失配，同时完整覆盖时间窗、合并键与打断合并场景。
  - **证据位置**：Q-03 正文要求；`.deps/delta/src/time/virtual_clock.mbt:3`（有限值判定 `!v.is_nan() && !v.is_inf()`）。
  - **被否替代方案**：仅提供无合并函数的覆盖式合并（无法把前条的 `before` 与新条的 `after` 合成单条可逆编辑）。
  - **返工后果**：影响 `UndoStack::push` 签名，故在立项期冻结。

- **D-08（`undo`/`redo` 回放防重入锁与异常/销毁安全）**：提供 `UndoStack::undo(self, apply : (Entry) -> Unit raise?) -> Bool raise?` 与 `UndoStack::redo(self, apply : (Entry) -> Unit raise?) -> Bool raise?`，配合只读查询 `is_replaying(self) -> Bool`、`can_undo`、`can_redo`、`undo_len`、`redo_len`、`peek_undo`、`peek_redo`、`max_entries`、`is_alive`、`is_disposed`、`break_coalescing`、`clear`。执行流程：
  - 若 `self.disposed || self.replaying || !self.can_undo()`（或 `!self.can_redo()`），直接返回 `false`。
  - 先弹出条目并移入对侧栈（`undo -> redo`，`redo -> undo` 且遵守 `max_entries`）、设置 `can_coalesce = false`，再置 `self.replaying = true` 并用 `defer { self.replaying = false }` 包裹 `apply(entry)`。
  - 在 `replaying == true` 期间，重入调用 `push`、`undo`、`redo` 返回 `false`、`clear` 为安全空操作（不破坏栈状态）；但显式 `dispose()` 或外层 `OwnerScope::dispose()` 仍立即清空所有槽位并标记 `disposed = true`，保证即使回放期间触发组件卸载也不会泄漏任何条目或闭包；若 `apply` 抛出异常，`defer` 仍确保 `replaying` 确定性复位为 `false`。
  - **理由**：先转移栈位再调用 `apply` 可保证回调内读取 `can_undo()`/`can_redo()` 一致，且若回调内销毁所属 `OwnerScope`，对侧栈上的该条目也能随栈一并被清空而不会在回调返回后被写回。
  - **证据位置**：`.deps/delta/src/core/scope.mbt:68-75`（`raise?` 与 `defer` 规范用法）。
  - **被否替代方案**：`apply` 返回后再压入对侧栈（若 `apply` 内触发 `owner.dispose()`，返回后会把条目重新压进已销毁栈造成泄漏）。
  - **返工后果**：回放期间的状态机不变量决定防重入与零泄漏正确性，立项期冻结。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与分支 |
|---|---|---|---|---|
| R-00 | `已退休` | `@delta` `try_create_child_scope` 是否真正拒绝 `DISPOSING` 父作用域；本地 `moon`/`node`/`gh` 与 `ci.sh` 工具链是否就绪 | D-01, D-05 | **立项期义务，已在 d0 退休**：已核验 `.deps/delta/src/core/runtime.mbt:891` 与 `scope_test.mbt`、`gh auth status` 与 5 次基线 `bash scripts/ci.sh`（证据 `evidence/d0/baseline-ci.txt`、`evidence/d0/baseline-env.txt`）。 |
| R-01 | `已退休` | 扩展字素簇（ZWJ + 肤色 + 变体选择符 + 奇偶区域指示符国旗对 + 组合重音）在单一边界谓词下是否在三后端全量满足前向/后向往返对称与无死循环 | D-03, D-04 | **已在 c1（M-01）退休**：干净克隆 `2b87448` 上三后端 `bash scripts/ci.sh`（11/11 全绿，含 150 组固定种子随机序列全边界对称测试与独立 Emoji 15/16 ZWJ/RI 对抗用例）全量验证通过（证据 `evidence/cycle-1/verifier-report.txt`）。 |
| R-02 | `已退休` | `src/utf16/` 零依赖空 `moon.pkg` 在 `scripts/update-mbti.sh` 与三后端 `ci.sh` 下的打包兼容，以及 `Int32` 极值在 `js`/`wasm-gc`/`native` 下的无环绕一致性 | D-01, D-02 | **已在 c1（M-01）退休**：`src/utf16/moon.pkg` 零外部导入在 `update-mbti.sh` 与三后端 `ci.sh` 零警告通过，`saturating_range_end` 与全部 API 在 `Int32` 极值下三后端零环绕（证据 `evidence/cycle-1/verifier-report.txt`）。 |
| R-03 | `已退休` | `UndoStack[Entry]` 在闭包捕获外部计数与自身引用（模拟 Perceus RC 引用环）、`max_entries` 淘汰、回放重入、`raise?` 异常退出及回放中销毁 `OwnerScope` 场景下的零滞留与双诊断归零 | D-05, D-06, D-07, D-08 | **已在 c2（M-02）退休**：干净克隆 `3dfeed6` 上三后端 `bash scripts/ci.sh`（21/21 全绿，含 10 项 `src/undo/` 黑盒/白盒测试、模拟引用环释放双诊断归零、5 项负向自查与 6 项独立对抗测试）全量验证通过（证据 `evidence/cycle-2/verifier-report.txt`）。 |
| R-04 | `已退休` | 并发 worktree（Q-01/Q-02）合入 `main` 后，本分支 `git merge origin/main`、GitHub Actions（`ubuntu-latest` + `macos-latest`）及 `origin/main` 干净克隆复验是否存在冲突或环境差异 | D-01 | **已在 c3（M-03）退休**：零冲突合并 `origin/main`（`0334e64e`）、PR `#2` 双平台 CI（`ubuntu-latest` 36s + `macos-latest` 39s）全绿并以 `--merge` 合入 `main`（`ac8ed663`），在最新 `origin/main`（`9849ed23`）独立干净克隆上复跑 `ensure-deps.sh && ci.sh` 三后端 39/39 全绿零警告（证据 `evidence/cycle-3/verifier-report.txt`）。 |

## 5. 验收契约

本任务为 **A 类任务**，3 条核心目标各自对应 1 份可执行门禁与确定性单测契约：

### 契约 C-01（对应核心目标 1：`src/utf16/` 纯代数与对称性）
- **适用条件与结束依据**：适用于 `src/utf16/` 全部公开函数与测试；当全部测试通过且 `bash scripts/ci.sh` 三后端 `--deny-warn` 零警告、`.mbti` 零漂移、无任何外部依赖时结束。
- **人口的权威来源**：`src/utf16/pkg.generated.mbti` 导出的全部公开符号 + `src/utf16/*_test.mbt` / `*_wbtest.mbt` 全量用例（覆盖 REQ-01..REQ-05 每一类字符与极值输入）。
- **信任基**：MoonBit 1.0 官方工具链（`moon fmt`、`moon info`、`moon check --deny-warn`、`moon test`）在 `native`、`js`、`wasm-gc` 三后端的语言与运行时语义，以及仓库既有 `scripts/ci.sh`。
- **未知即失败**：`moon check --deny-warn` 任何警告或错误、`moon test` 任何跳过/失败、`.mbti` 未追踪或漂移、`src/utf16/moon.pkg` 出现非空外部依赖均直接判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向验证（`bash scripts/ci.sh` 全绿）+ 负向对照（工作者交验前在测试中验证已知错误条件如分裂代理对/溢出/不对称能使对应断言失败，还原后通过；验收者在干净克隆上独立构造额外边界反例复验）。
- **一次真实切片上的运行（d0 基线）**：运行 `bash scripts/ci.sh` 5 次采样（证据 `evidence/d0/baseline-ci.txt`）：通过 1/1（基线根包）、失败 0、未知 0；单位成本中位 `271 ms`（热态）/ `1.92 s`（冷态）；样本数 5。`src/utf16/` 尚未创建（0 符号），将在 M-01 竖切后按实际用例全量运行。

### 契约 C-02（对应核心目标 2：`src/undo/` 合并撤销/重做与零泄漏）
- **适用条件与结束依据**：适用于 `src/undo/` 全部公开类型/方法与测试；当合并、淘汰、防重入、`OwnerScope` 生命周期与模拟引用环释放测试在三后端全绿且 `UndoDiagnostics::is_clean() && rt.diagnostics().is_clean()` 为真时结束。
- **人口的权威来源**：`src/undo/pkg.generated.mbti` 导出的全部公开符号 + `src/undo/*_test.mbt` / `*_wbtest.mbt` 全量用例（覆盖 REQ-06..REQ-08 全部状态迁移与销毁路径）。
- **信任基**：MoonBit 1.0 三后端工具链、仓库 `scripts/ci.sh` 与只读上游 `@delta.Runtime::diagnostics().is_clean()`。
- **未知即失败**：`src/undo/moon.pkg` 引入除 `fluxionlab/delta` 外的依赖、任一测试或断言失败、销毁后 `UndoDiagnostics::is_clean()` 或 `rt.diagnostics().is_clean()` 为假、编译警告均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向验证（`bash scripts/ci.sh` 全绿 + 双诊断归零）+ 负向对照（模拟引用环闭包释放计数、重入拦截、死/析构中父作用域拒绝须证明漏拦或未清槽时测试必红）。
- **一次真实切片上的运行（d0 基线）**：与 C-01 共用 `bash scripts/ci.sh` 5 次基线采样（证据 `evidence/d0/baseline-ci.txt`），中位 `271 ms`，基线 `@delta` 冒烟测试 1/1 通过且 `rt.diagnostics().is_clean() == true`。`src/undo/` 将在 M-02 落地并全量运行。

### 契约 C-03（对应核心目标 3：目录隔离与 `PR + CI` 合入 `main`）
- **适用条件与结束依据**：适用于本分支全部改动及合入后的 `origin/main`；当路径白名单零越界、本机 `bash scripts/ci.sh` 全绿、GitHub PR Checks（`ubuntu-latest` + `macos-latest`）全绿并已合并、`origin/main` 干净克隆运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿时结束。
- **人口的权威来源**：`git diff --name-only <merge-base>..HEAD` 变更文件全集、GitHub PR 全部注册检查、以及 `origin/main` 干净克隆的 `find ./src -name "moon.pkg"` 全量包集合。
- **信任基**：Git、`gh` CLI、GitHub Actions（`.github/workflows/ci.yml`）与本机 `scripts/ci.sh`。
- **未知即失败**：存在任何越界路径（改动 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包、队列文档或 `.deps/delta`）、PR 检查未全绿或合并失败、干净克隆任一门禁失败均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：`git diff --name-only` 过滤非白名单路径（应为空）+ `gh pr checks --watch` 全绿 + 干净克隆执行 `ci.sh` 退出 0。
- **一次真实切片上的运行（d0 基线）**：已在 d0 运行路径隔离检查、`gh auth status` 与 `.deps/delta` 只读校验（证据 `evidence/d0/baseline-env.txt`）：越界文件 0、`.deps/delta` 变更 0、`gh` 已认证可用，耗时 `< 1 s`。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|
| M-01 | `已完成` | 无 | REQ-01..05, 核心目标 1 | R-01, R-02 | `milestones_completed(up)`（M-01 内核对 `utf16_tests_passed` 与 `ci.sh`） | 1 圈 |
| M-02 | `已完成` | M-01 | REQ-06..08, 核心目标 2 | R-03 | `milestones_completed(up)`（M-02 内核对 `undo_tests_passed` 与双诊断归零） | 1 圈 |
| M-03 | `已完成` | M-02 | REQ-09, 核心目标 3 | R-04 | `milestones_completed(up)`（M-03 内核对 PR 合并与 `origin/main` 干净克隆全绿） | 1 圈 |

### M-01（竖切片）：交付零依赖 `src/utf16/` 并三后端全绿
- **可观察结果**：`src/utf16/`（`moon.pkg`、实现文件、`pkg.generated.mbti`、黑盒/白盒测试）完整落地并通过 `bash scripts/ci.sh` 三后端 `--deny-warn` 零警告全绿。
- **验收命令**：
  1. 确认 `src/utf16/moon.pkg` 零外部导入且无越界路径改动；
  2. `bash scripts/ci.sh`（覆盖 `moon fmt --check`、`.mbti` 零漂移、三后端 `moon check --deny-warn` 与 `moon test`、`.deps/delta` 零污染）。
- **量反映不了的完成条件**：
  - 覆盖代理对、孤立高低代理、`\r\n` / 孤立 `\r` / `\n`、ZWJ 家庭 Emoji `👨‍👩‍👧‍👦`、带肤色修饰符的 ZWJ `👩🏽‍💻`、变体选择符与键帽 `1️⃣`、偶/奇国旗对 `🇺🇸🇨🇳` / `🇺🇸🇺`、组合变音符 `e\u{0301}`、中英日韩+非 BMP 汉字+标点+Emoji 混排；
  - 对上述全部测试文本及固定种子随机生成序列断言全边界往返对称性（`prev_grapheme_offset(next_grapheme_offset(p)) == p`、`next_grapheme_offset(prev_grapheme_offset(p)) == p`）且 `prev_word_offset`/`next_word_offset` 始终落于合法 EGC 边界；
  - `saturating_range_end` 覆盖 `Int32` 极值（`2147483647`、`-2147483648`、负长度与 `max_len`）无溢出。
- **初始步划分**：
  - `M-01.S1`：一次性完成 `src/utf16/` 全部实现、生成 `.mbti`、编写完备单测、三后端 `ci.sh` 跑通并提交检查点（单步规模适中，避免拆分导致重复干净克隆开销超过单步返工成本）。

### M-02：交付强制 `OwnerScope` 绑定的 `src/undo/` 并三后端全绿
- **可观察结果**：`src/undo/`（`moon.pkg` 仅依赖 `fluxionlab/delta`、实现文件、`pkg.generated.mbti`、黑盒/白盒测试）完整落地并通过 `bash scripts/ci.sh` 三后端 `--deny-warn` 零警告全绿。
- **验收命令**：
  1. 确认 `src/undo/moon.pkg` 仅依赖 `fluxionlab/delta` 且无越界路径改动；
  2. `bash scripts/ci.sh`。
- **量反映不了的完成条件**：
  - 覆盖连续编辑合并（自定义合并谓词/合并器、`coalesce_key`、滑动 `coalesce_window_ms`、`NaN`/`±Inf`/负窗防御、`break_coalescing()`）、新写入截断 `redo`、按 `max_entries` 淘汰最旧记录（含 `max_entries <= 0` 与淘汰即刻清槽）、`clear()`；
  - 覆盖 `undo`/`redo` 回放期 `is_replaying() == true`、重入 `push`/`undo`/`redo`/`clear` 拦截、`raise?` 异常退出后 `is_replaying()` 复位及回放中销毁 `OwnerScope` 无残留；
  - 覆盖 `try_new` 拒绝已销毁/`DISPOSING`/跨 Runtime/缺失父作用域且 `rt.diagnostics()` 零分配增长；
  - 覆盖条目闭包捕获外部计数与栈自身引用（模拟 Perceus RC 引用环）时，`OwnerScope::dispose()` 与显式 `dispose()` 自动清空 `undo`/`redo` 与栈级闭包槽，白盒验证内部数组与闭包槽清空，且 `stack.diagnostics().is_clean() && rt.diagnostics().is_clean()` 为真（含固定种子多轮交错压力序列）。
- **初始步划分**：
  - `M-02.S1`：一次性完成 `src/undo/` 全部实现、生成 `.mbti`、编写完备黑盒与白盒单测、三后端 `ci.sh` 跑通并提交检查点。

### M-03：隔离边界核验与 `PR + CI` 合入 `main`
- **可观察结果**：分支合并最新 `origin/main`、通过 `bash scripts/ci.sh`、经 GitHub PR 且 `ubuntu-latest` / `macos-latest` 检查全绿后以 `--merge` 合入 `main`；验收者在 `origin/main` 的干净克隆上运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 全绿。
- **验收命令**：
  1. 确认本任务变更文件严格位于 `src/utf16/`、`src/undo/`、`docs/headless-utf16-and-undo/`（未触碰 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包、队列文档或 `.deps/delta`）；
  2. 核实 `git fetch origin && git merge-base --is-ancestor <pr_head_sha> origin/main` 退出 0 且 PR 状态为 `MERGED`、CI checks 全绿；
  3. 在 `origin/main` 干净克隆上运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 退出 0。
- **初始步划分**：
  - `M-03.S1`：工作者合并 `origin/main`、复跑 `bash scripts/ci.sh`、推送 `origin headless-utf16-and-undo`、创建 PR 并轮询 `gh pr checks --watch` 全绿后执行 `gh pr merge headless-utf16-and-undo --merge`（不传 `--delete-branch`），记录 PR 与合并提交证据。

## 7. 估算与硬预算

- **预计总圈数 `C = 4`**（3 个里程碑各 1 圈 + 1 圈缺陷修正缓冲）。
- **估算依据与假设**：
  - 实测单位成本（d0 基线）：单次 `bash scripts/ci.sh` 冷态约 `1.92 s`、热态中位 `271 ms`；单次干净克隆 + 依赖链接 + `ci.sh` 预计 `< 15 s`；GitHub Actions PR 检查预计 `2–5 min`（假设值，本项目尚无上一任务终止总结实测值）。
  - 单步工作者墙钟预计 `3–6 min`，单圈验收者墙钟预计 `1–3 min`，复评预期 `0` 次。
  - 下一次核对点：M-01 验收完成时依据 M-01 实际墙钟与缺陷数核对 M-02/M-03 估算。
- **用户硬预算（与估算分开，不可上调）**：
  - 付费验证上限：`0 美元`（来源：Task「价值判断」；当前已用量：`0 美元`）。
  - 残余容忍：`0`（来源：Task「价值判断」；无降级分支）。
