# Spec Delta: f-ui/theme-style

## Purpose

定义 `f_ui` 的主题与样式契约：主题 token 与亮暗/作用域切换、语义角色样式与交互状态叠加、Modifier 链的顺序语义与阶段标记、样式优先级以及液态玻璃材质描述与可读性回退。

## ADDED Requirements

### Requirement: 主题 token 与主题作用域
系统 SHALL 定义主题 token：语义色（背景、表面、文本、弱化文本、边框、主色、强调色、成功/警告/危险等）、字阶（字体族、字号、字重、行高）、间距、圆角、阴影与 `glassSurface` 玻璃参数；提供亮色与暗色主题及 `ThemeScope` 嵌套作用域，控件 MUST 从最近的主题作用域读取 token；缺失的自定义 token MUST 回退到基础主题默认值而不崩溃。

#### Scenario: 亮暗主题切换
- **WHEN** 应用在同一视图函数下分别以亮色与暗色主题渲染
- **THEN** 声明代码不变，背景、表面与文本颜色来自对应主题 token 且对比度符合主题声明

#### Scenario: 主题作用域覆盖
- **WHEN** 根使用亮色主题、局部 `ThemeScope` 使用暗色主题
- **THEN** 作用域内控件使用暗色 token，作用域外控件仍使用亮色 token

#### Scenario: 缺失 token 回退
- **WHEN** 自定义主题未定义某个扩展 token 而控件读取它
- **THEN** 返回基础主题的默认值并记录诊断，不抛出异常

### Requirement: 语义角色样式与交互状态
系统 SHALL 为控件语义角色（如 `text`、`label`、`button`、`surface`、`input`）提供来自主题的默认样式，并支持交互状态 `hover`、`press`、`focus`、`disabled` 的状态样式叠加；交互状态变化 MUST 仅影响绘制结果，不改变控件声明与布局尺寸。

#### Scenario: 角色默认样式
- **WHEN** 渲染一个 `Button` 且没有局部样式覆盖
- **THEN** 其背景、圆角、内边距、文字颜色与状态样式取自主题的 button 角色

#### Scenario: 禁用状态
- **WHEN** `Button(enabled: false)` 渲染
- **THEN** 使用主题的 disabled 状态样式，并且不响应点击事件

#### Scenario: 交互状态不改变几何
- **WHEN** 指针移入/按下再移出按钮
- **THEN** 按钮的布局矩形与测量尺寸保持不变，仅绘制样式在状态间切换

### Requirement: Modifier 链顺序语义与阶段标记
系统 SHALL 提供可组合 `Modifier` 链：支持 `padding`、`background`、`border`、`borderRadius`、`width`/`height`/`size`、`align`、`opacity`、`glass` 等修饰器与 `then(其他修饰器)` 组合；修饰器按链式顺序生效（后出现者覆盖相同属性）；每个修饰器 MUST 标记其影响阶段（layout / paint / event），纯绘制修饰器不得使布局失效。

#### Scenario: 链式覆盖顺序
- **WHEN** 修饰器链先设置背景红色再设置背景蓝色
- **THEN** 最终背景为蓝色，与组合后的单一修饰器等价

#### Scenario: 纯绘制修饰不触发布局
- **WHEN** 仅更换背景色或透明度修饰器并请求帧
- **THEN** 节点仅标记 paint 脏，不重新测量或布局

#### Scenario: padding 影响布局
- **WHEN** 给控件追加 padding 修饰器
- **THEN** 布局尺寸按内边距增长，子内容区域相应收缩

### Requirement: 样式优先级与状态叠加
系统 SHALL 按唯一优先级解析控件样式：主题 token/基础值 → 语义角色样式 → 控件传入的 Modifier → 当前交互状态叠加（disabled 优先于 press/focus 优先于 hover）；后一级只覆盖前一级显式设置的属性，未设置属性保持继承；交互状态叠加 MUST 在最后应用到绘制属性。

#### Scenario: 局部修饰覆盖角色样式
- **WHEN** `Button` 角色默认圆角为 8vp，控件追加 `borderRadius(2vp)`
- **THEN** 绘制使用 2vp 圆角

#### Scenario: 状态叠加次序
- **WHEN** 按钮同时处于 focus 与 hover 状态且主题为两者都定义了描边
- **THEN** focus 的描边样式生效，hover 中未冲突属性仍保留

#### Scenario: disabled 优先
- **WHEN** 禁用按钮同时被指针悬停
- **THEN** 使用 disabled 样式而非 hover 样式

### Requirement: 液态玻璃材质描述与回退
系统 SHALL 在主题中提供 `glassSurface` 材质描述（模糊半径、着色 tint、vibrancy、折射、高光、质量档、不透明回退），修饰器 `glass` 将其解析为 `f_gfx` 的 `GlassStyle` 绘制；当应用选项声明减少透明效果或玻璃质量档为关闭时 MUST 使用不透明回退且不抓取背景；主题/应用提供 `opaqueFallback` 时前景文本与关键图标 MUST 保持清晰可读（文本绘制在玻璃之后、不参与模糊）。

#### Scenario: 玻璃描述映射
- **WHEN** 主题 `glassSurface` 设 blur=12、tint 与 quality 为 Low，节点应用 `glass` 修饰器
- **THEN** 绘制产生对应的 `f_gfx` 玻璃指令，参数与主题一致

#### Scenario: 减少透明效果回退
- **WHEN** 应用选项声明减少透明效果
- **THEN** 玻璃区域使用不透明回退色绘制，不产生背景抓取与模糊，诊断中标记回退

#### Scenario: 前景可读
- **WHEN** 玻璃面板内放置 `Text`
- **THEN** 文本在玻璃背景之上绘制且不参与模糊，像素结果中文本颜色未被模糊破坏
