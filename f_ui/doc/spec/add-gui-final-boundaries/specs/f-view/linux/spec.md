# Spec Delta: f-view/linux

## ADDED Requirements

### Requirement: Linux AT-SPI D-Bus 桥连接与导出
系统 SHALL 在 Linux 目标提供 `AtspiBridge`：经 `libdbus-1.so.3` 动态绑定连接会话总线，通过 `org.a11y.Bus.GetAddress` 获取无障碍总线（失败回退会话总线），注册唯一总线名并向 `org.a11y.atspi.Registry` 发送 `org.a11y.atspi.Socket.Embed`，导出根对象 `/org/a11y/atspi/accessible/root` 及按语义树索引的子对象。

#### Scenario: 协议级查询语义树
- **WHEN** 在私有 D-Bus 会话中创建 `AtspiBridge` 并 `updateSemantics` 提交含 Button/Text 的语义节点树，客户端向桥的根对象调用 `GetChildren`、`GetChildAtIndex`、`Properties.Get(Name/Role/ChildCount)`、`GetRoleName`、`GetState`、`GetExtents` 与 `GetParent`
- **THEN** 根返回子节点 `(busName, path)` 列表；子节点名称、角色名、子节点数、启用/可见状态位与语义节点一致；`GetExtents` 返回节点边界；父路径指向根对象；`Ping` 返回空响应

### Requirement: AT-SPI 方法、属性与事件
系统 SHALL 响应 `org.freedesktop.DBus.Properties.Get/GetAll`（Name、Description、ChildCount、Role、Interfaces、States）、`org.a11y.atspi.Accessible`（GetChildAtIndex/GetChildren/GetName/GetParent/GetRole/GetRoleName/GetState/GetInterfaces/GetAttributes/GetChildCount）、`org.a11y.atspi.Component.GetExtents`、`org.freedesktop.DBus.Introspectable.Introspect` 与 `org.freedesktop.DBus.Peer.Ping`；`updateSemantics(nodes)` 重建对象树，`announce(text)` 发送 `org.a11y.atspi.Event.Object` 的 Announcement 信号。

#### Scenario: 障碍时回退与能力声明
- **WHEN** `libdbus-1` 缺失或总线连接失败；或桥连接成功时查询 `supportsNativeAnnounce()`
- **THEN** 连接失败时桥标记不可用且不抛异常，X11 属性桥保持工作；连接成功时 `supportsNativeAnnounce()==true` 且 `announce(text)` 发出 Announcement 信号
