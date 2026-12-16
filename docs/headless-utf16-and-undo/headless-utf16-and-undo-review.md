# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-07 | 当调用方显式传入无效 coalesce_window_ms（NaN/±Infinity/<0.0）时，建议在 M-02 明确将其视为禁用合并（不合并而非退化为无时间窗无界合并），并在单测中覆盖 None 与非法浮点窗两种路径。 | note | |
| N-02 | d0 | note | D-04 | M-01 词边界测试除验证所有跳转均落在合法 EGC 边界外，建议显式覆盖无空白中英/标点/Emoji 混排的左右跳转往返对称性，以及含空白、孤立 \r、\n 与 \r\n 的行首/行尾与词边界一致性。 | note | |
| N-03 | d0 | note | D-06 | M-02 实现 clear/dispose 及 redo 推回触发 max_entries 淘汰时，应先完成内部槽位置 None 与数组状态更新再调用 on_release，防止 on_release 内重入导致状态不一致或重复释放，并在白盒测试中断言 0..<undo_head 无滞留 Some 槽位。 | note | |

## d0 首次立项评审结论：`通过`

### 独立核验事实
1. 亲自复跑 `bash scripts/ci.sh`：在 `native` / `js` / `wasm-gc` 三后端全部退出 0（1/1 基线测试通过、零警告、`.mbti` 零漂移、`.deps/delta` 零污染）；`moonc v1.0.0-rc2+ca74ebe6d` 与 `.github/workflows/ci.yml` 锁定版本一致，`.deps/delta` 指向 `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03` 与 CI 锁定提交一致。
2. 核验 `scripts/ci.sh` 与 `scripts/update-mbti.sh`：均通过 `find ./src -name "moon.pkg"` 自动发现所有子包，支持 `src/utf16/` 与 `src/undo/` 严格隔离而不触碰根包 `src/moon.pkg`。
3. 核验 `.deps/delta/src/core/scope.mbt:33-52,65-76,138-142`、`runtime.mbt:882-893,1609-1626`、`diagnostics.mbt:4-59` 与 `time/virtual_clock.mbt:2-4`：`try_create_child_scope(owner?)` 在显式与隐式两条路径下均检查 `is_scope_active_raw`（拒绝已销毁、`DISPOSING`、跨 Runtime、回收复用与缺失父作用域且零分配）；`#derive(Eq, Debug)`、`raise?`、`defer`、`!v.is_nan() && !v.is_inf()` 均与当前 MoonBit 1.0 工具链一致。
4. 核验跨仓契约 `docs/l2-architecture-and-seam-contract.md`、项目画像 `docs/agent-project-profile.md` 及队列 `docs/headless/headless.md` Q-03 正文与「各项共同约定」：范围、目录边界、准入分类与残余容忍均无冲突。

### 四项评审条件核对
1. **无未反驳阻塞问题**：通过。本轮无阻塞项，记录 3 条非阻塞注意事项（`N-01`、`N-02`、`N-03`）。
2. **契约与编号要求完备性**：通过。核心目标 1/2/3 分别对应 `C-01`/`C-02`/`C-03`，字段齐全，残余容忍均为 `0`（与 Task 价值判断一致）；`REQ-01..REQ-09` 均已逐条写明确立方式。
3. **真实切片运行与估算分离**：通过。三份契约均在基线真实切片上运行并记录计数与单位成本（`ci.sh` 5 次热态中位 `271 ms`、路径隔离与 `gh` 检查 `< 1 s`）；未验证部分列为 `R-01..R-04`；圈数估算 `C = 4` 已引用实测成本并标明假设，与用户硬预算（`0 美元`、残余容忍 `0`）分开列明。
4. **风险与竖切片**：通过。属于立项期义务的 `R-00` 已退休，`R-01..R-04` 均具明确消除方式与分支；首个里程碑 `M-01` 为独立可运行竖切片（完整交付零依赖 `src/utf16/` 并退休 `R-01`/`R-02`）。

### 结论与状态转换
- 评审结论：**`通过`**
- 状态头已更新为 `status: 实现中`，`next-step` 指向 `M-01.S1`，并在 `docs/headless-utf16-and-undo/headless-utf16-and-undo-acceptance.md` 写明 `M-01.S1` 的完成条件、预期与预计投入。
