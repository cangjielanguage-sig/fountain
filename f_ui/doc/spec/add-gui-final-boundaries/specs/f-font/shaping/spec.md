# Spec Delta: f-font/shaping

## ADDED Requirements

### Requirement: GSUB ScriptList 语言系统选择
系统 SHALL 解析 GSUB 的 ScriptList（DefaultLangSys 与 LangSysRecord）与 FeatureList，按 `TextStyle.scriptTag`/`languageTag`（空则默认 `DFLT`/默认语言系统）选择启用的特性，并只应用选中特性引用的 lookup；`TrueTypeFont.gsubFeatureTags(script, langSys)` MUST 返回该语言系统启用的特性标签。

#### Scenario: 指定语言系统启用额外替换
- **WHEN** 合成字体的 GSUB ScriptList 在 `latn` 下提供默认语言系统（不启用 `salt`）与 `TRK ` 语言系统（启用指向单替换 lookup 的特性），分别以默认与 `languageTag = "TRK "` 整形同一文本
- **THEN** 默认语言系统使用原字形；`TRK ` 语言系统使用替换后的字形

### Requirement: 竖排 vert 特性替换
系统 SHALL 在竖排（`WritingMode.Vertical`）整形时启用 `vert`/`vrt2` 特性中的单替换 lookup，对竖排标点产生正确替换字形；水平模式不应用 `vert`。

#### Scenario: vert 替换仅作用于竖排
- **WHEN** 合成字体在 `vert` 特性下把某标点 glyph 单替换为竖排 glyph，分别以水平与竖排样式整形该标点
- **THEN** 水平输出原 glyph，竖排输出竖排 glyph

### Requirement: GPOS 字距与定位
系统 SHALL 解析 GPOS 的 ScriptList/FeatureList/LookupList，支持 lookupType 2（PairAdjustment format 1 与 format 2 类矩阵）与 lookupType 9（Extension 解包），启用 `kern` 特性；`TrueTypeFont.gposAdjust(left, right, script, langSys)` MUST 返回成对调整（xPlacement、yPlacement、xAdvance、yAdvance 与第二字形 xAdvance/placement）；整形器优先应用 GPOS 字距（含 xOffset/yOffset 与 advance），无 GPOS 时回退 `kern` 表。

#### Scenario: GPOS format 1 与 format 2 成对调整
- **WHEN** 合成字体 GPOS 含 format 1 对特定 glyph 对设置 XAdvance=-80、XPlacement=10、YPlacement=-5，并含 format 2 类矩阵对另一类对设置 XAdvance=40，用该字体整形对应字符序列
- **THEN** 前一字形 `xOffset=10`、`yOffset=-5` 且 advance 减少对应像素；后一对第二字形 advance 增加对应像素；与 `kern` 表回退结果区分

#### Scenario: Extension lookupType 9
- **WHEN** GPOS lookupType 9 的子表扩展偏移指向 type 2 子表
- **THEN** 调整结果与非扩展 type 2 子表一致

### Requirement: UAX#9 完整括号配对与弱类型规则
系统 SHALL 在双向重排中实现 UAX#9 的显式嵌入/隔离（含 FSI 按首个强字符决定方向）、弱类型 W1–W7（NSM 继承、EN 在 AL 后转 AN、EN/AN 间 ES/CS、ET 邻接 EN、其余分隔符转 ON、EN 在 L 后转 L）、中性/括号规则 N0（标准括号对栈匹配、嵌套括号交换解析、仅最外层括号参与 N1/N2）、N1–N2、隐式级别 I1–I2 与 L1 重置，并按 L2 反转。

#### Scenario: 括号配对（N0）
- **WHEN** 以 RTL 为基方向布局 `a ( b ) c`（拉丁字母与括号混合）与 `a ( ב ) c`（括号内含 RTL 字符）以及嵌套括号
- **THEN** 括号按配对规则获得与上下文一致的方向级别，字符按 L2 重排后的视觉顺序与 UAX#9 期望一致（RTL 基下括号成对保持视觉次序）；未配对括号退回 N1/N2

#### Scenario: 弱类型与 NSM 继承
- **WHEN** 布局含 NSM 组合符、AL+EN 序列（如阿拉伯字母后跟数字）、EN+ET 序列（如货币符号）
- **THEN** NSM 继承前一字符类型；AL 后的 EN 以 AN 级别解析；邻接 EN 的 ET 取 EN 级别，孤立 ET 为 ON

### Requirement: 整形回归
系统 SHALL 保留既有连字/显式 Bidi/竖排测试语义并全部通过，新增 GPOS、语言系统、vert 与 UAX#9 确定性测试。

#### Scenario: f_font 回归
- **WHEN** 运行 `f_font` 测试套件
- **THEN** 既有 30 项与新增测试全部通过
