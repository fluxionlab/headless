# headless-fenwick-and-span 验收记录

> Cycle 2 独立验收结论：`接受`。`M-02` 验收通过并标为 `已完成`；进入 `M-03` / `M-03-S1`（合入 `main` 与干净克隆终验）。

## 未闭合缺陷

无（Cycle 2 独立干净克隆复验、对抗测试与三项负向资格化变异检验共发现 0 项实现缺陷、0 项契约定义缺陷、0 项验证缺口）。

## 根因与范围

无未闭合缺陷。Cycle 2 核验记录见 `docs/headless-fenwick-and-span/evidence/cycle-2/verifier-clean-clone.txt`（独立干净克隆 `ce5247a` 全量 CI 19/19 × 3 后端 2.403s 通过、目录边界 0 越界、`M-01` 核心文件未改动且 10 组既有单测全绿、补充对抗用例 20/20 × 3 后端全通、3 项负向资格化变异在三后端全部被拒绝、`D-05` 偏离核验满足原定目的）。

## 下一步要达成的结果

- **目标里程碑与步**：`M-03` / `M-03-S1`（合入最新 `origin/main`、通过 PR + GitHub Actions CI 全绿并经 `--merge` 合入 `main`）。
- **必须成立的不变量与输入范围**：
  1. **合入 `origin/main` 纪律（`REQ-06` / 任务特定说明 §2）**：
     - 先在分支 `headless-fenwick-and-span` 执行 `git fetch origin && git merge --no-edit origin/main`（**严禁使用 rebase**；如遇冲突按仓库规则解决，共享台账与清单取并集）；
     - 保持目录边界零越界：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅包含 `src/fenwick/` 与 `docs/headless-fenwick-and-span/` 下路径（严禁修改 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包、队列文档或 `.deps/delta`）；
     - 合并后本地完整运行 `bash scripts/ci.sh` 在 `native` / `js` / `wasm-gc` 三后端全部通过且 `.mbti` 零漂移、`.deps/delta` 零修改。
  2. **PR 创建、远端 CI 全绿与合并到 `main`（`C-03` / `REQ-06`）**：
     - 推送最新分支至 `origin headless-fenwick-and-span`（`git push -u origin headless-fenwick-and-span`）；
     - 执行 `gh pr create --base main --head headless-fenwick-and-span --fill` 创建 PR（若已存在则复用该 PR）；
     - 轮询确认远端 checks 已注册：`until gh pr checks headless-fenwick-and-span >/dev/null 2>&1; do sleep 3; done`；
     - 执行 `gh pr checks headless-fenwick-and-span --watch`，确认 GitHub Actions 全部必需检查（含 `ubuntu-latest` 与 `macos-latest`）100% 通过；
     - 执行 `gh pr merge headless-fenwick-and-span --merge` 合入 `main`（**严禁传 `--delete-branch`**，以免隔离 worktree 切回 `main` 报错）；
     - 验证 `gh pr view headless-fenwick-and-span --json state,mergedAt,mergeCommit` 返回 `state == "MERGED"` 且包含非空 `mergeCommit`。
  3. **合入后 `origin/main` 内容一致性**：
     - 合入后 `origin/main` 包含完整的 `src/fenwick/` 8 个文件（`moon.pkg`、`sanitize.mbt`、`fenwick.mbt`、`span_max_tree.mbt`、`scroll_anchor.mbt`、`fenwick_wbtest.mbt`、`fenwick_test.mbt`、`pkg.generated.mbti`），且本 PR 相对合并前 `main` 无任何越界文件改动。
- **完成条件**：
  1. 在合入 PR 前确保分支内所有待合入改动已提交、`bash scripts/ci.sh` 与目录边界检查全绿并推送至 `origin headless-fenwick-and-span`；
  2. 完成 PR 创建、GitHub Actions 全绿并通过 `gh pr merge headless-fenwick-and-span --merge` 合入 `origin/main`；
  3. 将合并前后本地 CI 输出、目录边界检查、`gh pr checks` 全绿记录及 `gh pr view --json state,mergedAt,mergeCommit,url` 归档至 `docs/headless-fenwick-and-span/evidence/cycle-3/`；
  4. 在设计文档将 `M-03` 标为 `待审`（不标 `已完成`），在本文末尾填写「工作者提案」，提交检查点并推送至 `origin headless-fenwick-and-span`（终态文档同步 `main` 留待终验通过后由主 agent 按任务特定说明 §2/§3 统一执行）。
- **下一圈（Cycle 3）可二元判定预期**：
  1. `gh pr view headless-fenwick-and-span --json state,mergedAt,mergeCommit` 返回 `state == "MERGED"`，且该 PR 的 GitHub Actions checks（`ubuntu-latest` 与 `macos-latest`）100% 通过；相对合入前 `main`，该 PR 的 `git diff --name-only` 仅包含 `src/fenwick/` 与 `docs/headless-fenwick-and-span/`（0 越界文件）。
  2. 独立验收者在临时目录干净克隆 `origin/main` 后，执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 以退出码 `0` 通过（`native`/`js`/`wasm-gc` 三后端 `--deny-warn` 零警告、`.mbti` 零漂移、`.deps/delta` 零污染、全部 `M-01` + `M-02` + 根包 19/19 测试全绿）。
  3. 核心目标 1、2、3 全部契约（`C-01`、`C-02`、`C-03`）与 `REQ-01..REQ-06` 全部达成，全部里程碑（`M-01..M-03`）可标为 `已完成`、风险 `2/2` 已退休，任务进入终态 `已完成`。
- **预计投入**：工作者 1 步（预计墙钟 2–5 分钟，含 GitHub Actions 远端 CI 等待），验收者 1 圈（预计墙钟 1–3 分钟，含 `origin/main` 干净克隆终验）。

## 门禁

- **当前应红（尚未完成）**：`headless-fenwick-and-span` 尚未通过 PR + GitHub Actions CI 合入 `origin/main`（`origin/main` 尚无 `src/fenwick/`）。
- **完成应绿**：
  - `gh pr view headless-fenwick-and-span --json state,mergedAt,mergeCommit`（`state == "MERGED"`）
  - `gh pr checks headless-fenwick-and-span`（全部 checks 通过）
  - 独立临时目录干净克隆 `origin/main` 执行：`DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh`
  - PR 变更路径检查：仅限 `src/fenwick/` 与 `docs/headless-fenwick-and-span/`
- **不得退化**：
  - `M-01` 与 `M-02` 已验收的 `src/fenwick/` 全部 18 组单测 + 根包 1 组单测在 `native`/`js`/`wasm-gc` 三后端继续全绿
  - `.deps/delta` 保持零修改
  - `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md` 零修改

## 工作者提案

（待 `M-03-S1` 工作者填写）
