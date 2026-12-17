# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-03 | 混合批逆序子序列过滤存在确定性永久失步反例，导致核心目标 2 / REQ-02 不可达且若被 M-03 TreeKeyProjection 复用将造成跨里程碑返工。反例（QueueScheduler 或外层 rt.batch 下，初始 a 折叠、ext_set={}）：1) proj.expand(a) -> proj.a=true, ext_set={a}, patches=[Add(a)], self_emitted=[SelfAdd(a)]；2) 外部 ext_set.delete(a) -> ext_set={}, patches=[Add(a), Delete(a)]；3) proj.collapse(a) -> proj.a=false，因 ext_set.peek_has(a)==false 无发射，self_emitted 仍为 [SelfAdd(a)]；4) 外部 ext_set.add(a) -> ext_set={a}, patches=[Add(a), Delete(a), Add(a)]；5) flush 时按 D-03 逆序贪心匹配会将 expected[0]=SelfAdd(a) 误配到步骤 4 外部产生的 patches[2]=Add(a) 并将 a 记入 seen_later_self，把 patches[1]/patches[0] 一并剔除得空数组，跳过 apply_expanded_patches，最终 proj.is_expanded(a)==false 与 ext_set.peek_has(a)==true 永久失步（步骤 3 换成手工 apply_expanded_patches([Delete(a)]) 同理）。 | closed | d1: 已修订 D-03 与 R-03：放弃混合批逆序贪心匹配，改为精确计数快路径 + 混合批按发射时序折叠净目标态并与 self.nodes 差集比较（且 SelfReplace 按无序集合相等比对），消除 B-01 反例失步 |
| N-01 | d0 | note | D-01 | 实现提示（不阻塞）：cursor_in_sync==false 分叉态自愈时，不可沿用末次修复批的 dirty_from，须全量扫描 0..final_len（类比 had_full_reset=true），否则前序分叉批中发生的位置交换或值更新（如 Batch1 swap(0,1)+push(dup) 后 Batch2 pop()）会漏发 on_move/on_update。 | note | |
| N-02 | d0 | note | D-04 | 实现提示（不阻塞）：TreeKeyProjection 绑定外部 expanded_keys 时，expand_all/collapse_all/replace_roots 须与 set_expanded 一致拒绝 readonly/disposed RxSet；且若通过 RxSet::replace/clear 同步自发补丁，自发补丁比对不得依赖 RxSet 内部 Map 迭代顺序（deleted 键顺序可能与调用方遍历顺序不同）。 | note | |

## Round d0 评审结论（首次立项的评审）

- **结论**：`需要修订`
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：未满足。存在 1 项阻塞问题 `B-01`（攻击 `D-03` 混合批逆序子序列过滤规则，确定性反例证明在 `QueueScheduler` 或外层 `rt.batch` 下 `proj.expand("a") -> ext.delete("a") -> proj.collapse("a") -> ext.add("a") -> flush` 会吞掉末尾外部 `Add("a")` 并导致 `TreeProjection` 与 `expanded_set` 永久失步，违反核心目标 2 / REQ-02 并危及复用它的 `M-03`）。
  2. **验收契约与编号要求确立方式**：已满足。`C-01`、`C-02`、`C-03` 字段齐全、残余容忍均为 `0` 与 Task 一致，`REQ-01..REQ-05` 均有明确确立方式。
  3. **真实切片运行、单位成本、估算与硬预算**：已满足。已亲自重跑 `bash scripts/ci.sh` 复核全仓 95/95（三后端 `--deny-warn` 全绿，`.mbti` 零漂移，`.deps/delta` 零污染）；`C = 4` 估算标明假设且与硬预算（`0 美元`）分离。
  4. **风险清单与首个里程碑竖切片**：`R-01` 已通过读取 `src/pkg.generated.mbti` 复核成立（`pub using @reconcile {type ...}` 不展开方法签名），其余风险 `R-02..R-04` 消除方式清晰，`M-01` 为独立竖切片；待 `B-01` 修订并闭合后即可通过。
- **状态头更新**：`design-round` 由 `0/3` 递增至 `1/3`，`status` 保持 `立项中`。

## Round d1 评审结论（首次立项的评审）

- **结论**：`通过`
- **上一轮 `open` 项核验（`diff design-d1`）**：
  - `B-01`（`closed`，成立）：主 agent 已按 `design-d1` 修订 `D-03` 与 `R-03`，移除混合批逆序贪心子序列匹配，改为「纯外部直通 + 纯自发精确计数快路径（`patches.length() == expected.length()` 且逐项匹配，`SelfReplace` 按无序集合相等比对） + 混合批按发射时序折叠净目标态并与 `self.nodes` 差集比较」。亲自核查 `.deps/delta/src/patch/channel.mbt`（L67-79、L233-249：`PendingPatches::push` 严格追加、无合并丢弃）与 `.deps/delta/src/set/set.mbt`（L467-634：存活且有观察者时每次有效 `add`/`delete`/`clear`/`replace` 恰好发射 1 条 `SetPatch`），证实：
    1. 长度相等且逐项匹配充要等价于本波次零外部写，纯程序化路径（同步 `rt.batch`、未批处理同步调用、嵌套 `rt.batch` 与 `QueueScheduler`）均 0 次进入 `apply_expanded_patches`；
    2. `B-01` 反例（`proj.expand(a) -> ext.delete(a) -> proj.collapse(a) -> ext.add(a) -> flush`）落入混合批分支，按时序折叠得 `net_desired[a] = true`，与 `rec.expanded == false` 比较后发出 `Add(a)` 收敛至与 `expanded_set` 100% 一致；
    3. `tree_projection_test.mbt` L447（外部先删后程序化展开）与 `queue.clear()` 等长度不一致情形亦正确收敛且无伪重跑。
  - `N-01`、`N-02` 为不阻塞提示，保持 `note`（其中 `N-02` 关于 `SelfReplace` 无序集合比对已被主 agent 在 `D-03` 中提前吸收）。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：已满足（`B-01` 闭合成立，无新增阻塞问题）。
  2. **验收契约与编号要求确立方式**：已满足（`C-01`、`C-02`、`C-03` 字段齐全，残余容忍均为 `0` 与 Task 一致；`REQ-01..REQ-05` 确立方式完备）。
  3. **真实切片运行、单位成本、估算与硬预算**：已满足（`evidence/d0/baseline-ci.txt` 实测三后端 27/27 及全仓 95/95 并在 d0 亲自复核；`C = 4` 标明假设，硬预算 `0 美元` 独立列明）。
  4. **风险清单与首个里程碑竖切片**：已满足（`R-01` 立项期已退休，`R-02..R-04` 消除方式与分支清晰，首个里程碑 `M-01` 为端到端竖切片）。
- **状态头与验收记录更新**：`status` 置为 `实现中`，`next-step` 置为 `M-01.1`，并初始化 `docs/reconcile-cursor-and-tree-keys/reconcile-cursor-and-tree-keys-acceptance.md` 写明 `M-01.1` 的不变量、输入范围、判定标准、预期与预计投入。
