# Spec Delta: f-ui/widgets

## ADDED Requirements

### Requirement: @Widget 宏语法糖
系统 SHALL 在 `fountain::f_ui.macros` 提供 `@Widget` 注解宏：对省略返回类型的函数声明注入 `: Widget` 返回类型，并把单表达式函数体转换为返回该表达式；宏对非函数声明或缺失函数体 MUST 报诊断错误。

#### Scenario: 省略返回类型与 return
- **WHEN** 使用 `@Widget public func Badge(label: String) { Text(label) }` 并构建含该调用的 UiApp
- **THEN** 代码通过编译，Badge 返回 Text 控件并正常渲染/导出语义
