# 启动新的 Antigravity 独立会话

仓库内脚本：`prompt/skill/new_antigravity_session.sh`

## 用法

派发含反引号与代码块的多行模板时，必须使用 `--stdin <<'PROMPT_EOF'` 原样传入：

```bash
bash /Users/draco/Work/fluxionlab/headless/main/prompt/skill/new_antigravity_session.sh \
  -w "<执行目录>" \
  --model gemini-4-neon-high \
  --stdin <<'PROMPT_EOF'
<填好 ${任务名}、${范围}、${执行目录} 后的完整派发模板>
PROMPT_EOF
```

传递单行队列接力指令：

```bash
bash /Users/draco/Work/fluxionlab/headless/main/prompt/skill/new_antigravity_session.sh \
  -w "/Users/draco/Work/fluxionlab/headless/main" \
  --model gemini-4-neon-high \
  'Please execute /Users/draco/Work/fluxionlab/headless/main/docs/headless/headless.md'
```
