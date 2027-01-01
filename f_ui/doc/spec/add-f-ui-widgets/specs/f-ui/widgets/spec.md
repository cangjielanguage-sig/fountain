# Spec Delta: f-ui/widgets

## Purpose

定义新增输入、媒体、集合、导航与浮层控件的声明式 API、渲染与交互契约，并覆盖 `Tabs`、`Tree`、`Accordion`、`BladeView` 与虚拟化集合视图。

## ADDED Requirements

### Requirement: 文本输入控件
系统 SHALL 提供 `TextField(value, onChange, onSubmit, placeholder, readOnly, maxLength, password)` 与 `TextArea(value, onChange, placeholder, rows, readOnly, maxLength)` 控件工厂；点击获得焦点并显示光标，`TextField` 单行、`TextArea` 多行（Enter 换行，可选提交快捷键），`maxLength` 截断输入，`password` 以掩码显示且复制/剪贴板仍按真实文本处理，`readOnly` 禁止编辑但仍可选区和复制。

#### Scenario: TextField 输入与提交
- **WHEN** 聚焦 `TextField` 并输入字符、按 Enter
- **THEN** `onChange` 收到更新后的值，`onSubmit` 收到当前值；值为受控重新渲染后光标保持在末尾

#### Scenario: TextArea 多行与长度限制
- **WHEN** 在 `TextArea(maxLength: 5)` 输入超过 5 个字符并输入换行
- **THEN** 值最多保留 5 个字符，换行纳入值且光标随内容移动

#### Scenario: 只读与密码
- **WHEN** 控件 `readOnly=true` 或 `password=true`
- **THEN** 只读时编辑键不改变值；密码时绘制为掩码且 `value` 回调仍为原文

### Requirement: 选择与数值控件
系统 SHALL 提供 `Checkbox(checked, label, onChange, enabled)`、`Switch(checked, onChange, enabled, label)` 与 `Slider(value, min, max, step, onChange, enabled, label)`；支持鼠标点击、键盘 Space/Enter 切换以及 Slider 的方向键/Home/End 步进与拖动，禁用态不触发回调。

#### Scenario: Checkbox 与 Switch 切换
- **WHEN** 点击或聚焦后按 Space 切换 Checkbox/Switch
- **THEN** `onChange` 收到取反后的布尔值；`enabled=false` 时不触发

#### Scenario: Slider 步进与范围
- **WHEN** Slider 调整值超过 `[min, max]` 或按 `step` 不整除
- **THEN** 值被钳制到范围并按 step 对齐，拖动期间持续回调

### Requirement: 图片控件
系统 SHALL 提供 `Image(bitmap: Bitmap, fit: ImageFit, alt: String, modifier)`，按 `Cover/Contain/Fill/None` 适配约束盒绘制并保持宽高比规则；缺少位图或空位图时绘制占位并暴露 `alt` 语义标签。

#### Scenario: Image 适配模式
- **WHEN** 320×200 位图放入 100×100 约束盒并分别使用 Contain 与 Cover
- **THEN** Contain 等比缩放并留边，Cover 填满并裁剪超出部分

### Requirement: 滚动容器与虚拟化集合
系统 SHALL 提供 `ScrollView`、`List`、`TableView`；`ScrollView` 支持纵向/横向滚动与 `ScrollController`（滚动到偏移/索引、读取当前偏移）；`List` 与 `TableView` 按稳定 key 维护项身份，只物化可见区与缓冲行，支持选择回调、滚动条指示与滚动位置保持。

#### Scenario: 万行列表只物化可见项
- **WHEN** `List` 绑定 10,000 项并滚动到中部
- **THEN** 仅构建/布局/绘制视口内及缓冲行，`onSelect` 返回选中项 key 且滚动偏移可读

#### Scenario: TableView 列与行选择
- **WHEN** `TableView` 有 3 列并点击第 5 行
- **THEN** 表头按列宽绘制，第 5 行高亮且回调给出其 key

#### Scenario: ScrollController 定位
- **WHEN** 调用 `ScrollController.scrollToIndex(500)` 后驱动一帧
- **THEN** 视口定位到第 500 项附近且 `offset()` 返回非负偏移

### Requirement: 导航与折叠控件
系统 SHALL 提供 `Tabs`、`Tree`、`Accordion` 与 `BladeView`：`Tabs` 按选中 key 切换内容并支持方向键切换；`Tree` 以节点 key 展开/折叠/选择并支持键盘导航；`Accordion` 支持单展开/多展开；`BladeView` 按 Windows Community Toolkit 刀片视图语义水平排列 `BladeItem` 面板并支持逐层展开、自动折叠阈值与水平滚动导航。

#### Scenario: Tabs 切换
- **WHEN** 用户点击或按方向键切换 `Tabs`
- **THEN** 选中 key 更新、内容区只显示选中项内容并触发 `onSelect`

#### Scenario: Tree 展开与选择
- **WHEN** 在 `Tree` 中展开父节点并选择子节点
- **THEN** `onToggle` 报告展开 key，`onSelect` 报告子节点 key，折叠后子节点从可见行移除

#### Scenario: Accordion 单展开
- **WHEN** `Accordion(allowMultiple=false)` 依次点击两个不同 section 标题
- **THEN** 仅后点击的 section 展开，前一个自动收起

### Requirement: BladeView 刀片视图
系统 SHALL 提供 `BladeView(items: Array<BladeItem>, autoCollapseCountThreshold, onOpen, onClose, onActiveChange)`：`BladeItem(key, header, content, isOpen, widthVp)` 以水平序列排布，点击标题或调用 open(key) 展开该刀片（可自动关闭当前激活刀片并打开下一个，实现逐层深入），支持水平滚动；当同时打开的刀片数超过 `autoCollapseCountThreshold`（>0）时 MUST 自动折叠最早打开的刀片直至数量满足阈值；阈值 <= 0 或未设置时不自动折叠。

#### Scenario: 水平刀片与逐层深入
- **WHEN** BladeView 有 3 个 BladeItem，用户点击第 2 个标题再点击第 3 个标题
- **THEN** 面板按水平方向排布/发生水平滚动，第 2、3 个刀片依次打开并给出 onOpen/onActiveChange 回调，已打开面板内容可见

#### Scenario: AutoCollapseCountThreshold 自动折叠
- **WHEN** `autoCollapseCountThreshold=2` 且已有 2 个打开刀片时再打开第 3 个
- **THEN** 最早打开的刀片被自动折叠（onClose 回调），打开数量回落到 2

#### Scenario: 折叠与关闭
- **WHEN** 点击已打开刀片标题的折叠/关闭区域或调用 close(key)
- **THEN** 该刀片收起、布局/水平滚动尺寸更新并触发 onClose；onActiveChange 报告新的活动刀片或 none

### Requirement: 浮层控件
系统 SHALL 提供 `Dialog`、`Menu`、`Tooltip` 浮层：`Dialog` 打开时渲染模态遮罩、拦截背景事件、限制焦点在对话框内并在关闭时归还打开前焦点；`Menu` 锚定触发控件并在选择/外部点击/Esc 时关闭；`Tooltip` 在 hover 或 focus 延迟后显示并在移出/失焦或超时后隐藏，自动避让视口边缘。

#### Scenario: Dialog 焦点陷阱与归还
- **WHEN** 从按钮打开 Dialog 并按 Tab 越过最后一个可聚焦元素，再按 Esc 关闭
- **THEN** Tab 焦点在对话框内循环，关闭后焦点回到原按钮且背景按钮不响应点击

#### Scenario: Menu 选择与外部关闭
- **WHEN** 打开 Menu 后用方向键选中某项按 Enter，或点击外部
- **THEN** 分别触发 `onSelect`/`onOpenChange(false)` 且浮层从绘制树移除

#### Scenario: Tooltip 延迟与避让
- **WHEN** 悬停在靠近右边缘的控件上超过 `delayMs`
- **THEN** Tooltip 在延迟后显示并左移以避免超出视口，移出后隐藏
