# qwensvg-document (delta)

## ADDED Requirements

### Requirement: 四类视图并发访问安全

`QwenSvgDocument` 的 `image()` / `video()` / `language()` MUST 支持同一实例被多线程并发只读调用：首次访问的惰性初始化 MUST 通过互斥同步（或在构造期完成）保证不出现 check-then-write 数据竞争、不重复构造多个视图实例或破坏共享字段。`summary()` 间接触发的视图初始化同样适用。

#### Scenario: 并发首次访问

- **WHEN** 多个线程同时对同一个新 `QwenSvgDocument` 调用 `image()`、`video()`、`language()` 与 `summary()`
- **THEN** 所有调用成功返回且同一视图 getter 返回相同行为/内容的视图结果，无异常与数据竞争迹象
- **AND** 后续串行调用返回与并发结果一致的摘要计数
