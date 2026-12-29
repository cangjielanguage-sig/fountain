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
import std.reflect.*
import std.sync.*
import fountain::f_data.*
import fountain::f_data.macros.DataAssist
import fountain::f_data.macros.ExternDataFields
import fountain::f_data.validation.*
import std.unittest.*
import std.unittest.testmacro.*

@ExternDataFields(
    fountain::f_data.test.PlainPerson
    fountain::f_data.test.NestedPlain
    fountain::f_data.test.AliasPlain
    fountain::f_data.test.NoCtorPlain
    fountain::f_data.test.PlainOther
)

public open class PlainBase {
    public var baseCount: Int64 = 5
    public let baseCode: String = 'base'
    public prop baseLabel: String {
        get() {
            '${baseCode}-label'
        }
    }
}

public class NestedPlain {
    public var city: String = 'bj'
    public var zip: Int64 = 100
}

public class PlainPerson <: PlainBase {
    public var name: String = 'alice'
    public var age: Int64 = 30
    public var active: Bool = true
    public var score: Float64 = 1.5
    public var tags: ArrayList<String> = ArrayList<String>(['x'])
    public var attrs: HashMap<String, Int64> = HashMap<String, Int64>([('a', 1)])
    public var maybe: ?Int64 = Some(3)
    public var nested: NestedPlain = NestedPlain()
    public let id: String = 'fixed'
    public prop readonlyLabel: String {
        get() {
            '${name}-label'
        }
    }
    @StringSize[min: 2, max: 6]
    public var nickname: String = 'nick'
    private var mutableLabelBacking: String = 'init'
    public mut prop mutableLabel: String {
        get() {
            mutableLabelBacking
        }
        set(value) {
            mutableLabelBacking = value
        }
    }
    private var secret: Int64 = 3
    public static var staticCount: Int64 = 9

    public func secretValue(): Int64 {
        secret
    }

    public func setSecret(v: Int64): Unit {
        secret = v
    }
}

public class AliasPlain {
    @FieldAlias['displayName']
    public var name: String = 'alias-val'
    public var age: Int64 = 1
}

public class NoCtorPlain {
    public var value: Int64 = 0
    public init(value: Int64) {
        this.value = value
    }
}

public class PlainOther {
    public var name: String = ''
    public var age: Int64 = 0
    public var active: Bool = true
    public var extra: String = 'untouched'
}

@DataAssist[props fields]
public class ModernData {
    private var name: String = ''
    private var age: Int64 = 0
    private var active: Bool = true
    private var score: Float64 = 0.0
    private var nickname: String = 'nick'
}

private func dictValue(d: DataDict, key: String): ?Data {
    for ((k, v) in d) {
        if (k == key) {
            return Some(v)
        }
    }
    None<Data>
}

private func makePerson(): PlainPerson {
    let p = PlainPerson()
    p.name = 'p1'
    p.age = 11
    p.active = false
    p.score = 2.5
    p.tags = ArrayList<String>(['a', 'b'])
    p.attrs = HashMap<String, Int64>([('k', 7)])
    p.maybe = Some(9)
    p.nested.city = 'sh'
    p.nested.zip = 200
    p.nickname = 'nick'
    p
}

@Test
public class ExternDataRuntimeTest {
    @TestCase
    public func testToAndFromExtern(): Unit {
        let p = makePerson()
        let e: Extern<ExternDataRuntime> = p
        let back = ExternDataRuntime.fromExtern<PlainPerson>(e)
        @Assert(back.name == 'p1')
        @Assert(back.age == 11)
        var thrown = false
        try {
            ExternDataRuntime.fromExtern<String>(e)
        } catch (_: ExternConversionException) {
            thrown = true
        }
        @Assert(thrown)
    }

    @TestCase
    public func testMemberAndIndexedAccess(): Unit {
        let p = PlainPerson()
        let e: Extern<ExternDataRuntime> = p
        let nameHandle: Extern<ExternDataRuntime> = e.name
        @Assert(ExternDataRuntime.fromExtern<String>(nameHandle) == 'alice')
        let ageHandle: Extern<ExternDataRuntime> = e['age']
        @Assert(ExternDataRuntime.fromExtern<Int64>(ageHandle) == 30)
        e.name = 'bob'
        @Assert(p.name == 'bob')
        e['age'] = 31
        @Assert(p.age == 31)
        // 嵌套成员链：字段值是类实例时可继续做 Extern 成员访问
        let cityHandle: Extern<ExternDataRuntime> = e.nested.city
        @Assert(ExternDataRuntime.fromExtern<String>(cityHandle) == 'bj')
        e.nested.city = 'sz'
        @Assert(p.nested.city == 'sz')
        // 只读成员可读不可写
        let idHandle: Extern<ExternDataRuntime> = e.id
        @Assert(ExternDataRuntime.fromExtern<String>(idHandle) == 'fixed')
        var readOnlyThrown = false
        try {
            e.id = 'other'
        } catch (_: ExternMemberAccessException) {
            readOnlyThrown = true
        }
        @Assert(readOnlyThrown)
        var missingThrown = false
        try {
            let missing: Extern<ExternDataRuntime> = e['noSuchField']
            ExternDataRuntime.fromExtern<Any>(missing)
        } catch (_: ExternIndexedAccessException) {
            missingThrown = true
        }
        @Assert(missingThrown)
    }

    @TestCase
    public func testAccessErrors(): Unit {
        let p = PlainPerson()
        let e: Extern<ExternDataRuntime> = p
        var nonStringIndex = false
        try {
            let bad: Extern<ExternDataRuntime> = e[0]
            ExternDataRuntime.fromExtern<Any>(bad)
        } catch (_: ExternIndexedAccessException) {
            nonStringIndex = true
        }
        @Assert(nonStringIndex)
        var callThrown = false
        try {
            let r = e()
            ExternDataRuntime.fromExtern<Any>(r)
        } catch (_: ExternFunctionAccessException) {
            callThrown = true
        }
        @Assert(callThrown)
        // 非类实例的 payload 不支持成员访问
        let boxed: Extern<ExternDataRuntime> = 42
        var nonClassMember = false
        try {
            let x = boxed.value
            ExternDataRuntime.fromExtern<Any>(x)
        } catch (_: ExternMemberAccessException) {
            nonClassMember = true
        }
        @Assert(nonClassMember)
    }
}

@Test
public class ExternDataObjectTest {
    @TestCase
    public func testFieldsAndTypes(): Unit {
        let p = PlainPerson()
        let eo = ExternDataObject<PlainPerson>(p)
        @Assert(eo is SimpleDataObject)
        @Assert(eo is Data)
        @Assert(eo is NamedData)
        @Assert(eo is Collection<(String, Data)>)
        // 经 @ExternDataFields 注册后：本类 public 成员 + 继承自 PlainBase 的 public 成员
        @Assert(eo.size == 15)
        @Assert(!eo.isEmpty())
        let seen = HashSet<String>()
        for ((n, _) in eo) {
            seen.add(n)
        }
        @Assert(seen.size == 15)
        @Assert(seen.contains('name'))
        @Assert(seen.contains('age'))
        @Assert(seen.contains('mutableLabel'))
        @Assert(seen.contains('baseCount'))
        @Assert(seen.contains('baseCode'))
        @Assert(seen.contains('baseLabel'))
        @Assert(eo.get('baseCount').getOrThrow().toString() == '5')
        @Assert(seen.contains('id'))
        @Assert(seen.contains('readonlyLabel'))
        @Assert(seen.contains('maybe'))
        @Assert(seen.contains('nested'))
        @Assert(!seen.contains('secret'))
        @Assert(!seen.contains('staticCount'))
        // get / get<V> / []
        @Assert(eo.get('name').isSome())
        @Assert(eo.get('name').getOrThrow().toString() == 'alice')
        @Assert(eo.get<String>('name', DEFAULT_DATA_FLAG) == Some('alice'))
        @Assert(eo.get<Int64>('age', DEFAULT_DATA_FLAG) == Some(30))
        @Assert(eo['age'].toString() == '30')
        @Assert(eo.get('noSuch').isNone())
        var missingThrown = false
        try {
            eo['noSuch']
        } catch (_: DataException) {
            missingThrown = true
        }
        @Assert(missingThrown)
        // 元信息与注解（含继承成员）
        @Assert(eo.typeInfo.qualifiedName == TypeInfo.of<PlainPerson>().qualifiedName)
        @Assert((eo.getData() as PlainPerson).getOrThrow().name == 'alice')
        @Assert(eo.annotation<StringSize>('nickname').isSome())
        @Assert(eo.annotations('nickname').size > 0)
        @Assert(eo.annotations('noSuch').size == 0)
        // toString 与 iterator/fields 行为
        let s = eo.toString()
        @Assert(s.startsWith('{'))
        @Assert(s.contains('name'))
        let fieldNames = HashSet<String>()
        for (f in eo.fields()) {
            fieldNames.add(f.name)
        }
        @Assert(fieldNames.size == 15)
        let mutableNames = HashSet<String>()
        for (f in eo.mutableFields()) {
            mutableNames.add(f.name)
        }
        @Assert(mutableNames.contains('name'))
        @Assert(mutableNames.contains('age'))
        @Assert(mutableNames.contains('mutableLabel'))
        @Assert(mutableNames.contains('maybe'))
        @Assert(mutableNames.contains('nested'))
        @Assert(mutableNames.contains('baseCount'))
        @Assert(!mutableNames.contains('id'))
        @Assert(!mutableNames.contains('baseCode'))
        @Assert(!mutableNames.contains('readonlyLabel'))
        @Assert(!mutableNames.contains('baseLabel'))
    }

    @TestCase
    public func testFieldAlias(): Unit {
        let a = AliasPlain()
        let eo = ExternDataObject<AliasPlain>(a)
        @Assert(eo.get('displayName').isSome())
        @Assert(eo.get('displayName').getOrThrow().toString() == 'alias-val')
        @Assert(eo.get<String>('displayName', DEFAULT_DATA_FLAG) == Some('alias-val'))
        eo.set('displayName', DataString('changed'), DEFAULT_DATA_FLAG)
        @Assert(a.name == 'changed')
        @Assert(eo['name'].toString() == 'changed')
    }

    @TestCase
    public func testSetGetAndFlags(): Unit {
        let p = PlainPerson()
        let eo = ExternDataObject<PlainPerson>(p)
        eo.set('age', DataReal(25), DEFAULT_DATA_FLAG)
        @Assert(p.age == 25)
        eo.set('name', DataString('bob'), DEFAULT_DATA_FLAG)
        @Assert(p.name == 'bob')
        eo['age'] = DataReal(26)
        @Assert(p.age == 26)
        // 可写属性
        eo.set('mutableLabel', DataString('changed'), DEFAULT_DATA_FLAG)
        @Assert(p.mutableLabel == 'changed')
        @Assert(!p.readonlyLabel.isEmpty())
        // 转换成数值失败：不忽略时抛错，DEFAULT（SILENCE）忽略
        var convertThrown = false
        try {
            eo.set('age', DataString('not-a-number'), 0)
        } catch (_: DataException) {
            convertThrown = true
        }
        @Assert(convertThrown)
        eo.set('age', DataString('not-a-number'), DEFAULT_DATA_FLAG)
        @Assert(p.age == 26)
        // 缺失字段
        var missingThrown = false
        try {
            eo.set('noSuchField', DataReal(1), 0)
        } catch (_: DataException) {
            missingThrown = true
        }
        @Assert(missingThrown)
        eo.set('noSuchField', DataReal(1), DEFAULT_DATA_FLAG)
        // 只读字段不可写
        var readOnlyThrown = false
        try {
            eo.set('id', DataString('other'), 0)
        } catch (_: DataException) {
            readOnlyThrown = true
        }
        @Assert(readOnlyThrown)
        eo.set('id', DataString('other'), DEFAULT_DATA_FLAG)
        @Assert(p.id == 'fixed')
        // get<V> 缺失字段语义
        @Assert(eo.get<Int64>('noSuchField', DEFAULT_DATA_FLAG).isNone())
        var getMissingThrown = false
        try {
            eo.get<Int64>('noSuchField', 0)
        } catch (_: DataException) {
            getMissingThrown = true
        }
        @Assert(getMissingThrown)
    }

    @TestCase
    public func testValidationFlags(): Unit {
        let p = PlainPerson()
        let eo = ExternDataObject<PlainPerson>(p)
        var thrown = false
        try {
            eo.set('nickname', DataString('a'), 0)
        } catch (_: ValidationException) {
            thrown = true
        }
        @Assert(thrown)
        @Assert(p.nickname == 'nick')
        // IGNORE_VALIDATION 跳过校验直接写入
        eo.set('nickname', DataString('a'), DEFAULT_DATA_FLAG | IGNORE_VALIDATION)
        @Assert(p.nickname == 'a')
        // IGNORE_NOT_MATCHED_VALIDATION 不抛也不写入
        let p2 = PlainPerson()
        let eo2 = ExternDataObject<PlainPerson>(p2)
        eo2.set('nickname', DataString('a'), DEFAULT_DATA_FLAG | IGNORE_NOT_MATCHED_VALIDATION)
        @Assert(p2.nickname == 'nick')
    }

    @TestCase
    public func testNestedPlainClass(): Unit {
        let p = makePerson()
        let eo = ExternDataObject<PlainPerson>(p)
        @Assert(eo.get<Int64>('nested.city', DEFAULT_DATA_FLAG).isNone())
        eo.set('nested', ExternDataObject<NestedPlain>(NestedPlain()).toData(), DEFAULT_DATA_FLAG)
        @Assert(p.nested.city == 'bj')
        // 嵌套对象字段随 toData 递归呈现为 Data（对外仍表现为对象数据，字段值为嵌套 DataDict）
        var foundNested = false
        for ((name, value) in eo) {
            if (name == 'nested') {
                foundNested = true
                match (value) {
                    case nd: DataDict => @Assert(dictValue(nd, 'city').isSome())
                    case _ => @Assert(false)
                }
            }
        }
        @Assert(foundNested)
    }

    @TestCase
    public func testBidirectionalCopyPlainAndDataFields(): Unit {
        let p = makePerson()
        let eo = ExternDataObject<PlainPerson>(p)
        // plain -> DataFields
        let m = DataObject<ModernData>.populate(eo).getOrThrow()
        @Assert(m.name == 'p1')
        @Assert(m.age == 11)
        @Assert(m.active == false)
        @Assert(m.score == 2.5)
        @Assert(m.nickname == 'nick')
        // DataFields -> plain（新实例）
        m.name = 'm2'
        m.age = 22
        let fromInstance = ExternDataObject<PlainPerson>.populate(m).getOrThrow()
        @Assert(fromInstance.name == 'm2')
        @Assert(fromInstance.age == 22)
        @Assert(fromInstance.active == false)
        @Assert(fromInstance.score == 2.5)
        let fromDataObject = ExternDataObject<PlainPerson>.populate(DataObject<ModernData>(m)).getOrThrow()
        @Assert(fromDataObject.name == 'm2')
        @Assert(fromDataObject.age == 22)
        // DataFields -> plain（已有实例）
        let target = PlainPerson()
        ExternDataObject<PlainPerson>.populate(m, target)
        @Assert(target.name == 'm2')
        @Assert(target.age == 22)
    }

    @TestCase
    public func testPlainToPlainAndDeepFlag(): Unit {
        let p = makePerson()
        let src = ExternDataObject<PlainPerson>(p)
        let other = ExternDataObject<PlainOther>.populate(src).getOrThrow()
        @Assert(other.name == 'p1')
        @Assert(other.age == 11)
        @Assert(other.active == false)
        @Assert(other.extra == 'untouched')
        let target = PlainOther()
        ExternDataObject<PlainOther>.populate(src, target)
        @Assert(target.name == 'p1')
        @Assert(target.age == 11)
        // DataAny 包装来源
        let any: Data = DataAny(src)
        let other2 = ExternDataObject<PlainOther>.populate(any).getOrThrow()
        @Assert(other2.name == 'p1')
        // DEEP 未设置时复用同类型实例；设置后复制新实例
        let same = ExternDataObject<PlainPerson>.populate(src).getOrThrow()
        same.name = 'afterShallow'
        @Assert(p.name == 'afterShallow')
        let deep = ExternDataObject<PlainPerson>.populate(src, flag: DEFAULT_DATA_FLAG | DEEP).getOrThrow()
        deep.name = 'afterDeep'
        @Assert(p.name == 'afterShallow')
    }

    @TestCase
    public func testJsonRoundTrip(): Unit {
        let p = makePerson()
        let eo = ExternDataObject<PlainPerson>(p)
        let json = toJson(eo)
        let p2 = ExternDataObject<PlainPerson>.populate(JsonValue.fromStr(json).toData()).getOrThrow()
        @Assert(p2.name == 'p1')
        @Assert(p2.age == 11)
        @Assert(p2.active == false)
        @Assert(p2.score == 2.5)
        @Assert(p2.tags.size == 2)
        @Assert(p2.tags[0] == 'a')
        @Assert(p2.attrs.size == 1)
        @Assert(p2.attrs.get('k') == Some(7))
        @Assert(p2.maybe == Some(9))
        @Assert(p2.nested.city == 'sh')
        @Assert(p2.nested.zip == 200)
        @Assert(p2.nickname == 'nick')
        // JsonValue 直接转换同样得到 JSON 对象
        let jsonValue = JsonValue.from(eo.toData())
        @Assert(jsonValue is JsonObject)
    }

    @TestCase
    public func testConcurrentMetadataCache(): Unit {
        let futures = ArrayList<Future<Unit>>()
        for (_ in 0..8) {
            futures.add(spawn {
                for (i in 0..200) {
                    let own = PlainPerson()
                    let eo = ExternDataObject<PlainPerson>(own)
                    eo.set('age', (i + 1).toData(), DEFAULT_DATA_FLAG)
                    if (own.age != i + 1) {
                        throw Exception('concurrent set failed')
                    }
                    let _ = eo.get<String>('name', DEFAULT_DATA_FLAG)
                }
            })
        }
        for (future in futures) {
            future.get()
        }
        let check = ExternDataObject<PlainPerson>(PlainPerson())
        @Assert(check.size == 15)
    }

    @TestCase
    public func testCreationAndErrors(): Unit {
        let created = ExternDataObject<PlainPerson>(PlainPerson()).dataCreator()()
        let createdEo = (created as ExternDataObject<PlainPerson>).getOrThrow()
        @Assert(createdEo.data is PlainPerson)
        // 无无参构造：自动创建失败，但可写入已有实例
        let src = ExternDataObject<NoCtorPlain>(NoCtorPlain(5))
        // 同类型 ExternDataObject 来源默认复用实例（DEEP 关闭）；强制 DEEP 时才走创建路径
        let srcDict = DataDict()
        srcDict.add('value', 6)
        var thrown = false
        try {
            ExternDataObject<NoCtorPlain>.populate(srcDict)
        } catch (_: DataException) {
            thrown = true
        }
        @Assert(thrown)
        var deepThrown = false
        try {
            ExternDataObject<NoCtorPlain>.populate(src, flag: DEFAULT_DATA_FLAG | DEEP)
        } catch (_: DataException) {
            deepThrown = true
        }
        @Assert(deepThrown)
        var creatorThrown = false
        try {
            let _ = ExternDataObject<NoCtorPlain>(NoCtorPlain(0)).dataCreator()()
        } catch (_: DataException) {
            creatorThrown = true
        }
        @Assert(creatorThrown)
        let target = NoCtorPlain(0)
        let result = ExternDataObject<NoCtorPlain>.populate(src, target).getOrThrow()
        @Assert(result.value == 5)
        // 非类实例被拒绝
        var nonClassThrown = false
        try {
            let _ = ExternDataObject<Int64>(5)
        } catch (_: DataException) {
            nonClassThrown = true
        }
        @Assert(nonClassThrown)
    }
}
