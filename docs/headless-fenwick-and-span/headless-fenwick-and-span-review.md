# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-05 | FenwickHeights::visible_range 内部顺序调用 total_size/index_at_offset/lower_bound_lt（至多 3 次 BIT 遍历）；若 last_op_steps 跨整个 visible_range 调用累加，N=100,000 时总步数上界为 <= 54（3*18，仍为 O(log N)），而非单次遍历的 <= 18。白盒测试应断言整个 visible_range 调用的聚合步数（而非仅最后一次内部遍历）。 | note | |
| N-02 | d0 | note | D-03 | 经核验 .deps/delta/src/patch/types.mbt，from_reposition/from_swap 在 limit <= 0 或 start == new_start 时回退为 REORDER_REPR_EXPLICIT（moves=[]、moved_count=0），故 is_canonical_* 为 false 且 validate_reorder_info 返回 Ok(())（与 apply_to_array 一致）。M-01 针对 R-02 的测试应同时覆盖规范与退化构造，并断言非法 ReorderInfo 被 apply_reorder 拒绝时内部状态零改动。 | note | |
| N-03 | d0 | note | M-01 | scripts/ci.sh 通过 git ls-files --others 拒绝未跟踪的 src/**/*.mbti；M-01-S1 生成 src/fenwick/pkg.generated.mbti 后需先 git add 再执行 bash scripts/ci.sh（或提交后再跑最终 CI）。另建议 FenwickHeights::set_size 与 SpanMaxTree::set_span 保持一致的 Bool 返回语义（越界或净化后值未变返回 false，与 prism::update 一致）。 | note | |


## Round D0 评审结论（首次立项）

- **结论**：`通过`
- **核验摘要**：
  1. **阻塞问题（条件 1）**：0 项未反驳阻塞问题（记录 3 条非阻塞 `note`：`N-01..N-03`）。已直接核验 `docs/l2-architecture-and-seam-contract.md`、`docs/agent-project-profile.md`、队列文档 `Q-01`、`.deps/delta/src/pkg.generated.mbti`、`.deps/delta/src/patch/types.mbt`、`scripts/ci.sh`、`scripts/ensure-deps.sh` 及 `prism` 参考实现，`D-01..D-06` 均与任务约束、项目规则及上游契约一致。
  2. **验收契约与编号要求（条件 2）**：核心目标 1/2/3 分别对应 `C-01`/`C-02`/`C-03`，字段齐全，残余容忍均为 `0`（与 Task 价值判断一致）；`REQ-01..REQ-06` 全部在设计第 2 节写明确立方式。
  3. **切片运行、单位成本与估算（条件 3）**：已独立复跑 `bash scripts/ci.sh`（`native`/`js`/`wasm-gc` 三后端 1/1 全绿）、核对 `git merge-base origin/main HEAD`（`5330cb4d2877aa77361cbd47a67f2b063afb6b5f`）与 `git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD`（0 条越界路径）、核实 `gh auth status` 已登录及 `/Users/draco/Work/fluxionlab/delta` 存在；`evidence/d0/baseline.txt` 记录 5 次运行中位耗时 285 ms；估算 `C = 3` 显式标明假设并与硬预算分开。
  4. **风险与竖切（条件 4）**：`R-01`（`1e7 px` 大坐标多轮更新三后端精度）与 `R-02`（`@delta.ReorderInfo` 4 类分支正负覆盖）均排入 `M-01` 并有明确消除方式与分支；按返工检验无未退休的立项期义务；`M-01` 为可独立编译与三后端全量测试的端到端竖切片。
- **状态更新**：`status: 实现中`，`next-step` 设为 `M-01-S1`，已在 `headless-fenwick-and-span-acceptance.md` 写入 `M-01-S1` 的结果口径、可二元判定预期与预计投入。
