# Tasks: refactor-f-qwensvg-subpackages

## 1. 规划产物

- [x] 1.1 产出 `openspec/changes/refactor-f-qwensvg-subpackages/` 的 `proposal.md`、`design.md`、`specs/qwensvg-packages/spec.md`、`tasks.md`；验证：`openspec validate refactor-f-qwensvg-subpackages --strict` 通过。

## 2. base 子包

- [x] 2.1 移动 `QwenSvgException.cj`、`QwenSvgSummary.cj`、`QwenSvgUtil.cj` 与 `QwenSvgException_test.cj` 到 `src/base/`，包声明改为 `fountain::f_qwensvg.base`。
- [x] 2.2 将跨子包共享声明改为 `protected`：`QwenSvgUtil` 常量/函数、异常工厂函数、`QwenSvgSummary` 构造器；新增文本/字节/路径的共享 SVG 解析包装（`ParseError`、`path: "document.parse"`），仅本文件使用的 helper 保持 `private`；验证：`cjpm build` 中 `base` 包可编译。

## 3. 四个视图子包

- [x] 3.1 `image`：移动 `CodeImage.cj` 与测试到 `src/image/`，包声明改为 `fountain::f_qwensvg.image`，`init(document)` 改 `protected`，导入 `base` 与 `f_svg`。
- [x] 3.2 `language`：移动 `CodeLanguage.cj` 与测试到 `src/language/`，包声明改为 `fountain::f_qwensvg.language`，`init(document)` 改 `protected`，导入 `base` 与 `f_svg`。
- [x] 3.3 `video`：移动 `CodeVideo.cj`、`CssAnimation.cj`、`CssTransform.cj` 与测试到 `src/video/`，包声明改为 `fountain::f_qwensvg.video`，`CodeVideo.init(document)` 改 `protected`，导入 `base` 与 `f_svg`。
- [x] 3.4 `audio`：移动 `CodeAudio.cj`、`CodeAudioParser.cj`、`CodeAudioDct.cj`、`AudioCodeBuilder.cj` 与测试到 `src/audio/`，包声明改为 `fountain::f_qwensvg.audio`；`CodeAudio.parse` 改经 `base` 共享解析包装直接构造，移除对根包的引用；导入 `base` 与 `f_svg`。

## 4. 根包统一入口

- [x] 4.1 `QwenSvgDocument.cj` 保持在 `src/` 根，包声明为 `fountain::f_qwensvg`；导入 `base` 与四个视图子包，`parse` 文本/字节/路径改用共享解析包装，查看视图仍通过受保护构造器/公开静态方法。
- [x] 4.2 根包不再重导出四类视图公开类型；确认所有生产包依赖方向为 `root -> views -> base`，子包之间无相互导入。

## 5. 测试迁移与包契约测试

- [x] 5.1 迁移 `*_test.cj` 到对应子包；视图/音频/CSS 测试改用 `SvgParser.parse` + 视图构造器或 `CodeAudio.parse` 直接构造，不导入根包；按测试包需要放置本地 `QwenSvgTestSupport_test.cj`（`qwenTestNear` / `qwenTestPNG` / `qwenTestExpectKind`），不把测试辅助放进生产源码。
- [x] 5.2 根包保留 `QwenSvgDocument_test.cj`、`QwenSvgDocumentConcurrency_test.cj` 与本地测试辅助；新增 `QwenSvgPackages_test.cj` 显式导入六个包并引用公开类型，验证新包路径与类型归属。
- [x] 5.3 更新 `CodeLanguageReview_test` 等跨视图断言为导入对应公开子包或直接用 `f_svg` 验证；验证：`cjpm test` 全部测试通过。

## 6. 文档同步

- [x] 6.1 更新 `f_qwensvg/README.md` 与 `README_en.md`：包布局表、显式 `import`、快速开始按能力补充导入、说明 `protected` 为模块内部可见；中英文结构与示例一一对应。
- [x] 6.2 更新 `f_qwensvg/docs/Qwen-SVG技术文档.md` 与 `f_qwensvg/doc/f_qwensvg模块设计.md`：包边界、依赖图、目录结构、可见性决策、公开 API 分节与测试布局。
- [x] 6.3 确认仓库内 `f_qwensvg` 相关文档与示例无残留旧导入（除明确说明的迁移前后对比外）。

## 7. 验证、归档与收尾

- [x] 7.1 WSL 运行 `cjpm clean && cjpm build && cjpm test`：构建成功、`f_qwensvg/src` 零 warning、全部测试通过。
- [x] 7.2 运行 `openspec validate refactor-f-qwensvg-subpackages --strict` 与相关规格校验，写 `verification.md` 记录命令输出与测试计数。
- [x] 7.3 确认 `git diff -- f_svg f_base` 为空；归档变更并同步产物到 `f_qwensvg/doc/spec/refactor-f-qwensvg-subpackages/`，校验归档通过且工作树干净（若有提交授权则提交）。
