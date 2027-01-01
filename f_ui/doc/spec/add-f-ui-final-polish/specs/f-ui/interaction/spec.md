# Spec Delta: f-ui/interaction

## Purpose

补充变换后命中测试与 Tooltip hover 自动探测契约。

## ADDED Requirements

### Requirement: 变换后命中测试
系统 SHALL 让 `UiApp.hitTest`、指针点击/拖拽派发、Tooltip hover 与 `dispatchControlPointer` 使用节点绘制变换（平移/缩放/绕中心旋转）的逆变换把指针映射到节点局部坐标后再判定命中；变换后的按钮/控件 MUST 在视觉位置可命中，原布局位置 MUST NOT 命中该控件。

#### Scenario: 平移与旋转后的点击命中
- **WHEN** 一个 40×20 的按钮应用 `translateX=50, translateY=30`，以及一个 40×10 的按钮应用 `rotateDeg=90`
- **THEN** 在平移后的视觉区域点击命中并触发按钮回调，在原布局位置点击不命中该按钮；旋转后的竖条区域命中该按钮，旋转前的矩形角不命中

### Requirement: Tooltip hover 自动探测
系统 SHALL 支持 `Tooltip(show, message, delayMs, hover: Bool)`：当 `hover=true` 且 `show=false` 时，指针悬停触发区后按 `delayMs` 计时自动显示 Tooltip，移出触发区 MUST 立即取消计时并隐藏，按下指针 MUST 隐藏且指针留在触发区内不重新出现，移出后再次悬停 MUST 重新计时；受控 `show=true` 的模式 MUST 保持原有延迟与边缘避让行为；`UiApp.tooltipShown(path)` 查询两种来源的统一可见性。

#### Scenario: hover 延迟显示、移出取消与按下隐藏
- **WHEN** 启用 hover 的 Tooltip（delayMs=200）指针移入触发区并推进时钟 100ms、再移出；随后重新移入并推进 250ms，按下指针后再推进 300ms；最后移出并重新移入推进 250ms
- **THEN** 首次 100ms 时不可见且移出后计时清零；第二次 250ms 后可见；按下后立即不可见且指针留在触发区时保持不可见；移出再移入并等待后再次可见
