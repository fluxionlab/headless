# 任务

status: 已完成

会话后端：Antigravity（独立顶层会话；编排任务内部子角色使用 Antigravity 原生 `invoke_subagent` 隔离执行）
会话启动：`/Users/draco/Work/fluxionlab/headless/main/prompt/skill/new-antigravity-session.md`（派发多行模板时必须经 `--stdin <<'PROMPT_EOF'` 传入 `bash /Users/draco/Work/fluxionlab/headless/main/prompt/skill/new_antigravity_session.sh -w <执行目录> --model gemini-4-neon-high --stdin <<'PROMPT_EOF'`，严禁将含反引号的多行模板置于双引号参数内）
会话启动参数：`-w /Users/draco/Work/fluxionlab/headless/main --model gemini-4-neon-high`
主仓库根：`/Users/draco/Work/fluxionlab/headless/main`（检出主分支 `main`，远端 `origin`）
hub：`/Users/draco/Work/fluxionlab/headless`（隔离 worktree 建在 `<hub>/<任务名>`）
并发上限：2（同时处于`修复中`的行数上限）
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

   3.3. **渲染与启动**：按该行 `类型` 选用对应派发模板（`编排` / `循环` / `并列`），把模板中的 `${任务名}` 换成该行任务名、`${范围}` 换成该行范围原文、`${执行目录}` 换成该行执行目录；仅 `隔离`=`worktree` 的 `编排` 项保留「编排派发模板」第 6 条，其它情况删去第 6 条。用「会话启动」中的方法启动新 session，启动参数取「会话启动参数」并把其中的 `-w` 目录改为 `${执行目录}`，prompt 为填好的模板。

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
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`（请从该绝对路径或当次检出的 `docs/headless-v2/headless-v2.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/headless/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/headless/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/headless/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），`bash scripts/ci.sh` 通过后先 `git push -u origin ${任务名}`，创建 PR（`gh pr create --base main --head ${任务名} --fill`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`）后执行 `gh pr checks ${任务名} --watch` 全绿后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch`）；验收者在 `origin/main` 的干净克隆上（`DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`）核验该里程碑。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认工作区 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若因并行任务刚刚推送导致 push 被拒，重新执行 `git fetch origin && git merge --no-edit origin/main` 后重试 `git push origin HEAD:main` 直至成功）；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/delta` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/headless/main/prompt/skill/new-antigravity-session.md` 的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/headless/main/docs/headless-v2/headless-v2.md`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
```

## 队列

来源：依据 [`docs/agent-project-profile.md`](../agent-project-profile.md) 与六仓穿透审计报告（只读对照 `/Users/draco/Work/fluxionlab/prism/main/src/{virtual,editor,widgets}/` 与 `/Users/draco/Work/fluxionlab/basis/main/src/ui/virtual_list.mbt`），修复 `fluxionlab/headless` 中 `KeyedReconciler` 拒批后缺少上游游标镜像导致的失步误删 `P0`、`UndoStack`/`TreeProjection` 重入保护漏洞，并一次性补齐 L3 `prism` 与 `basis` 无损切换至 `@headless` 所需的全部 4 项行为兼容与性能扩展（`SpanMaxTree::query_max`、浮层视口平移策略、`slice_utf16` 扩展字素簇对齐及编辑器辅助算子、十万行零逐行作用域的轻量树键投影）。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | reconcile-cursor-and-tree-keys | 无 | worktree | 阅读本文 Q-01 正文 |
| Q-02 | P1 | 已修复 | 编排 | fenwick-utf16-undo-overlay-parity | 无 | worktree | 阅读本文 Q-02 正文 |
| Q-03 | P2 | 已修复 | 编排 | headless-v2-facade-and-ci | Q-01, Q-02 | main | 阅读本文 Q-03 正文 |

### 各项共同约定

- **环境与门禁**：
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:/Users/draco/.nvm/versions/node/v26.13.0/bin:$PATH"`。
  - `.deps/delta` 及同级只读参考目录 `/Users/draco/Work/fluxionlab/prism/main`、`/Users/draco/Work/fluxionlab/basis/main` 严格只读，严禁修改本仓外任何文件；更新接口统一运行 `bash scripts/update-mbti.sh`。
  - 每步检查点与每个里程碑均须通过 `bash scripts/ci.sh`（`native`、`js`、`wasm-gc` 三后端 `--deny-warn` 全绿，全仓零 `extern` FFI）。
  - **零冲突文件边界**：并行运行的 `Q-01`（仅改 `src/reconcile/`）与 `Q-02`（改 `src/fenwick/`、`src/utf16/`、`src/undo/`、`src/overlay/`，且因 `src/headless.mbt` 既有 `pub using @overlay { compute_overlay_layout, compute_overlay_layout_for_point }` 展开了函数签名，**仅允许 `Q-02` 一方**同步提交 `bash scripts/update-mbti.sh` 自动更新的 `src/pkg.generated.mbti`，`Q-01` 严禁触碰 `src/pkg.generated.mbti`）**严禁修改 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、`scripts/` 或对方子包**；顶层门面新增重导出、文档与脚本统一在 `Q-03` 收口。
- **准入分类与价值判断（无人值守必填项）**：
  - **准入分类**：全部为 **A 类**（完全由三后端确定性单测、100,000 节点规模作用域计数断言、重入对抗测试与双平台 GitHub Actions CI 客观判定）。
  - **残余容忍**：`0`（拒批后修复补丁误删存活项、`coalesce` 重入漏调 `on_release`、`slice_utf16` 切裂扩展字素簇、浮层主轴无故压扁为 `0`、编译警告或 CI 失败容忍度均为 `0`）。
  - **抽样策略**：三后端 100% 全量执行。
  - **付费验证上限**：`0 美元`。
  - **范围判定与降级分支**：严格遵守并行子包目录边界；既有测试与兼容行为无降级分支。

### Q-01 正文

**目标**：在 `src/reconcile/` 彻底修复 `KeyedReconciler` 拒批失步 `P0`、`TreeProjection` 批内自发补丁过滤漏洞，并补齐面向十万节点虚拟树的轻量键投影器：
1. **修复 `KeyedReconciler` 上游游标镜像与拒批自愈（关闭 `[Headless-P0-1]`）**：
   - 只读参考 `/Users/draco/Work/fluxionlab/basis/main/src/ui/virtual_list.mbt`（`cursor` 与 `accepted` 双序列分离思想）：当 `KeyedReconciler` 绑定 `source : @delta.RxList[T]`（以及手动传入补丁流）时，在 `accepted`（已接受挂载的唯一 key 条目与 `OwnerScope`）之外独立维护跟踪上游合法位置变换的生产者镜像 `cursor`。
   - 当某批补丁因 `DuplicateKey` 被拒绝时，`accepted` 保持上一合法快照且存活 `OwnerScope` 零误杀，同时 `cursor` 准确记录上游 `source` 的真实下标布局；一旦后续补丁消除了 `cursor` 中的重复键（例如头插重复键被拒后紧接着 `source.splice(1, 1)` 删掉旧重复项，或尾插重复键后 `source.pop()`），对账器能够将修复后的唯一键状态平滑推进至 `accepted`（保留未删除键的既有 `OwnerScope`、挂载新键、卸载真正被删的键），绝不发生将 `Splice(1, 1)` 误施加在旧 `accepted` 上静默误杀无辜存活项或报伪越界 `InvalidPatch` 的事故！
2. **修复 `TreeProjection` 自发 `expanded_set` 补丁在 `rt.batch` 与异步 `Scheduler` 下的过滤失效（关闭 `[Headless-P1-7]`）**：
   - 消除在 `self.rt.batch(...)` 内部把 `self.syncing_expanded_set` 提前置回 `false`（早于 `PatchChannel` 批末或 `QueueScheduler` 刷新）的缺陷：改为在自发调用 `expanded_set.add/delete` 时按忽略计数或发射期标记精确剔除自产 `SetPatch`，确保无论是同步刷新还是 `QueueScheduler` 延迟刷新，程序化 `set_expanded`/`insert_subtree`/`remove_subtree` 都不会触发冗余重跑或残留脏自产补丁，同时外部直接修改 `expanded_set` 仍 100% 正常响应。
3. **新增零逐行作用域开销的轻量树键投影器 `TreeKeyProjection[T, K]`（关闭 `[Seam-P1-2d]`）**：
   - 只读参考 `/Users/draco/Work/fluxionlab/prism/main/src/virtual/virtual_tree.mbt`：提供只向目标 `@delta.RxList[K]` 输出可见展开节点键序列 `K`、并支持 `O(1)` 查询任意节点 `depth(k)`、`has_children(k)`、`is_expanded(k)`、`parent_key(k)`、`data(k)`、`visible_index_of(k)` 的轻量投影结构（自身仅绑定 1 个归属 `OwnerScope` / `ScopedAction` 哨兵用于生命周期清理，不为屏幕外的每一行可见节点创建子 `OwnerScope` 和 3 个 `Atom`），使 `100,000` 节点树执行 `expand_all()` 时子作用域增量为 `0`（仅由下游视口虚拟列表为可见 ~20 行按需建作用域），同时完整保留既有 `TreeProjection` API 兼容不变。

**边界**：**只允许新建与修改 `src/reconcile/` 及 `docs/reconcile-cursor-and-tree-keys/`**；严禁修改 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md` 或其它子包。
**验收约束**：`bash scripts/ci.sh` 三后端零警告全绿；单测覆盖头插重复键后删旧项、尾插重复键后 `pop`、连续多批非法→合法修复下 `OwnerScope` 零误杀且与 `source` 100% 对齐、`QueueScheduler` 下 `TreeProjection` 零冗余重入，以及 `100,000` 节点 `TreeKeyProjection::expand_all()` 显式栈无递归且新增子 `OwnerScope` 数为 `0`；通过 `PR+CI` 合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-02 正文

**目标**：在与 `Q-01` 完全隔离的四个算法子包（`src/fenwick/`、`src/undo/`、`src/overlay/`、`src/utf16/`）中修复重入与数值边界缺陷，并补齐 `prism` 与 `basis` 迁移所需的全部行为与接口：
1. **`src/fenwick/`（关闭 `[Seam-P1-2b]` & `[P2-5]`）**：
   - 为 `SpanMaxTree` 新增 `pub fn SpanMaxTree::query_max(self : SpanMaxTree, start : Int, end : Int) -> Double`：基于现有迭代式满二叉线段树以严格 `O(log N)` 查询半开区间 `[start, end)`（自动钳制到 `[0, len]`，空区间返回 `0.0`）的最大跨度，满足 `basis` 虚拟列表屏外上下占位块宽度计算需求。
   - 在 `FenwickHeights::set_size` 中防御 IEEE-754 灾难性抵消（如 `1.0e18 -> 10.0` 导致父节点残差归零）与超有限大数累加溢出为 `+Infinity`（当检测到 `old > next * 1.0e12` 或树节点出现 `!is_finite()` 时自动回退执行一次干净 `rebuild()`，常规尺寸更新保持零额外开销的 `O(log N)`）。
2. **`src/undo/`（关闭 `[Headless-P1-6]` & `[P2-1]`）**：
   - 为 `UndoStack::push` 调用用户 `coalesce`（`merge(top.entry, entry)`）期间加上与 `undo`/`redo` 一致的重入互斥锁（`defer` 释放），严禁在 `merge` 回调内重入修改栈状态，彻底杜绝覆盖存活条目漏调 `on_release` 或复活已释放条目的隐患。
   - 统一 `can_undo()`、`can_redo()`、`peek_undo()`、`peek_redo()`、`undo_len()` 与 `redo_len()` 使用 `self.is_active()`（同时检查 `!self.disposed && liveness.is_alive()`），确保祖先作用域处于 `SCOPE_FLAG_DISPOSING` 拆卸窗口期时读查询与 `is_alive()`/`undo()` 契约 100% 一致。
3. **`src/overlay/`（关闭 `[Seam-P1-2a]`）**：
   - 只读对照 `/Users/draco/Work/fluxionlab/prism/main/src/widgets/overlay.mbt`：修复 `compute_overlay_layout` 在主轴单侧剩余空间 `avail_chosen < requested_size` 时直接把 `rect` 宽高压扁（甚至在 `FlipAxisPolicy::None` 贴底时压成 `0.0`）的问题。新增可选主轴适配策略 `pub(all) enum MainAxisFitPolicy { Shift; ShrinkToAvailable }`（默认 `Shift`：当请求尺寸不大于安全视口总长时保留完整请求尺寸并将坐标平移钳制在安全视口 `[safe_min, safe_max - size]` 内，同时 `max_size` 字段仍如实报告所选单侧可用空间供可滚动下拉框按需参考；显式传 `ShrinkToAvailable` 时裁剪到单侧 `avail_chosen`）。
4. **`src/utf16/`（关闭 `[Seam-P1-2c]` & `[P2-6]`）**：
   - 只读对照 `/Users/draco/Work/fluxionlab/prism/main/src/editor/utf16.mbt`：
     - 将 `slice_utf16` 的起止边界对齐升级为扩展字素簇边界（`snap_grapheme_down` / `snap_grapheme_up`），确保绝不切碎组合变音符、国旗区域指示符、肤色修饰符与 ZWJ 家庭 Emoji（另提供 `slice_utf16_codepoints` 供确需仅按代理对/`CRLF` 切片的场景使用）。
     - 在字素簇分类与断界中补齐 UAX #29 `GB9a`（`SpacingMark`）与 `GB9b`（`Prepend`），并将 `grapheme_count` / 正向逐簇扫描在连续国旗区域指示符序列上的复杂度优化至严格线性 `O(N)`（消除每步回退扫描至串首的 `O(N^2)` 退化）。
     - 补齐 `prism` 编辑器所需的纯 UTF-16 算子：`replace_utf16_range`、`sanitize_single_line`、`cluster_column_on_line`、`offset_at_cluster_column` 与 `word_range_at`。

**边界**：**只允许新建与修改 `src/fenwick/`、`src/undo/`、`src/overlay/`、`src/utf16/`、因 `@overlay.compute_overlay_layout*` 可选参数签名扩展由 `bash scripts/update-mbti.sh` 自动同步的 `src/pkg.generated.mbti`，以及 `docs/fenwick-utf16-undo-overlay-parity/`**；严禁修改 `src/reconcile/`、`src/moon.pkg`、`src/headless.mbt` 或 `README.mbt.md`。
**验收约束**：`bash scripts/ci.sh` 三后端零警告全绿；单测覆盖 `SpanMaxTree::query_max` 随机区间与朴素扫描 100% 对账、`1e18 -> 10` 与 `1e308` 极端尺寸回落精度零中毒、`UndoStack::push` `coalesce` 重入拦截与 `on_release` 计数精确、`DISPOSING` 窗口 `can_undo`/`peek_undo` 返回 `false`/`None`、浮层贴边 `Shift` 保留完整尺寸 vs `ShrinkToAvailable` 裁剪、`slice_utf16` 保护国旗/ZWJ Emoji、2,000 个连续国旗 Emoji `grapheme_count` 线性耗时及新增编辑器算子全覆盖；通过 `PR+CI` 合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-03 正文

**目标**：在 `main` 上汇总重导出 `Q-01` 与 `Q-02` 的全部新增类型与函数至根门面 `fluxionlab/headless`（`src/headless.mbt` / `src/pkg.generated.mbti`），消除内部重复并加固脚本与联合集成验收：
1. 在 `src/headless.mbt` 完整重导出 `TreeKeyProjection`、`SpanMaxTree::query_max`（确认顶层类型方法直接可用）、`MainAxisFitPolicy`、`slice_utf16_codepoints`、`replace_utf16_range`、`sanitize_single_line`、`cluster_column_on_line`、`offset_at_cluster_column`、`word_range_at` 等全部符号（并提供 `FenwickSizes` 类型别名指向 `FenwickHeights` 消除轴向命名不对称；根门面 `validate_reorder_info` 统一指向高性能无 `Map` 分配版本且保持 45 组退化用例行为一致）。
2. 升级 `scripts/ensure-deps.sh` 自动自愈指向 `*/_build/*` 的陈旧 `.deps/delta` 软链，并在 `scripts/ci.sh` 增加 `src/README.mbt.md` 一致性显式检查。
3. 更新 `README.mbt.md`（同步 `src/README.mbt.md`）代码示例与跨端集成压测（验证 `TreeKeyProjection` 100k 节点 + `SpanMaxTree::query_max` 上下占位区间 + `KeyedReconciler` 视口窗口对账联合运行零泄漏）。

**边界**：修改 `src/moon.pkg`、`src/headless.mbt`、`src/` 顶层测试、`README.mbt.md`、`scripts/ensure-deps.sh`、`scripts/ci.sh` 及 `docs/headless-v2-facade-and-ci/`。
**验收约束**：`bash scripts/ci.sh` 三后端零警告全绿；推送 `origin main` 后 GitHub Actions `ubuntu-latest` 与 `macos-latest` 全绿。
**价值判断**：遵循「各项共同约定」。
