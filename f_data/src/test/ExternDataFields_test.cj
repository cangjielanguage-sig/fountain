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
package fountain::f_data.test

import std.collection.*
import fountain::f_data.*
import fountain::f_data.macros.DataAssist
import fountain::f_data.macros.ExternDataFields
import fountain::f_data.test.enclavefixture.*
import fountain::f_data.test.enclavefixture2.*
import std.unittest.*
import std.unittest.testmacro.*

@ExternDataFields(
    fountain::f_data.test.enclavefixture.EnclaveChild
    fountain::f_data.test.enclavefixture.{EnclaveNested, EnclaveSibling}
    fountain::f_data.test.enclavefixture.GenericBox<Int64>
    fountain::f_data.test.enclavefixture.GenericBox<String>
    fountain::f_data.test.enclavefixture2.*
)

@DataAssist[props fields]
public class EnclaveModern {
    private var ownValue: Int64 = 0
    private var baseValue: Int64 = 0
    private var parentLabel: String = ""
}

@Test
public class ExternDataFieldsTest {
    @TestCase
    public func testInheritedFieldsRegistered(): Unit {
        let child = EnclaveChild()
        let eo = ExternDataObject<EnclaveChild>(child)
        @Assert(eo.size == 7)
        @Assert(eo.get<Int64>("baseValue", DEFAULT_DATA_FLAG) == Some(7))
        @Assert(eo.get<String>("parentLabel", DEFAULT_DATA_FLAG) == Some("p"))
        @Assert(eo.get<String>("baseCode", DEFAULT_DATA_FLAG) == Some("bc"))
        eo.set("baseValue", 11.toData())
        eo.set("parentLabel", "changed".toData())
        @Assert(child.baseValue == 11)
        @Assert(child.parentLabel == "changed")
        // 只读继承字段不可写
        eo.set("baseCode", "x".toData(), DEFAULT_DATA_FLAG)
        @Assert(child.baseCode == "bc")
        let mutable = HashSet<String>()
        for (f in eo.mutableFields()) {
            mutable.add(f.name)
        }
        @Assert(mutable.contains("baseValue"))
        @Assert(mutable.contains("parentLabel"))
        @Assert(mutable.contains("ownValue"))
        @Assert(!mutable.contains("baseCode"))
        @Assert(!mutable.contains("id"))
        @Assert(!mutable.contains("readonlyLabel"))
        @Assert(!mutable.contains("secret"))
        var missing = false
        try {
            eo.get<Int64>("secret", 0)
        } catch (_: DataException) {
            missing = true
        }
        @Assert(missing)
    }

    @TestCase
    public func testNestedPlainClassAndPopulate(): Unit {
        let child = EnclaveChild()
        child.nested.city = "old"
        let eo = ExternDataObject<EnclaveChild>(child)
        let dict = DataDict()
        dict.add("ownValue", 30)
        dict.add("baseValue", 80)
        let nestedDict = DataDict()
        nestedDict.add("city", "sh")
        nestedDict.add("zip", 200)
        dict.add("nested", nestedDict)
        let populated = ExternDataObject<EnclaveChild>.populate(dict).getOrThrow()
        @Assert(populated.ownValue == 30)
        @Assert(populated.baseValue == 80)
        @Assert(populated.nested.city == "sh")
        @Assert(populated.nested.zip == 200)
        @Assert(eo.get<Int64>("ownValue", DEFAULT_DATA_FLAG) == Some(1))
    }

    @TestCase
    public func testWildcardAndBracePatterns(): Unit {
        let w = EnclaveWildcard()
        let eo = ExternDataObject<EnclaveWildcard>(w)
        @Assert(eo.get<Int64>("wild", DEFAULT_DATA_FLAG) == Some(9))
        eo.set("wild", 12.toData())
        @Assert(w.wild == 12)
        let sibling = EnclaveSibling()
        let eo2 = ExternDataObject<EnclaveSibling>(sibling)
        @Assert(eo2.get<Int64>("count", DEFAULT_DATA_FLAG) == Some(5))
        eo2.set("count", 6.toData())
        @Assert(sibling.count == 6)
    }

    @TestCase
    public func testGenericInstantiations(): Unit {
        let intBox = GenericBox<Int64>(1, label: "int")
        let intObj = ExternDataObject<GenericBox<Int64>>(intBox)
        @Assert(intObj.size == 2)
        @Assert(intObj.get<Int64>("item", DEFAULT_DATA_FLAG) == Some(1))
        @Assert(intObj.get<String>("label", DEFAULT_DATA_FLAG) == Some("int"))
        intObj.set("item", 42.toData())
        @Assert(intBox.item == 42)
        let strBox = GenericBox<String>("a", label: "str")
        let strObj = ExternDataObject<GenericBox<String>>(strBox)
        @Assert(strObj.get<String>("item", DEFAULT_DATA_FLAG) == Some("a"))
        strObj.set("item", "b".toData())
        @Assert(strBox.item == "b")
        @Assert(intBox.item == 42)
        @Assert(strObj.size == 2)
    }

    @TestCase
    public func testMutualCopyWithDataFieldsClass(): Unit {
        let child = EnclaveChild()
        child.ownValue = 21
        child.baseValue = 22
        child.parentLabel = "copy"
        let modern = DataObject<EnclaveModern>.populate(ExternDataObject<EnclaveChild>(child)).getOrThrow()
        @Assert(modern.ownValue == 21)
        @Assert(modern.baseValue == 22)
        @Assert(modern.parentLabel == "copy")
        modern.ownValue = 31
        modern.baseValue = 32
        modern.parentLabel = "back"
        let back = ExternDataObject<EnclaveChild>.populate(modern).getOrThrow()
        @Assert(back.ownValue == 31)
        @Assert(back.baseValue == 32)
        @Assert(back.parentLabel == "back")
    }
}
