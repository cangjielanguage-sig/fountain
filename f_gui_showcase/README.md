# f_gui_showcase

跨平台（Linux / Windows / HarmonyOS PC / wasm）的 `f_ui` 控件总览界面定义：`ShowcaseModel` + `buildShowcase(model, widthVp, heightVp)`。

- 覆盖控件：`Text`、`Button`、`TextField`、`TextArea`、`Checkbox`、`Switch`、`Slider`、`Image`、`Canvas`、`Tabs`、`Accordion`、`BladeView`、`Tree`、`List`、`TableView`、`ProgressBar`、`Radio`、`ScrollView` 风格布局、`Dialog`、`Menu`、`Tooltip`、`Stack`、`Row`/`Column`。

`buildShowcase(model, widthVp, heightVp, dark: true)` 切换为深色配色（`ShowcasePalette.dark()`，页面/卡片/文字/输入框/对话框/菜单同步变暗）；原生启动器配合 `Theme.dark()` 传 `--dark` 或设置 `FOUNTAIN_SHOWCASE_THEME=dark`。
- 原生运行：见 `f_gui_showcase_app`；wasm 运行：见 `f_view_wasm/demo/showcase.html`。
