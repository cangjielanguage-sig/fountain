# Spec Delta: f-font/shaping

## Purpose

定义 `f_font` 的字体注册与选择、按码点回退、基础水平整形以及文本样式与度量换算的对外行为；复杂文字整形通过可替换的 `TextShaper` 接口预留，不在本期范围。

## ADDED Requirements

### Requirement: 字体注册与按族选择
系统 SHALL 允许调用方以显式元数据（族名、字重、是否斜体）登记解析后的字体并分配稳定字体标识；按族名、字重、斜体解析时 MUST 选择匹配族内字重最接近的字体，斜体不匹配时优先同族正体，族不存在时返回缺失。未登记字体 MUST 不能用于整形。

#### Scenario: 同族字重选择
- **WHEN** 同一族登记了 300、400、700 三个字重，请求字重 600
- **THEN** 选择 700（更接近的字重），结果带该字体的稳定标识

#### Scenario: 斜体回退
- **WHEN** 请求斜体但该族只登记了正体
- **THEN** 返回同族正体而不是失败

#### Scenario: 字体族不存在
- **WHEN** 请求未登记的族名
- **THEN** 解析返回缺失（`None`），由调用方或回退链决定后续处理

### Requirement: 回退链与缺失字形处理
系统 SHALL 维护按顺序排列的回退字体链（族级或全局默认）；整形时逐码点查询主字体，主字体无该字形时 MUST 依次尝试回退链中的字体，找到首个有字形者使用并继续后续码点；全部缺失时 MUST 使用主字体的 `.notdef` 字形（若存在）并把该字形标记为缺失，不得崩溃。

#### Scenario: 混合文字回退
- **WHEN** 主字体只含拉丁字形，文本包含 CJK 字符，回退链中有含 CJK 的字体
- **THEN** 拉丁字符使用主字体，CJK 字符使用回退字体，各自前进宽度来自所用字体

#### Scenario: 全部缺失
- **WHEN** 主字体与回退链都没有某个码点的字形
- **THEN** 输出字形的缺失标记为真并使用 `.notdef` 字形（若无轮廓则为空位图），文本不丢失该码点的前进量

#### Scenario: 回退链顺序
- **WHEN** 多个回退字体都包含同一码点
- **THEN** 使用回退链中靠前的字体

### Requirement: 基础水平整形
系统 SHALL 提供默认 `BasicShaper` 实现，对字符串按 Unicode 标量逐码点映射为字形（不做连字、组合、双向重排与复杂整形），按文本方向从左到右输出字形序列，累计前进宽度并应用同字体相邻字形间的 `kern` 字距、文本样式的字号缩放与 `letterSpacing`；每个字形 MUST 携带来源字体、字形索引、码点、`cluster`（码点序号）、水平前进量与偏移量。

#### Scenario: 基础文本整形
- **WHEN** 对一串拉丁字符执行整形（无字距或字距为 0）
- **THEN** 输出与码点数相同的字形，字形前进量等于 `hmtx` 前进宽度按 `fontSizePx / unitsPerEm` 缩放，`cluster` 依次递增

#### Scenario: 字距与字距调整
- **WHEN** 文本含 `kern` 表中登记的字对，且字体已登记并启用字距
- **THEN** 前一字形的水平前进量加上带符号的缩放字距值，总宽度同步变化

#### Scenario: 字号与字母间距
- **WHEN** 用不同 `fontSizePx` 与 `letterSpacing` 整形同一文本
- **THEN** 前进宽度按字号线性缩放，并在每个字形前进量上追加 `letterSpacing`

#### Scenario: 可替换整形器
- **WHEN** 调用方提供自定义 `TextShaper` 实现
- **THEN** 布局与文本行构建使用该实现输出的字形序列，不依赖 `BasicShaper` 的内部细节

### Requirement: 文本样式与度量换算
系统 SHALL 定义文本样式（字号像素 `fontSizePx`、字重、斜体、`letterSpacing`、行高倍数 `lineHeight`），并把字体单位度量按 `fontSizePx / unitsPerEm` 换算为像素；非法样式值（非正字号、负字母间距、非正行高）MUST 被拒绝并给出明确错误。

#### Scenario: 度量换算
- **WHEN** 给定字号 16 像素与字体 `unitsPerEm = 1024`
- **THEN** 上升高度、下降高度与字形前进宽度按 16 / 1024 缩放，行高为 `16 * lineHeight`

#### Scenario: 非法样式
- **WHEN** 字号小于等于 0、`letterSpacing` 为负或 `lineHeight` 非正
- **THEN** 抛出参数非法异常（`FontException(InvalidArgument)`），不产生整形结果

#### Scenario: 样式不影响字形映射
- **WHEN** 同一文本仅改变字号或字重（字重对应不同字体）
- **THEN** 字符到字形索引的映射分别按对应字体独立完成，不混用缓存
