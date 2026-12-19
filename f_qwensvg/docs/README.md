# f_qwensvg 文档目录

本目录存放两类文档：

- **官方资料存档**（`official/`）：Qwen-SVG 官方发布的技术文档原文件副本，保持原样，仅用于离线查阅与溯源。
- **模块整理文档**（本目录根）：基于官方资料与 `f_qwensvg` 实现整理的技术说明、公式与代码格式规范。

## 官方资料存档（`official/`）

| 本地文件 | 来源 | 说明 | 大小 |
|---|---|---|---|
| [`official/Qwen-SVG-README.zh-CN.md`](official/Qwen-SVG-README.zh-CN.md) | <https://raw.githubusercontent.com/QwenLM/Qwen-SVG/main/README.zh-CN.md> | 官方中文 README（原文件） | 14,847 字节 |
| [`official/Qwen-SVG-README.md`](official/Qwen-SVG-README.md) | <https://raw.githubusercontent.com/QwenLM/Qwen-SVG/main/README.md> | 官方英文 README（原文件） | 15,729 字节 |
| [`official/Qwen-SVG-tech-report.pdf`](official/Qwen-SVG-tech-report.pdf) | <https://github.com/QwenLM/Qwen-SVG/blob/main/Qwen-SVG-tech-report.pdf> | 官方 23 页技术报告 *Qwen-SVG: Unified Vision-Language-Audio Generation via Pure Code Representation*（Qwen-Image Team，2026-12） | 37,459,476 字节 |
| [`official/Qwen-SVG-blog.md`](official/Qwen-SVG-blog.md) | <https://qwen.ai/blog?id=qwen-svg> | 官方博客正文 Markdown 存档（页面为动态渲染，存档于 2026-12-19；链接保留原始地址） | 约 11 KB |

- 上述 `official/` 文件抓取日期均为 **2026-12-19**；原始仓库同期仅包含 README 两份与技术报告 PDF，未发布模型权重与推理代码。
- 另见 arXiv 版本：<https://arxiv.org/abs/2612.15631>（与 GitHub 技术报告内容对应）；项目主页：<https://qwen.ai/blog?id=qwen-svg&show-html=home>。
- 原始资料版权归 Qwen / 阿里云及相关作者所有；本目录仅作研究资料本地副本。

## 模块整理文档

- [`Qwen-SVG技术文档.md`](Qwen-SVG技术文档.md)：官方四类代码（CodeImage / CodeVideo / CodeLanguage / CodeAudio）的原理整理、C-DCT 公式、`f_qwensvg` 规范格式与实现边界。
- [`../doc/f_qwensvg模块设计.md`](../doc/f_qwensvg模块设计.md)：模块架构、公开 API 与设计决策。
- [`../doc/spec/add-f-qwensvg/`](../doc/spec/add-f-qwensvg/)：OpenSpec 规格、设计、任务与校验记录。
