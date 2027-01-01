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
package fountain::f_ui

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_ui.reactive.*
import fountain::f_ui.binding.*

class RootModel <: Equatable<RootModel> {
    public let name: String
    public let age: Int64

    init(name: String, age: Int64) {
        this.name = name
        this.age = age
    }

    public operator func ==(other: RootModel): Bool {
        this.name == other.name && this.age == other.age
    }
}

func parseIntOpt(s: String): Option<Int64> {
    let runes = s.toRuneArray()
    if (runes.size == 0) {
        return None
    }
    var value = 0
    for (r in runes) {
        let cp = Int64(UInt32(r))
        if (cp < 48 || cp > 57) {
            return None
        }
        value = value * 10 + (cp - 48)
    }
    Some(value)
}

@Test
public class BindingTest {
    @TestCase
    public func bindingModesAndConversion(): Unit {
        let s = Signal<Int64>(1)
        let oneWay = bindingOf(s)
        @Assert(oneWay.mode.toString() == "OneWay")
        @Assert(oneWay.get() == 1)
        let r1 = oneWay.set(2)
        @Assert(!r1.ok && r1.status == "readOnly")
        @Assert(s.value == 1)

        let twoWay = bindingOf(s, mode: BindingMode.TwoWay)
        let r2 = twoWay.set(2)
        @Assert(r2.ok && s.value == 2)
        @Assert(twoWay.get() == 2)

        let text = bindingOf(s, mode: BindingMode.TwoWay).map<String>(
            { v: Int64 => v.toString() },
            { raw: String => parseIntOpt(raw) })
        @Assert(text.get() == "2")
        let rOk = text.set("42")
        @Assert(rOk.ok && s.value == 42)
        let versionBefore = s.version
        let rBad = text.set("abc")
        @Assert(!rBad.ok && rBad.error.isSome())
        @Assert(s.value == 42 && s.version == versionBefore)
        // 等值不写回不递增
        let rSame = text.set("42")
        @Assert(rSame.ok && s.version == versionBefore)
    }

    @TestCase
    public func equalityNoEchoAndValidation(): Unit {
        let s = Signal<Int64>(5)
        let obs = TestObserver()
        s.addObserver(obs)
        let b = bindingOf(s, mode: BindingMode.TwoWay)
        let rEq = b.set(5)
        @Assert(rEq.ok && s.version == 0 && obs.count == 0)

        // 源更新不触发写回：读取返回新值且 observer 不额外增加
        s.value = 9
        @Assert(obs.count == 1 && b.get() == 9)

        // 校验失败保留输入且不覆盖源
        let even = bindingOf(s, mode: BindingMode.TwoWay).withValidator({ v: Int64 => (v % 2) == 0 }, "必须为偶数")
        let rFail = even.set(7)
        @Assert(!rFail.ok && rFail.error == Some("必须为偶数"))
        @Assert(even.lastError().isSome() && s.value == 9)
        let rPass = even.set(10)
        @Assert(rPass.ok && even.lastError().isNone() && s.value == 10)

        // 校验器抛异常视同失败
        let throwing = bindingOf(s, mode: BindingMode.TwoWay).withValidator(
            { v: Int64 =>
                if (v == 13) { throw Exception("unlucky") }
                true
            }, "非法")
        let rThrow = throwing.set(13)
        @Assert(!rThrow.ok && s.value == 10 && throwing.lastError().isSome())
    }

    @TestCase
    public func projectionAndMergeWrite(): Unit {
        let root = Signal<RootModel>(RootModel("Ann", 30))
        let age = projectBinding<RootModel, Int64>(root, { r: RootModel => r.age },
            { r: RootModel, v: Int64 => RootModel(r.name, v) }, mode: BindingMode.TwoWay)
        let name = projectBinding<RootModel, String>(root, { r: RootModel => r.name },
            { r: RootModel, v: String => RootModel(v, r.age) }, mode: BindingMode.TwoWay)
        let obs = TestObserver()
        root.addObserver(obs)
        let r = age.set(31)
        @Assert(r.ok)
        @Assert(root.value.age == 31 && root.value.name == "Ann")
        @Assert(obs.count == 1)

        batch({ =>
            let r1 = age.set(32)
            let r2 = name.set("Bob")
            @Assert(r1.ok && r2.ok)
        })
        @Assert(root.value.age == 32 && root.value.name == "Bob")
        @Assert(obs.count == 2)
    }

    @TestCase
    public func writeBackStrategies(): Unit {
        let s = Signal<Int64>(1)
        let b = bindingOf(s, mode: BindingMode.TwoWay, writeBack: BindingWriteBack.OnCommit)
        let r1 = b.set(9)
        @Assert(r1.ok)
        @Assert(s.value == 1)
        @Assert(b.pendingValue() == Some(9))
        @Assert(b.get() == 1)
        b.cancel()
        @Assert(b.pendingValue().isNone() && s.value == 1 && b.get() == 1)

        let r2 = b.set(8)
        @Assert(r2.ok && b.pendingValue() == Some(8))
        let commitRes = b.commit()
        @Assert(commitRes.ok && s.value == 8 && b.pendingValue().isNone())

        let validated = bindingOf(s, mode: BindingMode.TwoWay, writeBack: BindingWriteBack.OnCommit)
            .withValidator({ v: Int64 => (v % 2) == 0 }, "偶数")
        let r3 = validated.set(7)
        @Assert(r3.ok)
        let cr = validated.commit()
        @Assert(!cr.ok && s.value == 8 && validated.lastError().isSome())
    }
}
