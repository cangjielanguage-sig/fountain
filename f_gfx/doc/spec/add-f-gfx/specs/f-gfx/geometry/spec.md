# Spec Delta

## Purpose

定义 `f_gfx` 及后续 `f_ui` / `f_view` 共用的几何基础：强类型长度与角度单位、二维/三维数学类型、仿射变换、包围盒、颜色，以及可绘制路径的构建、扁平化与包围盒计算。

## ADDED Requirements

### Requirement: 强类型长度与角度单位

系统 MUST 提供逻辑像素 `vp`、物理像素 `px`、字体像素 `fp` 三种长度单位和 `deg` / `rad` 两种角度单位，并禁止在公共 API 中仅以裸 `Float64` 表达长度或角度。`vp` 到 `px` MUST 按设备像素比 `dpr` 换算，`fp` 到 `vp` MUST 按字体缩放 `fontScale` 换算；同单位支持加减和标量乘除。

#### Scenario: DPR 与字体缩放换算

- **WHEN** 将 `100.vp` 在 `dpr = 2.0` 下换算为 `px`
- **THEN** 结果为 `200.px`

#### Scenario: 字体缩放

- **WHEN** 将 `16.fp` 在 `fontScale = 1.5` 下换算为 `vp`
- **THEN** 结果为 `24.vp`

#### Scenario: 角度互转

- **WHEN** 将 `180.deg` 转为 `rad`
- **THEN** 结果为 π（允许浮点误差）

#### Scenario: 同单位运算

- **WHEN** 计算 `10.vp + 5.vp * 2`
- **THEN** 结果为 `20.vp`，类型仍为长度单位

### Requirement: 二维几何与仿射变换

系统 MUST 提供 `Point2`、`Vec2`、`Rect`、`Transform2D` 与 `Color`：`Transform2D` 支持平移、缩放、旋转与组合，点/矩形变换与逆变换结果可验证；奇异矩阵的逆变换 MUST 明确失败或返回不存在，不得产生 `NaN` 坐标；`Rect` MUST 支持并集、交集、包含与规范化（交换负宽高）。

#### Scenario: 组合变换

- **WHEN** 先将 `(1, 0)` 旋转 90° 再平移 `(10, 0)`（按文档约定的组合顺序）
- **THEN** 结果为 `(10, 1)`

#### Scenario: 奇异矩阵逆变换

- **WHEN** 对缩放为 `(0, 0)` 的变换求逆并作用于点
- **THEN** 返回失败/不存在，不产生 `NaN`

#### Scenario: 负宽高矩形规范化

- **WHEN** 用 `x=10, y=10, width=-4, height=-4` 构造矩形
- **THEN** 规范化为 `(6, 6, 4, 4)`

### Requirement: 三维数学基础

系统 MUST 提供 `Point3`、`Vec3`、`Mat4`、`Quaternion`、欧拉角、`Color`、`BoundingBox`、`Sphere`、`Plane`、`Ray`、`Frustum`，全部为纯仓颉实现。四元数与欧拉角 MUST 可往返转换（万向锁奇异点除外）；`Mat4` MUST 支持乘法、求逆、点/向量变换；`Frustum` MUST 支持由投影/视图矩阵构造并判断点/包围盒是否相交。

#### Scenario: 欧拉角与四元角往返

- **WHEN** 将非奇异欧拉角转为四元角后再转回欧拉角
- **THEN** 三个角度与原始值误差在 1e-6 rad 内

#### Scenario: 矩阵变换点

- **WHEN** 用只含平移 `(1, 2, 3)` 的 `Mat4` 变换点 `(4, 5, 6)`
- **THEN** 结果为 `(5, 7, 9)`

#### Scenario: 视锥可见性

- **WHEN** 用透视相机矩阵构造 `Frustum` 并测试位于相机前方与后方的点
- **THEN** 前方点相交，后方点不相交

### Requirement: 路径构建与扁平化

系统 MUST 提供 `Path`，支持多子路径的 `moveTo` / `lineTo` / 二次贝塞尔 / 三次贝塞尔 / 圆弧 / 闭合；`flatten(tolerance)` MUST 把路径转为折线点列，默认屏幕空间容差取自约 `0.25–0.5 px` 的约定；支持 `bounds()`（空路径返回不存在）、`transform(Transform2D)` 与 `isEmpty()`。空路径、重复 moveTo、零长度线段等退化输入 MUST 不崩溃。

#### Scenario: 直线路径扁平化

- **WHEN** 构造 `moveTo(0,0) → lineTo(10,0)` 并扁平化
- **THEN** 点列为 `[(0,0), (10,0)]`

#### Scenario: 曲线自适应细分

- **WHEN** 将一条三次贝塞尔曲线分别按容差 `0.5 px` 与 `0.1 px` 扁平化
- **THEN** 后者段数不少于前者，且所有线段到原曲线的最大误差不超过各自容差

#### Scenario: 空路径包围盒

- **WHEN** 对未包含任何子路径的 `Path` 调用 `bounds()`
- **THEN** 返回不存在（`None`），不抛异常

#### Scenario: 多子路径闭合

- **WHEN** 构造两个子路径，其中一个调用 `close()`
- **THEN** 扁平化结果保留子路径边界，闭合子路径的首尾点重合

### Requirement: 颜色与透明运算

系统 MUST 提供 `Color`（RGBA 浮点与 8 位整数互转、alpha 修改、lerp）并保证分量裁剪到合法范围；透明色与 alpha 混合的基础运算结果 MUST 可验证（如 `alpha=0` 完全透明、`alpha=1` 完全不透明）。

#### Scenario: 8 位与浮点互转

- **WHEN** 将 `rgba(255, 128, 0, 255)` 转为 `Color` 再转回 8 位
- **THEN** 各分量与原始值一致

#### Scenario: 插值端点

- **WHEN** 对红与蓝执行 `lerp(0.0)` 与 `lerp(1.0)`
- **THEN** 分别得到红与蓝本身
