# Spec Delta: f-ui/interaction

## Purpose

定义鼠标文本选区、滚轮与滚动条交互、浮层（overlay）基础设施与菜单键盘/外部关闭的契约。

## ADDED Requirements

### Requirement: 文本控件鼠标选区
系统 SHALL 在 `TextField`/`TextArea` 的指针按下时按指针 x 近似映射为 UTF-8 rune 边界索引并设置光标与选区锚点，按住移动时更新光标（保持锚点）形成选区，抬起结束拖动；字符输入/删除按当前选区替换。

#### Scenario: 点击与拖选
- **WHEN** 在 "abcdef" 的 TextField 上点击第 3 字符前并输入 "X"，再拖选 [1,4) 并输入 "Z"
- **THEN** 依次得到 "abcXdef" 与 "aZef"

### Requirement: 滚轮、滚动条与无控制器滚动
系统 SHALL 提供 `WheelEvent` 与 `UiApp.dispatchWheel`，滚轮命中节点后沿祖先查找 `ScrollView`/`List`/`TableView` 并按 `deltaY * 40vp` 滚动；`ViewSession` MUST 将平台轮事件转发为 `WheelEvent` 并累加 `wheelEventsDispatched`；无 `ScrollController` 的 `ScrollView` MUST 通过节点内部偏移支持滚轮与键盘 PageUp/PageDown/Home/End；内容超出视口时可滚动节点 MUST 绘制滚动条轨道与滑块。

#### Scenario: 滚轮与键盘滚动
- **WHEN** 对 10 行内容的 ScrollView（高 80vp）发送 `deltaY=1` 滚轮事件再聚焦后按 PageDown
- **THEN** 首个按钮 y 坐标上移、偏移单调增加，右边缘出现非透明滚动条像素

#### Scenario: List 滚轮与 10k 基准
- **WHEN** 对 100 项 List 发送 `deltaY=1` 滚轮后点击可视区第一行
- **THEN** 偏移约 40px 且命中滚动后的第 2 项；10,000 项 List 滚动帧中位数满足 6ms 预算

### Requirement: 浮层基础设施与模态语义
系统 SHALL 将打开的 `Dialog`/`Menu`/`Tooltip` 在根内容之上通过独立 overlay 通道绘制；存在打开的 `Dialog` 时 MUST 先绘制全视口半透明遮罩、拦截遮罩区域内的指针事件、将 Tab 焦点限制在对话框子树内并在关闭后归还打开前焦点；`Dialog` MUST 支持 `content` 子控件并在对话框内容区内布局；`Menu` MUST 支持方向键切换高亮、Enter 选择、Esc 与点击外部关闭；Esc MUST 关闭最上层模态对话框。

#### Scenario: 模态遮罩、焦点陷阱与归还
- **WHEN** 背景按钮获得焦点后打开带 OK 按钮的 Dialog，连续 Tab、点击背景按钮、点击 OK、按 Esc
- **THEN** 焦点仅在 OK 上循环、背景点击被拦截、OK 点击生效、遮罩像素变暗、关闭后焦点回到背景按钮

#### Scenario: 菜单键盘与外部点击
- **WHEN** 打开 Menu 后按 Tab 聚焦、ArrowDown、Enter；再重新打开并点击菜单外区域
- **THEN** Enter 选择高亮项并关闭；外部点击触发关闭回调
