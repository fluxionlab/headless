# 任务

status: 已完成

会话后端：Antigravity（独立顶层会话；编排任务内部子角色使用 Antigravity 原生 `invoke_subagent` 隔离执行）
会话启动：`/Users/draco/Work/fluxionlab/headless/main/prompt/skill/new-antigravity-session.md`（派发多行模板时必须经 `--stdin <<'PROMPT_EOF'` 传入 `bash /Users/draco/Work/fluxionlab/headless/main/prompt/skill/new_antigravity_session.sh -w <执行目录> --model gemini-4-neon-high --stdin <<'PROMPT_EOF'`，严禁将含反引号的多行模板置于双引号参数内）
会话启动参数：`-w /Users/draco/Work/fluxionlab/headless/main --model gemini-4-neon-high`
主仓库根：`/Users/draco/Work/fluxionlab/headless/main`（检出主分支 `main`，远端 `origin`）
hub：`/Users/draco/Work/fluxionlab/headless`（隔离 worktree 建在 `<hub>/<任务名>`）
并发上限：3（同时处于`修复中`的行数上限）
模型放置（编排项）：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High

你的任务是：作为**队列调度者**检查一次本文「队列」表，严格按下方「分支」完成状态更新与新 session 派发；处理完立即结束，不向用户提问，不等待下游任务完成。

职责红线：你只做按第 0 步拉取与同步本文改动、按「建立 worktree」与「收尾 worktree」执行 git 命令、按模板启动新 session。**严禁**自己调用任务生成 skill、自己当主 agent、自己建立并行监督或执行汇合、自己执行 Task 1、自己修复业务代码、修改来源文档或改写队列项的范围与正文。

## 分支

0. 在主仓库根执行 `git pull --ff-only`，然后读本文开头 `status` 与「队列」表。本文的每次改动在标记后立即同步。下文的「同步」指：在主仓库根提交本文的改动并 `git push origin main`；推送被拒绝时 `git pull --ff-only`，从第 0 步重新执行一次。

1. 如果本文开头 `status` 为 `已解除` 或 `已完成`：直接结束，不启动新 session。

2. 对每一个 `修复中` 的任务，按该行 `类型` 检查进度：`编排` 项与 `循环` 项读 `<执行目录>/docs/${任务名}/${任务名}.md`（按 2.1–2.3）；`并列` 项读主仓库根下的 `prompt/${任务名}.md`（按 2.4–2.6）。`执行目录` 由该行 `隔离` 列决定：`main` 为主仓库根，`worktree` 为 `/Users/draco/Work/fluxionlab/headless/${任务名}`。

   2.1. 如果 status 为 `已完成`：`隔离`=`worktree` 时先按「收尾 worktree」执行；收尾成立后（或 `隔离`=`main`）将该行状态改为 `已修复`，同步。收尾不成立时该行保持 `修复中`，在结束前报告。

   2.2. 如果 status 为 `停止尝试`、`不可实现` 或 `协议失败`：将该行状态改为 `已终止`，同步。worktree 与分支保留给用户，本文不处理。

   2.3. 如果没有该文件，或 status 为 `立项中` 或 `实现中`：该行不动。

   2.4. 如果 status 为 `已完成`：将该行状态改为 `已修复`，同步。

   2.5. 如果 status 为 `部分完成` 或 `已解除`：将该行状态改为 `已终止`，同步。汇合残留的 worktree 与分支保留给用户，本文不处理。

   2.6. 如果没有该文件，或 status 为 `进行中` 或 `汇合中`：该行不动。

3. 当 `修复中` 的行数少于 `并发上限` 时，循环派发可运行的任务，直到 `修复中` 行数达到 `并发上限` 或没有可派发的行：

   3.1. **选行**：按优先级（`P0` → `P1` → `P2`，优先级相同取表中更靠前的一行）选取第一行满足以下全部条件的任务：
        - `状态` 为 `未修复`；
        - `依赖` 为 `无`，或所列每个 `id` 的状态都为 `已修复`（`依赖` 中含 `已终止` 任务的行不可派发，留到第 5 步报告）；
        - 若该行 `隔离`=`main`，当前没有其它 `隔离`=`main` 的 `修复中` 行。

   3.2. **占槽与建环境**：先把该行状态改为 `修复中` 并同步；若该行 `隔离`=`worktree`，按「建立 worktree」执行。

   3.3. **渲染与启动**：按该行 `类型` 选用对应派发模板（`编排` / `循环` / `并列`），把模板中的 `${任务名}` 换成该行任务名、`${范围}` 换成该行范围原文、`${执行目录}` 换成该行执行目录；仅 `隔离`=`worktree` 的 `编排` 项保留「编排派发模板」第 6 条，其它情况删去第 6 条。用「会话启动」中的方法启动新 session（必须执行 `bash /Users/draco/Work/fluxionlab/headless/main/prompt/skill/new_antigravity_session.sh -w "${执行目录}" --model gemini-4-neon-high --stdin <<'PROMPT_EOF'` 原样传入填好的多行模板，严禁用当前会话的 `invoke_subagent` 代替独立顶层会话）。

4. 如果完成第 2、3 步后，表中已经没有 `未修复` 也没有 `修复中` 的行：将本文开头 `status` 改为 `已完成`，同步。

5. 结束前报告：本轮改动的行、启动的 session、因依赖未满足（含依赖 `已终止`）或收尾不成立而未处理的行。本轮没有任何改动时只报告一句。

## 建立 worktree

在主仓库根执行；`git status --porcelain` 非空时先 `git add -A && git commit -m "queue: 派发前提交" && git push origin main`。

```bash
git worktree add -b ${任务名} /Users/draco/Work/fluxionlab/headless/${任务名} main
bash /Users/draco/Work/fluxionlab/headless/${任务名}/scripts/ensure-deps.sh /Users/draco/Work/fluxionlab/headless/${任务名}
```

## 收尾 worktree

在主仓库根执行。成立条件：`git fetch origin && git merge-base --is-ancestor ${任务名} origin/main` 退出 0（任务的分支已合入 `main`）。成立时（远端分支已不存在时跳过最后一条）：

```bash
git worktree remove /Users/draco/Work/fluxionlab/headless/${任务名}
git branch -d ${任务名}
git push origin --delete ${任务名}
```

不成立时不执行任何删除，该行保持 `修复中`。

## 编排派发模板

```
生成主从编排任务并执行：
使用全局 skill orchestrated-task（阅读 `/Users/draco/.agents/skills/orchestrated-task/SKILL.md`）生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}（含队列文档中的「各项共同约定」），以其中描述的事项为任务需求。

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md`（请从该绝对路径或当次检出的 `docs/headless/headless.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/headless/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/headless/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/headless/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh` 通过后先 `git push -u origin ${任务名}`，再执行 `gh pr create --base main --head ${任务名} --fill`，轮询确认检查已注册（`until gh pr checks ${任务名} >/dev/null 2>&1; do sleep 3; done`）后执行 `gh pr checks ${任务名} --watch` 全绿后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch` 以免 worktree 内切回 `main` 报错）；验收者在 `origin/main` 的干净克隆上（`DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`）核验该里程碑。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认工作区 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时，再把终态记录提交合入 `main`：`git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（被拒则重试一次）；若终态为 `停止尝试`、`不可实现` 或 `协议失败`，只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/delta` 为指向只读上游的符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）；全部测试均为纯内存计算，支持多 worktree 并行运行 `bash scripts/ci.sh`。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/headless/main/prompt/skill/new-antigravity-session.md` 的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md`。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
```

## 队列

来源：依据更新后的权威画像 [`docs/agent-project-profile.md`](../agent-project-profile.md)、跨仓接缝规范 [`docs/l2-architecture-and-seam-contract.md`](../l2-architecture-and-seam-contract.md) 与只读上游 `@delta`（`.deps/delta/src/**/pkg.generated.mbti`），并参考同级只读已落地实现 `/Users/draco/Work/fluxionlab/prism/main/src/{virtual,editor,widgets,focus}/` 与 `/Users/draco/Work/fluxionlab/basis/main/src/app/`，在 MoonBit 1.0 下构建精简、正交、零平台 FFI 的 L2 纯算法与增量状态结构工具箱 `fluxionlab/headless`。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | headless-fenwick-and-span | 无 | worktree | 阅读本文 Q-01 正文 |
| Q-02 | P0 | 已修复 | 编排 | headless-keyed-reconcile | 无 | worktree | 阅读本文 Q-02 正文 |
| Q-03 | P1 | 已修复 | 编排 | headless-utf16-and-undo | 无 | worktree | 阅读本文 Q-03 正文 |
| Q-04 | P1 | 已修复 | 编排 | headless-overlay-geom | 无 | worktree | 阅读本文 Q-04 正文 |
| Q-05 | P2 | 已修复 | 编排 | headless-facade-and-acceptance | Q-01, Q-02, Q-03, Q-04 | main | 阅读本文 Q-05 正文 |
| Q-06 | P1 | 已修复 | 编排 | headless-v1-hardening | Q-05 | worktree | 阅读本文 Q-06 正文 |

### 各项共同约定

- **环境与门禁**：
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:/Users/draco/.nvm/versions/node/v26.13.0/bin:$PATH"`。
  - `.deps/delta`（及同级只读参考目录 `/Users/draco/Work/fluxionlab/prism/main`、`/Users/draco/Work/fluxionlab/basis/main`）严格只读，严禁修改本仓库外任何文件；更新接口统一运行 `bash scripts/update-mbti.sh`。
  - 每步检查点与每个里程碑均须通过 `bash scripts/ci.sh`（`native`、`js`、`wasm-gc` 三后端 `--deny-warn` 全绿）。
  - **强隔离单向包边界**：`Q-01`–`Q-04` 各自只允许新建和修改本项指定的 `src/<subpkg>/` 与 `docs/<任务名>/`，**严禁修改 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md` 或其它子包**，保障 3 路 worktree 并行合入 `main` 零冲突。
- **准入分类与价值判断（无人值守必填项）**：
  - **准入分类**：全部为 **A 类**（100% 由三后端确定性单测、复杂度计数断言、Perceus 作用域销毁归零诊断及 `bash scripts/ci.sh` 客观判定）。
  - **残余容忍**：`0`（`NaN`/溢出污染、重复 key 漏拦、同批删插误杀存活 `OwnerScope`、Perceus 闭包滞留、退化为 `O(N)` 扫描或编译警告容忍度均为 `0`）。
  - **抽样策略**：三后端 100% 全量执行；边界与随机交错序列固定确定性种子回放。
  - **付费验证上限**：`0 美元`。
  - **范围判定与降级分支**：严格遵守各子包目录边界；算法复杂度与作用域零泄漏无降级分支。

### Q-01 正文

**目标**：在 `src/fenwick/`（`fluxionlab/headless/fenwick`）实现跨端虚拟滚动通用的一维可变尺寸前缀索引与视觉滚动锚点算术：
1. `FenwickHeights`：`O(log N)` 单项尺寸更新（`set_size`）、`O(log N)` 前缀偏移查询（`offset_of`）与总尺寸（`total_size`）、`O(log N)` 树上二分下界定位（`index_at_offset`）与带上下预取（`overscan`）的可见窗口切片计算（`visible_range`）、支持区间批量增删（`splice`）与 `ReorderInfo` 合法性校验辅助函数 `validate_reorder_info`；对负值、`NaN`、`±Infinity` 入参做确定性净化。
2. `SpanMaxTree`：基于迭代式二叉线段树的 `O(log N)` 动态最大跨度追踪器（单点更新、批量重置/增删、全局最大宽度查询），供虚拟列表在超宽行滚出视口时依然 `O(1)` 维持精确横向滚动条总宽度。
3. 视觉滚动锚点补偿纯函数 `compute_anchor_scroll_adjustment`：当锚定索引上方发生插入、删除或实测行高跳变时，精确给出维持视口内锚定行屏幕相对位置不变的新 `scroll_offset`（含边界 `[0.0, max_scroll]` 钳制）。

**边界**：只新建与修改 `src/fenwick/` 及 `docs/headless-fenwick-and-span/`；严禁修改 `src/moon.pkg` 或其它子包。
**验收约束**：`bash scripts/ci.sh` 三后端零警告全绿；单测覆盖 `100,000` 行规模下随机单点变高与 `index_at_offset` 访问计数 `O(log N)` 实测断言（与朴素前缀和逐项对照 100% 一致）、`1e7 px` 大坐标精度稳定、`SpanMaxTree` 最大值增删回退、头插/变高视觉锚点零跳变及 `NaN`/`±Infinity` 免疫；通过 `PR+CI` 合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-02 正文

**目标**：在 `src/reconcile/`（`fluxionlab/headless/reconcile`，仅依赖 `fluxionlab/delta`）实现键控 `RxList` 批处理作用域对账器与非递归层级树增量拍平投影：
1. `KeyedReconciler[T, K : Hash + Eq]`：订阅源 `RxList[T]` 的 `ListPatch` 批次，使用 `rt.try_create_child_scope(owner=parent_scope)` 为每个唯一业务 key 维护独立 `@delta.OwnerScope` 与挂载句柄；强制拦截重复业务 key（返回明确诊断/错误回调而不破坏既有映射）；核心实现**同批次延迟销毁（Batch-End Deferred Disposal）**——在同一批次内表现为「先 `Splice` 删除某 key 再重新插入同一 key」或 `Reorder` / `SetAt` 同 key 更新时，**100% 保活既有子 `OwnerScope` 与挂载实例**，仅在批次结束确认真正移除的 key 上执行一次 `scope.dispose()`；暴露 `RetainedDiagnostics::is_clean()`。
2. `TreeProjection[T, K : Hash + Eq]`：输入根集合/树节点访问器与响应式展开键状态，采用**显式栈非递归迭代算法**（彻底免疫万层深树爆栈）将可见树节点拍平投影到目标 `@delta.RxList[FlattenedTreeNode[T, K]]`；单个父节点展开或折叠时仅对受影响可见子区间发出精确局部 `Splice`（`O(|Δ_visible|)`，存活兄弟零 `SetAt` 重建），折叠或销毁时确定性释放关联订阅，零泄漏。

**边界**：只新建与修改 `src/reconcile/` 及 `docs/headless-keyed-reconcile/`；严禁修改 `src/moon.pkg` 或其它子包。
**验收约束**：`bash scripts/ci.sh` 三后端零警告全绿；单测覆盖 5 种 `ListPatch` 及同批删插保活 `OwnerScope` 地址/ID 不变、重复 key 拦截、父作用域处于 `DISPOSING` 期间拒绝晚到回调分配、`5,000` 节点深层树局部折叠/展开仅发出局部 `Splice` 且存活节点零重建，以及销毁后 `reconciler.diagnostics().is_clean() && rt.diagnostics().is_clean()`；通过 `PR+CI` 合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-03 正文

**目标**：在 `src/utf16/` 与 `src/undo/` 建成跨端文本簇边界代数与防 Perceus RC 闭包泄漏的合并撤销/重做引擎：
1. `src/utf16/`（零外部包依赖）：实现 MoonBit `String` UTF-16 代码单元合法光标钳制与对齐（绝不落入高/低代理项中间或劈裂 `\r\n`）、前移/后移单个代码点与**扩展字素簇（Extended Grapheme Cluster：覆盖代理对 Emoji、`U+200D` ZWJ 序列、肤色修饰符、组合变音符与区域指示符国旗对）**步进、中日韩（CJK 表意文字块）/ASCII 标识符/空白/标点词边界左右跳转（`prev_word_offset` / `next_word_offset`）、行首/行尾扫描，以及防 `Int32` 加法溢出的 `saturating_range_end`。
2. `src/undo/`（仅依赖 `fluxionlab/delta`）：实现泛型有界合并历史栈 `UndoStack[Entry]`，支持 `push`（支持按自定义合并谓词/时间窗口将连续打字或连续拖拽合并为单条历史记录，新写入自动截断 `redo` 分支并按 `max_entries` 淘汰最旧记录）、`undo` / `redo`（内置回放期间防重入保护锁 `is_replaying()`）、`break_coalescing()`、`clear()`，以及**强制 `@delta.OwnerScope` 生命周期挂靠**——当所属 `OwnerScope` 销毁时自动清空 `undo`/`redo` 数组内驻留的全部条目与闭包引用，暴露 `UndoDiagnostics::is_clean()`。

**边界**：只新建与修改 `src/utf16/`、`src/undo/` 及 `docs/headless-utf16-and-undo/`；严禁修改 `src/moon.pkg` 或其它子包。
**验收约束**：`bash scripts/ci.sh` 三后端零警告全绿；单测完整覆盖含代理对、ZWJ 家庭 Emoji `👨‍👩‍👧‍👦`、组合重音字符、`CRLF` 与中英混排字符串的左右字素簇/词跳转往返对称性、`Int32` 极值区间不溢出、`UndoStack` 连续编辑合并、容量上限淘汰、回放期重入拦截，以及**条目闭包捕获外部计数模拟引用环时 `OwnerScope::dispose()` 自动清空栈释放全部闭包**；通过 `PR+CI` 合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-04 正文

**目标**：在 `src/overlay/`（零外部包依赖，纯 `Double` 几何值结构）实现跨 Web/Desktop/Mobile 通用的 12 方位锚定浮层视口翻转与安全钳制几何算法：
- 定义无 `NaN` 污染的轻量值类型 `OverlayRect`、`OverlaySize`、`OverlayEdges`、12 方位枚举 `OverlayPlacement`（`Top`/`Bottom`/`Left`/`Right` × `Start`/`Center`/`End`）、`FlipAxisPolicy` 与输出 `OverlayLayoutResult`（最终采纳方位 `resolved_placement`、浮层左上角坐标与钳制后可用最大宽高、是否发生主轴/交叉轴翻转、以及指向锚点中心的指示箭头局部坐标 `arrow_offset`）。
- 完整处理：主轴空间不足时自动翻转至对侧（若对侧亦不足则选取可用空间更大的一侧并给出 `max_size` 供浮层内部滚动）、交叉轴对齐与安全边距（`viewport_padding`）钳制、**多显示器负坐标视口（如副屏 `viewport.x = -1920.0, viewport.y = -1080.0`）精确钳制不误拉回 `(0.0, 0.0)`**，以及非有限/负尺寸入参防御。

**边界**：只新建与修改 `src/overlay/` 及 `docs/headless-overlay-geom/`；严禁修改 `src/moon.pkg` 或其它子包。
**验收约束**：`bash scripts/ci.sh` 三后端零警告全绿；单测覆盖全部 12 方位四角碰撞翻转、两侧均放不下时的最大空间择优、负坐标副屏视口钳制、箭头坐标始终落在浮层与锚点重叠投影区间内，以及 `NaN`/`±Infinity` 防御；通过 `PR+CI` 合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-05 正文

**目标**：在根包 `src/`（`fluxionlab/headless`）构建干净正交的统一同构门面（Facade），编写三后端可执行的 `README.mbt.md` 实战组合示例与跨模块集成/长稳零泄漏回归，完成全仓验收收口。

**边界**：更新 `src/moon.pkg`、`src/headless.mbt`、`src/headless_test.mbt`、`README.mbt.md` 与 `docs/agent-project-profile.md`（同步落地状态）。
**验收约束**：
1. 根包 `fluxionlab/headless` 通过 `pub using` / 门面构造函数清晰重导出 `fenwick`、`reconcile`、`utf16`、`undo`、`overlay` 五大子包核心公开类型。
2. 编写跨子包综合场景回归测试（`100,000` 项键控虚拟列表 + 可折叠树拍平 + UTF-16 编辑撤销栈 + 右键浮层翻转定位联合演练），连续挂载/操作/销毁 200 轮断言各层 `is_clean()` 与 `@delta.Runtime::diagnostics().is_clean()` 100% 归零。
3. 本机 `bash scripts/ci.sh` 与独立干净克隆复验全绿，推送 `origin main` 并按当前 `HEAD_SHA` 轮询 `RUN_ID` 执行 `gh run watch "$RUN_ID" --exit-status` 确认 GitHub Actions `ubuntu-latest` 与 `macos-latest` 全绿。
**价值判断**：遵循「各项共同约定」。

### Q-06 正文

**目标**：一次性闭合 `fluxionlab/headless` 完工后独立对抗性代码审计检出的全部生命周期边界、复杂度与一致性打磨项（`P1-1`、`P1-3`、`P2-1`、`P2-2`、`P2-3`、`P2-5`），升级对接 `@delta` 最新主干（`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`）的 `ScopedAction` / `ScopedCell` 严格 `DISPOSING` 作用域活性原语。

**边界**：更新 `.github/workflows/ci.yml`、`moon.mod`、`src/fenwick/`、`src/reconcile/`、`src/undo/`、`src/utf16/`、`src/`（仅当门面或集成测试需要时）及 `docs/headless-v1-hardening/`（注：本机在并行的 `basis` 任务未结束前，本 worktree 与干净克隆复验统一使用 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta-scoped-rc bash scripts/ensure-deps.sh` 绑定只读 `@delta` `7a803b7`）。
- 具体实现：
  1. **闭合 `[P2-5]` 上游 `@delta` CI 版本升级与模块元数据清理**：
     - 将 `.github/workflows/ci.yml` 中 `fluxionlab/delta` 的默认 `ref` 从 `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03` 更新为 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`。
     - 更新 `moon.mod` 的 `description`，移除已不再属于项目范围的 `TableModel`/`FormModel` 字样，准确描述 `fenwick`、`reconcile`、`utf16`、`undo`、`overlay` 五大纯算法与增量状态结构包。
  2. **闭合 `[P1-1]` 兄弟作用域 `SCOPE_FLAG_DISPOSING` 拆卸窗口期的命令式调用 `O(1)` 拦截**：
     - 在 `src/undo/undo_stack.mbt`（`UndoStack`）、`src/reconcile/keyed_reconciler.mbt`（`KeyedReconciler`）与 `src/reconcile/tree_projection.mbt`（`TreeProjection`）内部绑定 `@delta.ScopedAction`（或 `@delta.ScopedCell`）活性哨兵，使所有公开命令式写入/回放/变更方法（含 `UndoStack::push/undo/redo/break_coalescing`、`TreeProjection::expand/collapse/toggle/set_expanded/update_data/insert_subtree/remove_subtree` 等）通过 `is_alive()` 在 `O(1)` 识别并拒绝祖父作用域销毁预标记阶段（`SCOPE_FLAG_DISPOSING`）来自兄弟 `on_cleanup` 钩子的晚到调用（不产生幽灵写入或副作用）。
     - 为 `UndoStack`、`KeyedReconciler`、`TreeProjection` 分别补充「父作用域 `dispose()` 期间由后注册兄弟子作用域 `on_cleanup` 跨兄弟发起命令式调用被严格拒绝且最终 `is_clean()` 100% 为真」的回归测试。
  3. **闭合 `[P1-3]` `TreeProjection::visible_index_of` 与多节点批量展开/折叠索引定位加速**：
     - 在 `src/reconcile/tree_projection.mbt` 中维护与 `visible_keys` 同步的可见索引缓存（支持按局部 `Splice` 起始位置记录 `dirty_index_from` 惰性后缀重标或局部同步），使无拓扑变动下的连续 `visible_index_of(k)` 查询严格 `O(1)`，并消除同批次 `M` 个节点切换展开态（`apply_expanded_patches`）时的冗余全表扫描（如按位置单趟处理或复用缓存索引）；补充大规模展开树连续查询与多节点同批切换回归测试。
  4. **闭合 `[P2-1]` 与 `[P2-3]` 极值与退化重排校验一致性**：
     - 修复 `src/fenwick/fenwick.mbt` 中 `FenwickHeights::visible_range(+Infinity, viewport_size)` 将 `+Infinity` 误重置为 `0.0`（返回列表头部窗口）的不对称问题，使其与 `index_at_offset(+Infinity)` 及 `clamp_scroll_offset(+Infinity)` 一致地钳制至列表末尾有效最大滚动偏移（`-Infinity` 与 `NaN` 仍钳制为 `0.0`）。
     - 对齐 `src/fenwick/fenwick.mbt` 与 `src/reconcile/reorder.mbt` 中 `validate_reorder_info` 在空移动越界退化输入（如长度为 `3` 时 `ReorderInfo::from_swap(99, 99, 1)`）上的校验语义，对越界起始索引统一返回 `Err(...)` 并补齐双包对照单测。
  5. **闭合 `[P2-2]` `src/utf16` UAX #29 边界文档精确化**：
     - 在 `src/utf16/grapheme.mbt` 的 `is_grapheme_boundary` 及相关公开函数文档注释中准确说明已实现的 UAX #29 规则覆盖面（代理对、`CRLF`、韩文音节、组合变音符、Emoji ZWJ、肤色修饰符、VS16、键帽与国旗区域指示符配对），并注明不含婆罗米系间距标记 `GB9a`/`GB9b` 与辅音连字 `GB9c` 数据表。

**验收约束**：
1. 本机 `bash scripts/update-mbti.sh` 零未提交漂移、`bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端零警告全绿（含既有 200 轮十万行联合压测与新增回归单测）。
2. 通过 `PR+CI`（`ubuntu-latest` 与 `macos-latest` 全绿）合入 `main`，验收者在 `origin/main` 干净克隆上（`DELTA_DIR=/Users/draco/Work/fluxionlab/delta-scoped-rc bash scripts/ensure-deps.sh && bash scripts/ci.sh`）独立复验全绿。
**价值判断**：遵循「各项共同约定」。
