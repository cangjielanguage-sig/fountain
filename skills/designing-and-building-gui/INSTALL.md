# 安装与验证

本技能是标准 Agent Skills 布局（`SKILL.md` + `references/` + `assets/` + `scripts/`），不绑定特定智能体。

## 安装

把整个 `skills/designing-and-building-gui/` 目录放进所用智能体的技能目录即可，例如：

- CodeBuddy：`~/.codebuddy/skills/`
- WorkBuddy：`~/.workbuddy/skills/`
- Claude Code：`~/.claude/skills/`
- 或项目级技能目录

在 fountain 仓库中，也可以一次装齐仓库 `skills/` 下全部技能：

```bash
python skills/fountain-developer/scripts/install_skill.py fountain
```

不支持技能机制的智能体：直接让它阅读本目录的 `SKILL.md` 并按流程执行，效果相同。

## 依赖

- 唯一随包脚本 `scripts/contrast_check.py` 只用 Python 3 标准库，无需安装依赖。
- 浏览器验证可选使用 `agent-browser` CLI、`playwright-cli` 或项目自带的测试框架；三者都没有时按 `references/verification.md` 的降级路线执行。
- Figma / 截图转代码可选使用当前环境提供的 `parse_figma` / `analyze_screenshot` / `generate_component` 工具；工具不存在时按 `references/design-to-code.md` 的降级路线人工完成，不伪造调用。
- 微信小程序工程同时加载 `mini-program-development` 技能。

## 验证

```bash
python scripts/contrast_check.py "#0F172A" "#FFFFFF"
```

应输出 `PASS` 且退出码为 0；输出 `summary: checked 1, passed 1, failed 0`。

## 升级

覆盖技能目录即可。变更记录见 `CHANGELOG.md`，版本号在 `references/VERSION.txt`。
