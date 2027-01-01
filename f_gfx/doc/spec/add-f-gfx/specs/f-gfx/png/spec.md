# Spec Delta

## Purpose

定义 `f_gfx` 的 PNG 编解码能力：为 headless 出图、像素断言、金样对比与图片资源加载提供确定性的编码与受约束的解码，并保证恶意或损坏输入不会导致越界分配或进程崩溃。

## ADDED Requirements

### Requirement: 确定性 PNG 编码

系统 MUST 将 RGBA8、RGB8、灰度 8 位、灰度+Alpha 8 位位图编码为 PNG：写出 PNG 签名、IHDR、IDAT、IEND 与正确 CRC，IDAT 为 zlib 压缩数据（含 Adler-32）；默认每行 filter 0；相同输入两次编码 MUST 得到逐字节相同的输出；编码结果 MUST 可被标准 PNG 解码器与本模块解码器还原。

#### Scenario: RGBA8 往返

- **WHEN** 将含透明与半透明像素的 RGBA8 位图编码后再解码
- **THEN** 解码得到的宽、高与所有像素值与原始位图完全一致

#### Scenario: 确定性输出

- **WHEN** 对同一位图连续编码两次
- **THEN** 两次得到的字节数组完全相同

#### Scenario: RGB8 与灰度编码

- **WHEN** 分别编码 RGB8 与灰度 8 位位图
- **THEN** IHDR 中 color type 分别为 2 与 0，解码后像素值正确

### Requirement: PNG 解码与格式校验

系统 MUST 解码 8 位非隔行 PNG，支持 color type 0（灰度）、2（RGB）、3（索引，含 PLTE 与可选 tRNS）、4（灰度+Alpha）、6（RGBA）；MUST 支持 filter 类型 0–4；MUST 校验 PNG 签名、块 CRC 与 zlib/Adler-32；非法签名、CRC 错误、不支持的位深（除 8 位外）、16 位、隔行、未知关键块或截断数据 MUST 返回可区分错误，不得崩溃或产生垃圾像素。

#### Scenario: filter 类型还原

- **WHEN** 解码使用 Sub/Up/Average/Paeth 过滤行的 PNG
- **THEN** 还原后的像素与编码前一致

#### Scenario: 索引色与透明

- **WHEN** 解码带 PLTE 与 tRNS 的 8 位索引 PNG
- **THEN** 每个像素映射到调色板颜色并应用对应 alpha

#### Scenario: 损坏 CRC

- **WHEN** 篡改 IHDR 或 IDAT 的 CRC 后解码
- **THEN** 返回 CRC 校验错误，不输出部分像素

#### Scenario: 不支持的格式

- **WHEN** 解码 16 位或隔行 PNG
- **THEN** 返回明确的「不支持」错误，不尝试按 8 位误解码

### Requirement: 解码安全上限

解码 MUST 在分配位图前执行安全上限检查：单张图片像素数上限（默认 16M 像素）、单次读取字节数上限（默认 64M 字节）与可配置的累计解码像素预算；宽/高为 0、乘法溢出或超限 MUST 立即拒绝；调用方提供预算时 MUST 扣减并在耗尽后拒绝后续解码。

#### Scenario: 超限尺寸拒绝

- **WHEN** PNG 头部声明 `100000 × 100000`
- **THEN** 在分配任何像素缓冲前返回超限错误

#### Scenario: 累计预算耗尽

- **WHEN** 连续解码多张图片使累计像素超过预算
- **THEN** 后续解码被拒绝，之前已解码结果不受影响

#### Scenario: 截断数据

- **WHEN** 输入在 IDAT 中途截断
- **THEN** 返回明确错误，不崩溃

### Requirement: 与位图互转及错误语义

解码结果 MUST 统一为目标位图类型（RGBA8，或保留原始灰度/RGB 后按需转换），编码入口 MUST 接受同一类型；错误 MUST 以模块异常/错误结果返回并带可读原因，不吞错；正常路径 MUST 不分配与图片尺寸不成比例的临时内存。

#### Scenario: 解码转 RGBA8

- **WHEN** 解码 RGB8 或灰度 PNG 后请求 RGBA8 位图
- **THEN** 各像素 RGB 正确且 alpha 为 255

#### Scenario: 错误可读

- **WHEN** 解码非 PNG 数据
- **THEN** 返回包含签名错误的明确信息，而不是空位图
