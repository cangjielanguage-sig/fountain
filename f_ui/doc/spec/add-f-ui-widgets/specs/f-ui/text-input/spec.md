# Spec Delta: f-ui/text-input

## Purpose

定义 `TextField` / `TextArea` 的文本编辑内核（光标、选区、键盘与鼠标编辑）、输入法预编辑与提交语义，以及系统剪贴板复制/剪切/粘贴契约。

## ADDED Requirements

### Requirement: 字符集支持（charset4cj，默认 UTF-8）
系统 SHALL 在 `f_ui` 提供基于 `charset4cj` 的 `TextCodec`（`encodeText(text, charset)`、`decodeText(bytes, charset)`、`charsetForName(name)`），默认字符集为 `Charsets.UTF8`；支持 UTF-8/UTF-16/UTF-32、GBK、GB18030、BIG5、EUC-KR、Shift_JIS、EUC-JP、ISO-2022-JP 与单字节字符集；不支持/非法字节 MUST 转为可判别 `UiException` 或降级替换策略；`TextField`/`TextArea` 的字节级交换（剪贴板字节、拖拽字节负载等）使用所选 `charset`（默认 UTF-8）。

#### Scenario: 默认 UTF-8 与显式字符集
- **WHEN** 未指定字符集编码 "中文" 再解码，或用 `GBK` 编码/解码同一文本
- **THEN** 默认按 UTF-8 编解码并往返一致；GBK/GB18030/Shift_JIS 等 charset 往返正确

#### Scenario: 未知字符集与非法字节
- **WHEN** 传入未知字符集名或非法编码字节
- **THEN** `charsetForName` 返回 None，编解码抛出可判别 `UiException`（或按替换策略返回替换字符）且不崩溃

### Requirement: 光标、选区与键盘编辑
系统 SHALL 为可编辑文本维护光标与选区（采用 UTF-8 字节偏移，移动与删除落在 rune/字素边界）：方向键移动、Shift+方向键扩选、Home/End 行首行尾、Backspace/Delete 删除选中或相邻字符、Ctrl/Cmd+A 全选；鼠标按下定位光标、拖动扩选、双击选词不进入首版。

#### Scenario: 输入与删除
- **WHEN** `TextField` 初始值为 "abc"、光标在末尾，输入 "d" 后按 Backspace
- **THEN** 值依次为 "abcd" 与 "abc"，`onChange` 各收到一次

#### Scenario: 扩选并替换
- **WHEN** 在 "abcd" 中从末尾 Shift+Left 选中 "d"，再输入 "x"
- **THEN** 选区被替换为 "x"，值为 "abcx"，光标位于新字符后

#### Scenario: rune 边界
- **WHEN** 值包含中文或 emoji 并按一次 Backspace
- **THEN** 完整删除一个 rune（不产生非法 UTF-8 字节）

### Requirement: 鼠标选区与光标定位
系统 SHALL 根据点击坐标经文本测量定位最近字符边界；按下拖动形成选区间并在指针抬起后保留选区；点击控件外或失焦时清除选区但不未经确认修改文本值。

#### Scenario: 拖动选区
- **WHEN** 在 `TextArea` 某行从字符 1 拖到字符 4
- **THEN** 选区为 `[1,4)`，选区内绘制高亮，按 Ctrl/Cmd+C 复制对应文本

### Requirement: IME 预编辑与提交
系统 SHALL 支持输入法事件：`ImePreedit(text, cursorLen)` 在光标位置显示预编辑文本但不写入模型与 `onChange`；`ImeCommit(text)` 以提交文本替换/插入并更新模型；`ImeCancel()` 清除预编辑不修改值；编辑控件聚焦时向平台提供光标矩形，失焦时结束组合。

#### Scenario: 组合中输入不写回
- **WHEN** 输入法发送 `ImePreedit("ni", 2)`，之后发送 `ImeCommit("你")`
- **THEN** 预编辑期间 `value` 不变，提交后 `value` 追加 "你" 且 `onChange` 触发一次

#### Scenario: 取消组合
- **WHEN** 收到 `ImePreedit("abc", 3)` 后收到 `ImeCancel()`
- **THEN** 预编辑文本消失，值保持组合前内容

### Requirement: 剪贴板复制、剪切与粘贴
系统 SHALL 在编辑控件内响应 Ctrl/Cmd+C、X、V：复制/剪切当前选区文本，粘贴以剪贴板文本替换选区或插入光标处；`password` 控件复制走明文或受保护策略（设计选定：复制仍写真实文本，UI 掩码）；只读控件只允许复制；无选区时复制为空操作；粘贴/复制通过平台服务并将失败计入诊断；字节级剪贴板交换按控件 `charset`（默认 UTF-8，经 `TextCodec`）编解码。

#### Scenario: 复制粘贴
- **WHEN** 选区为 "hello" 按 Ctrl+C，移动到末尾按 Ctrl+V
- **THEN** 平台剪贴板写入 "hello"，值变为 "…hello" 末尾追加

#### Scenario: 剪切与只读
- **WHEN** 在可编辑控件选区按 Ctrl+X，或在 `readOnly=true` 控件按 Ctrl+X
- **THEN** 前者删除选区并写入剪贴板；后者不修改值且不写剪贴板

### Requirement: 平台剪贴板与 IME 服务接口
系统 SHALL 在 `f_view_core` 定义可选接口 `PlatformClipboard`（`readText(): Option<String>`、`writeText(text): Bool`）与 `PlatformIme`（`startIme(cursorRect)`、`updateImeCursor(cursorRect)`、`stopIme()`），驱动按能力实现；`PlatformInfo` 能力位与实现保持一致；无实现的平台/驱动 MUST 安全返回 None/false 且有进程内剪贴板回退或计数诊断，不抛出未捕获异常。

#### Scenario: 剪贴板能力探测
- **WHEN** 驱动未实现 `PlatformClipboard` 或 `supportsClipboard=false`
- **THEN** 编辑控件复制/粘贴不崩溃，失败计数增加或使用进程内回退

#### Scenario: IME 光标同步
- **WHEN** 焦点从 TextField A 移到 TextArea B
- **THEN** A 调用 `stopIme()`，B 调用 `startIme(cursorRect)` 并在光标位置变化时调用 `updateImeCursor`
