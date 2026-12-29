/*
Copyright (c) 2026 WuJingrun（吴京润）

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
package fountain::f_jit.runtime

import std.reflect.FunctionTypeInfo
import fountain::f_jit.base.LocalType
import fountain::f_jit.base.SignatureRegistry
import fountain::f_jit.base.TypeNames

/**
 * 宿主闭包签名编码（m2 §1/§4）—— 参数 LocalType 序列 + 返回 LocalType。
 *
 * **值语义**：两个只读字段，构造后不变；`validate` 判定 T/R 是否落在 M2 的合法集
 * `0–8、10、11、14`（12 内部闭包、13 宿主闭包在签名里一律不合法——禁高阶）。
 */
public class SignatureDescriptor {
    public let params: Array<UInt16>
    public let ret: UInt16

    /**
     * 14 位置的**具体类名**（与 `params` 等长，非 14 位置为空串）。
     *
     * 只带码无法区分 `(User) -> R` 与 `(Order) -> R`；反射验签按 `TypeInfo.name` 逐字比对，
     * 类名为空表示「只比大类」。
     */
    public let paramNames: Array<String>

    /** 返回值的具体类名（`ret != 14` 时为空串）。 */
    public let retName: String

    public init(params: Array<UInt16>, ret: UInt16, paramNames!: Array<String> = Array<String>(),
        retName!: String = '') {
        var copy = Array<UInt16>(params.size, repeat: 0)
        var i = 0
        while (i < params.size) {
            copy[i] = params[i]
            i = i + 1
        }
        this.params = copy
        this.ret = ret
        this.paramNames = paramNames.clone()
        this.retName = retName
    }

    /**
     * 签名合法性：每个 T 与 R 都必须是具体非函数类型。
     *
     * 合法集 = `0–8`（值型 + 句柄型 + Regex）、`10`、`11`（List/Map）、`14`（HostObject）；
     * `12`（内部闭包）/`13`（宿主闭包）以及 `15+` 一律拒绝。
     */
    public func validate(): Bool {
        for (t in this.params) {
            if (!SignatureDescriptor.isLegalCode(t)) {
                return false
            }
        }
        SignatureDescriptor.isLegalCode(this.ret)
    }

    /** `T/R` 合法码（m2 §3「0–8/10–11/14」+ m3 §11「JSON 码 16–19 零注册」）。 */
    public static func isLegalCode(t: UInt16): Bool {
        (t <= LocalType.RANGE) || (t == LocalType.LIST) || (t == LocalType.MAP) ||
            (t == LocalType.HOST_OBJECT) || (t >= LocalType.JSON_VALUE && t <= LocalType.JSON_NULL)
    }
}

/**
 * 宿主闭包验签（m2 §4）—— **纯静态工具类**：只有静态函数，无实例、无构造、无状态。
 *
 * 判定面 = 函数类型子类型：
 *
 * ```
 * 函数类型子类型：(U1..Un) -> S <: (T1..Tn) -> R  ⇔  ∀i. Ti <: Ui  ∧  S <: R
 * ```
 *
 * 参数侧逐位独立（逆变）、返回侧独立（协变），故「元数 ∥ 逐位 ∥ 返回」的合取与整体判定
 * 结果逐位一致。**实现**：当前 SDK 下对函数值写 `is (Nothing) -> Any` / `is (Nothing) -> Int64`
 * 等运行期判定会把合法闭包误判为 false（含值返回与 `Any` 位置的函数类型 `is` 语义不可靠），
 * 故验签经 `FunctionTypeInfo.of` 取真实形参/返回类型名，再按「形参逆变、返回协变」比对，
 * 不依赖运行期函数类型 `is`。
 *
 * **支持面**：元数 0–2（M2 宿主回调的交付面）。>2 ⇒ `None`（由 Marshal 转 19），
 * 不进入「验签通过、转发才失败」的分裂状态。
 */
public class SignatureVerifier {
    private init() {}

    /**
     * **反射验签**：用 `FunctionTypeInfo` 取出宿主函数值的真实签名，与声明逐位比对。
     *
     * 与 `verify` 的区别：`verify` 只覆盖 0–2 元、14 位置不校验具体类、形参额外放行 `Any`
     * 宽类型；本函数元数不受限，且 14 位置按类名逐字比对（GAP-04/05）。
     */
    public static func verifyReflective(value: Any, declared: SignatureDescriptor):
        ?SignatureDescriptor {
        if (!declared.validate()) {
            return None
        }
        let ti = try {
            FunctionTypeInfo.of(value)
        } catch (e: Exception) {
            return None
        }
        let n = declared.params.size
        if (Int64(ti.parameters.size) != n) {
            return None
        }
        // 类名数组允许缺省（老调用点只给码）：缺省时视为「所有位置只比大类」。
        let namesAligned = declared.paramNames.size == n
        var i = 0
        while (i < n) {
            let p = ti.parameters[i]
            let expected = if (namesAligned) {
                declared.paramNames[i]
            } else {
                ''
            }
            if (!SignatureVerifier.componentMatches(p.name, declared.params[i], expected, false)) {
                return None
            }
            i = i + 1
        }
        if (!SignatureVerifier.componentMatches(ti.returnType.name, declared.ret,
            declared.retName, true)) {
            return None
        }
        declared
    }

    /**
     * 单个分量比对：码必须一致；14 位置若给了类名，则要求类型名逐字相等。
     *
     * **返回位置另按协变放行 `Nothing`**：`{ x => throw ... }` 的推断返回类型是 `Nothing`，
     * 它是任意 `R` 的子类型，赋给 `(Int64) -> Int64` 合法。逐字比对若不放行，会把
     * 「总是抛异常的宿主函数」误判为签名不符（T31/T60 的既有用例正是这种写法）。
     */
    private static func componentMatches(actualName: String, code: UInt16,
        expectedName: String, isReturn: Bool): Bool {
        if (isReturn && actualName == 'Nothing') {
            return true
        }
        if (TypeNames.codeOf(actualName) != code) {
            return false
        }
        if (code == LocalType.HOST_OBJECT && expectedName != '') {
            return actualName == expectedName
        }
        true
    }

    /** 验签：不符 ⇒ `None`；通过 ⇒ 新描述符（由调用方写入句柄条目）。 */
    public static func verify(value: Any, declared: SignatureDescriptor): ?SignatureDescriptor {
        if (!declared.validate()) {
            return None
        }
        let n = declared.params.size
        if (n > 2) {
            return None
        }
        let ti = try {
            FunctionTypeInfo.of(value)
        } catch (e: Exception) {
            return None
        }
        if (Int64(ti.parameters.size) != n) {
            return None
        }
        var i = 0
        while (i < n) {
            if (!SignatureVerifier.verifyParamMatches(ti.parameters[i].name, declared.params[i])) {
                return None
            }
            i = i + 1
        }
        if (!SignatureVerifier.verifyRetMatches(ti.returnType.name, declared.ret)) {
            return None
        }
        SignatureDescriptor(declared.params, declared.ret)
    }

    /**
     * 旧式验签的实参逆变判定：`Any` 形参接受任意声明；14 位置不校验具体类（与旧 `paramMatches`
     * 口径一致）；其余按类型名 → 码精确比对。
     */
    private static func verifyParamMatches(actualName: String, code: UInt16): Bool {
        if (code == LocalType.HOST_OBJECT) {
            return true
        }
        if (actualName == 'Any') {
            return true
        }
        TypeNames.codeOf(actualName) == code
    }

    /** 旧式验签的返回协变判定：`Nothing` 返回放行；`Any` 返回不放行；其余按类型名 → 码比对。 */
    private static func verifyRetMatches(actualName: String, code: UInt16): Bool {
        if (actualName == 'Nothing') {
            return true
        }
        if (actualName == 'Any') {
            return false
        }
        TypeNames.codeOf(actualName) == code
    }

    /**
     * 条目级缓存：**只收条目**（不做对象 → 条目定位）。
     *
     * 缓存 = 条目字段的存在性：已验签 ⇒ `Some(sig)`；未验签 ⇒ `None`。
     */
    public static func cached(entry: HostCallback): ?SignatureDescriptor {
        entry.sig
    }
}

/**
 * 宿主闭包句柄载荷（m2 §1）—— 句柄表 tag=10 的条目内容。
 *
 * `fn` 是宿主仓颉闭包对象本身（GC 托管）；条目持**强引用** ⇒ 调用期间对象不可能死亡。
 * `sig` 同时充当验签结果的缓存：`None` = 尚未验签。
 */
public class HostCallback {
    public let fn: Any
    public let sig: ?SignatureDescriptor

    /**
     * 反射签名元数据（**按需**：只有走反射路径才需要）。
     *
     * 带签名的构造（`init(fn, sig)`）**不再**在装箱时探测：类型化 adapter 命中时，
     * H63 根本不用 `FunctionTypeInfo`，预探测就是纯浪费 —— 实测
     * `FunctionTypeInfo.of` 占 `HostCallback` 构造的 22–38%，且 4 线程扩展比仅 0.31–0.35×
     * （std 反射元数据缓存的内部争用，见 `doc/optimize-call-path.md` §15.4）。
     *
     * 反射路径（`reflectiveInvoke*`）本就接受 `cached = None` 并现场探测，故这里传 `None` 安全。
     * 无签名构造（`init(fn)`）必然走反射，仍预探测。
     */
    public let ti: ?FunctionTypeInfo

    /**
     * 类型化适配器（M2.2）：`SignatureRegistry` 中与 `sig` 同结构的那条。
     *
     * `Some` ⇒ H63 直接调它（静态类型调用，跳过 `FunctionTypeInfo.apply`）；
     * `None` ⇒ 退回反射（现状，行为不变）。查找只在**装箱时**做一次，调用期零查找。
     */
    public let adapter: ?((Any, Array<Any>) -> Any)

    /**
     * per-signature 调用计划（R4.10–R4.12）：**验签即建**、条目级绑定。
     *
     * `Some` ⇒ H63 在无类型化 adapter 时走计划路径（转换器已固化）；
     * `None` ⇒ 冷路径（开关关闭 / 超上限 / 未验签条目），退回通用反射。
     */
    public let plan: ?SignaturePlan

    public init(fn: Any, sig: SignatureDescriptor) {
        this.fn = fn
        this.sig = Some(sig)
        // 惰性：adapter 命中时不需要反射元数据；反射路径自己会探测（`cached = None`）。
        this.ti = None
        this.adapter = SignatureRegistry.adapterOf(sig.params, sig.paramNames, sig.ret, sig.retName)
        this.plan = SignatureTable.getOrBuild(sig)
    }

    public init(fn: Any) {
        this.fn = fn
        this.sig = None
        this.ti = HostCallback.probeType(fn)
        this.adapter = None
        this.plan = None
    }

    private static func probeType(fn: Any): ?FunctionTypeInfo {
        try {
            Some(FunctionTypeInfo.of(fn))
        } catch (e: Exception) {
            None
        }
    }
}
