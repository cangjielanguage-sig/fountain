/*
Copyright (c) 2027 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/
package fountain::f_ui.animation

public class AnimationException <: Exception {
    public init(message: String) { super(message) }
}


public enum EasingKind {
    | Linear
    | EaseIn
    | EaseOut
    | EaseInOut
    | CubicBezier(Float64, Float64, Float64, Float64)

    public func toString(): String {
        match (this) {
            case Linear => "Linear"
            case EaseIn => "EaseIn"
            case EaseOut => "EaseOut"
            case EaseInOut => "EaseInOut"
            case CubicBezier(x1, y1, x2, y2) => "CubicBezier(${x1},${y1},${x2},${y2})"
        }
    }
}

public class TransitionSpec {
    public let durationMs: Int64
    public let easing: EasingKind

    public init(durationMs!: Int64 = 200, easing!: EasingKind = EasingKind.EaseInOut) {
        if (durationMs < 0) {
            throw AnimationException("过渡时长不能为负：${durationMs}")
        }
        this.durationMs = durationMs
        this.easing = easing
    }
}

public class SpringSpec {
    public let stiffness: Float64
    public let damping: Float64

    public init(stiffness!: Float64 = 180.0, damping!: Float64 = 20.0) {
        if (stiffness <= 0.0 || damping <= 0.0) {
            throw AnimationException("弹簧参数必须为正")
        }
        this.stiffness = stiffness
        this.damping = damping
    }
}

public class MotionTokens {
    public let fast: TransitionSpec
    public let normal: TransitionSpec
    public let slow: TransitionSpec
    public let easing: EasingKind

    public init(fast!: TransitionSpec = TransitionSpec(durationMs: 120, easing: EasingKind.EaseOut),
        normal!: TransitionSpec = TransitionSpec(durationMs: 200, easing: EasingKind.EaseInOut),
        slow!: TransitionSpec = TransitionSpec(durationMs: 320, easing: EasingKind.EaseInOut),
        easing!: EasingKind = EasingKind.EaseInOut) {
        this.fast = fast
        this.normal = normal
        this.slow = slow
        this.easing = easing
    }
}

public func clamp01(t: Float64): Float64 {
    if (t < 0.0) { 0.0 } else if (t > 1.0) { 1.0 } else { t }
}

/** 计算 CubicBezier 的 y(x)，x/s 采样用牛顿迭代+二分兜底。 */
public func cubicBezierAt(x1: Float64, y1: Float64, x2: Float64, y2: Float64, x: Float64): Float64 {
    if (x1 < 0.0 || x1 > 1.0 || x2 < 0.0 || x2 > 1.0) {
        throw AnimationException("CubicBezier 控制点 x 必须在 [0,1]")
    }
    let tInput = clamp01(x)
    if (tInput <= 0.0) { return 0.0 }
    if (tInput >= 1.0) { return 1.0 }
    let cx = 3.0 * x1
    let bx = 3.0 * (x2 - x1) - cx
    let ax = 1.0 - cx - bx
    let cy = 3.0 * y1
    let by = 3.0 * (y2 - y1) - cy
    let ay = 1.0 - cy - by
    let sampleX: (Float64) -> Float64 = { t: Float64 => ((ax * t + bx) * t + cx) * t }
    let sampleY: (Float64) -> Float64 = { t: Float64 => ((ay * t + by) * t + cy) * t }
    let sampleDX: (Float64) -> Float64 = { t: Float64 => (3.0 * ax * t + 2.0 * bx) * t + cx }
    var t = tInput
    for (_ in 0..8) {
        let err = sampleX(t) - tInput
        if (err > -1e-6 && err < 1e-6) { break }
        let d = sampleDX(t)
        if (d > -1e-6 && d < 1e-6) { break }
        let next = t - err / d
        t = if (next < 0.0) { 0.0 } else if (next > 1.0) { 1.0 } else { next }
    }
    var lo = 0.0
    var hi = 1.0
    for (_ in 0..20) {
        let cur = sampleX(t)
        if (cur > tInput) {
            hi = t
        } else {
            lo = t
        }
        t = (lo + hi) * 0.5
    }
    clamp01(sampleY(t))
}

public func applyEasing(easing: EasingKind, t: Float64): Float64 {
    let x = clamp01(t)
    match (easing) {
        case Linear => x
        case EaseIn => x * x
        case EaseOut => 1.0 - (1.0 - x) * (1.0 - x)
        case EaseInOut => if (x < 0.5) { 2.0 * x * x } else { 1.0 - 2.0 * (1.0 - x) * (1.0 - x) }
        case CubicBezier(x1, y1, x2, y2) => cubicBezierAt(x1, y1, x2, y2, x)
    }
}

public func lerpFloat(a: Float64, b: Float64, t: Float64): Float64 {
    a + (b - a) * clamp01(t)
}
