# headless-overlay-geom 验收记录

> 当前阶段：Cycle 2 验收通过（`M-02` 已完成，`milestones: 2/3`，`risks: 2/2`），准备进入 Cycle 3（`M-03` / `M-03-S1`）。

## 未闭合缺陷

无（Cycle 2 对代码检查点 `1f482c3c10a6c8a89387ee89560bb0748da78144` 的干净克隆复验、6 项三后端运行时负向变异资格化检验及 5,000 组独立全预言机对抗探测全部通过，发现 0 项实现缺陷与 0 项验证缺口）。

## 根因与范围

无未闭合缺陷。Cycle 2 独立复验记录见 `docs/headless-overlay-geom/evidence/cycle-2/acceptance-c2.txt`。

## 下一步要达成的结果

- **对应里程碑与步**：`M-03` / `M-03-S1`（合并最新 `origin/main`、PR+CI 双平台全绿并合入 `main`，覆盖 `REQ-06` 与契约 `C-03`）。
- **要成立的不变量与输入范围**：
  1. **同步最新 `origin/main`（常规合并，严禁 rebase）**：
     - 在隔离 worktree `/Users/draco/Work/fluxionlab/headless/headless-overlay-geom`（分支 `headless-overlay-geom`）执行 `git fetch origin && git merge --no-edit origin/main`；若存在共享清单/台账冲突按仓库规则取并集解决，严禁触碰 `src/moon.pkg`、`src/headless.mbt`、`README.mbt.md`、其它子包、队列文档或 `.deps/delta`。
  2. **合入前本地全量门禁与严格包边界**：
     - 合并最新 `origin/main` 后，分支相对新 `merge-base` 的本分支变更仍严格限定在 `src/overlay/` 与 `docs/headless-overlay-geom/`（`0` 越界）；`src/overlay/moon.pkg` 零外部包依赖、全源码零 `extern` FFI；`src/overlay/pkg.generated.mbti` 零漂移；`bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 零警告 100% 全绿且 `.deps/delta` 零污染。
  3. **PR 创建、GitHub Actions 双平台全绿与 `--merge` 合入 `main`**：
     - 推送分支 `git push -u origin headless-overlay-geom`。
     - 创建 PR：`gh pr create --base main --head headless-overlay-geom --fill`（若已存在则复用）。
     - 轮询确认远端 checks 已注册：`until gh pr checks headless-overlay-geom >/dev/null 2>&1; do sleep 3; done`，随后执行 `gh pr checks headless-overlay-geom --watch` 确认 `CI/check (ubuntu-latest)` 与 `CI/check (macos-latest)` 均 100% 通过。
     - 执行 `gh pr merge headless-overlay-geom --merge` 合入 `main`（**严禁传 `--delete-branch`**，以免 worktree 内切回 `main` 报错）。
     - 核对 `gh pr view headless-overlay-geom --json state,mergeCommit,files` 确认 `state == "MERGED"`、存在有效 `mergeCommit` 且 PR 改动文件全部位于 `src/overlay/` 与 `docs/headless-overlay-geom/`。
- **判定标准与完成条件**：
  - 远端 PR 状态为 `MERGED`（合并方式为 `--merge`），GitHub Actions 双平台（`ubuntu-latest`、`macos-latest`）checks 全绿。
  - PR 实际合并改动集（`git diff --name-only <mergeCommit>^1..<mergeCommit>` 与 `gh pr view headless-overlay-geom --json files`）0 越界文件；`src/overlay/moon.pkg` 与 `src/overlay/*.mbt` 0 处 `\b(import|extern)\b` 匹配。
  - 验证证据（合并提交、本地 `bash scripts/ci.sh` 输出、`gh pr view`、`gh pr checks`）归档于 `docs/headless-overlay-geom/evidence/cycle-3/`；在设计文档将 `M-03` 标为 `待审`，并在本文末尾提交「工作者提案」与检查点提交推送至 `origin headless-overlay-geom`。
- **下一圈（Cycle 3）可二元判定预期**：
  1. `gh pr view headless-overlay-geom --json state,mergeCommit,files` 返回 `state == "MERGED"`，且 `gh pr checks headless-overlay-geom` 显示 `ubuntu-latest` 与 `macos-latest` 双平台 CI 均通过；按账本 `N-03` 核验 `git diff --name-only <mergeCommit>^1..<mergeCommit>` 严格限定在 `src/overlay/` 与 `docs/headless-overlay-geom/`（`0` 越界）。
  2. 独立验收者在 `origin/main`（包含该 `mergeCommit`）的全新干净克隆上运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` 退出码 `0`（`native`/`js`/`wasm-gc` 三后端 `--deny-warn` 全绿、`.mbti` 零漂移、`.deps/delta` 零污染），且 `src/overlay/` 零外部依赖、零 `extern` FFI。
  3. 核心目标 1、2、3 全部契约（`C-01`、`C-02`、`C-03`）、`REQ-01..REQ-06` 与全部风险 `R-01..R-02` 终验全过，验收者可将 `M-03` 标为 `已完成` 并将状态头设为 `status: 已完成`。
- **预计投入**：工作者 `M-03-S1` 约 `2–4 分钟`（含 GitHub Actions 双平台远端 CI），验收者 Cycle 3 约 `2 分钟`。

## 门禁

- **当前应红（`M-03` 尚未合入 `main`）**：
  - `gh pr view headless-overlay-geom --json state` 尚未返回 `MERGED`，`origin/main` 尚未包含 `src/overlay/`。
- **完成应绿**：
  - `gh pr view headless-overlay-geom --json state,mergeCommit` → `state == "MERGED"`
  - `gh pr checks headless-overlay-geom` → `CI/check (ubuntu-latest)` 与 `CI/check (macos-latest)` 全绿
  - `git diff --name-only <mergeCommit>^1..<mergeCommit> | grep -vE '^(src/overlay/|docs/headless-overlay-geom/)'` → 空输出（0 越界）
  - 独立临时目录干净克隆 `origin/main` 后 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta bash scripts/ensure-deps.sh && bash scripts/ci.sh` → 退出码 `0`
  - `! grep -nE '\b(import|extern)\b' src/overlay/moon.pkg src/overlay/*.mbt` → 0 匹配
- **不得退化**：
  - `origin/main` 全仓既有测试及 `src/overlay/` 全部 22 项三后端测试 100% 通过，`src/overlay/pkg.generated.mbti` 零漂移。

## 工作者提案

（待 `M-03-S1` 工作者填写）
