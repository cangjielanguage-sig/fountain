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
package fountain::f_data.base

import std.reflect.*
import std.collection.concurrent.ConcurrentHashMap
import fountain::f_base.TypeMemberInfos

public class ExternDataRuntime <: ForeignRuntime<ExternDataRuntime> {
    public static func memberAccess(e: Extern<ExternDataRuntime>, field: String): Extern<ExternDataRuntime> {
        Extern<ExternDataRuntime>(readMember(Extern<ExternDataRuntime>.getPayload(e), field, false))
    }

    public static func indexedAccess(e: Extern<ExternDataRuntime>, index: Any): Extern<ExternDataRuntime> {
        match (index as String) {
            case Some(field) => Extern<ExternDataRuntime>(readMember(Extern<ExternDataRuntime>.getPayload(e), field, true))
            case None => throw ExternIndexedAccessException(
                'ExternDataRuntime index must be a String field name, got ${TypeInfo.of(index)}')
        }
    }

    public static func memberUpdate(e: Extern<ExternDataRuntime>, field: String, value: Any): Unit {
        writeMember(Extern<ExternDataRuntime>.getPayload(e), field, value, false)
    }

    public static func indexedUpdate(e: Extern<ExternDataRuntime>, index: Any, value: Any): Unit {
        match (index as String) {
            case Some(field) => writeMember(Extern<ExternDataRuntime>.getPayload(e), field, value, true)
            case None => throw ExternIndexedAccessException(
                'ExternDataRuntime index must be a String field name, got ${TypeInfo.of(index)}')
        }
    }

    public static func functionCall(e: Extern<ExternDataRuntime>, args: Array<Any>): Extern<ExternDataRuntime> {
        throw ExternFunctionAccessException("ExternDataRuntime value is not callable")
    }

    public static func fromExtern<R>(h: Extern<ExternDataRuntime>): R {
        let payload = Extern<ExternDataRuntime>.getPayload(h)
        match (payload as R) {
            case Some(v) => v
            case None => throw ExternConversionException(
                'Extern<ExternDataRuntime> value of type ${TypeInfo.of(payload)} cannot be converted to ${TypeInfo.of<R>()}')
        }
    }

    public static func toExtern<R>(v: R): Extern<ExternDataRuntime> {
        Extern<ExternDataRuntime>(v)
    }

    private static func requireObject(payload: Any, field: String, indexed: Bool): Object {
        match (payload as Object) {
            case Some(o) => o
            case None => throw accessException(indexed,
                'ExternDataRuntime value of type ${TypeInfo.of(payload)} is not a class instance, cannot access member ${field}')
        }
    }

    private static func accessException(indexed: Bool, message: String): Exception {
        if (indexed) {
            ExternIndexedAccessException(message)
        } else {
            ExternMemberAccessException(message)
        }
    }

    private static func readMember(payload: Any, field: String, indexed: Bool): Any {
        let obj = requireObject(payload, field, indexed)
        let cti = ClassTypeInfo.of(obj)
        let fields = ExternFields.get(cti)
        match (fields.fieldInfo(field)) {
            case Some(info) =>
                try {
                    info.get(obj)
                } catch (e: IllegalTypeException) {
                    throw accessException(indexed, 'cannot read member ${field} of ${cti}: ${e.message}')
                } catch (e: UnsupportedException) {
                    throw accessException(indexed, 'cannot read member ${field} of ${cti}: ${e.message}')
                }
            case None => throw accessException(indexed, 'member ${field} is not found in ${cti}')
        }
    }

    private static func writeMember(payload: Any, field: String, value: Any, indexed: Bool): Unit {
        let obj = requireObject(payload, field, indexed)
        let cti = ClassTypeInfo.of(obj)
        let fields = ExternFields.get(cti)
        match (fields.fieldInfo(field)) {
            case Some(info) =>
                if (!info.mutable) {
                    throw accessException(indexed, 'member ${field} of ${cti} is read-only')
                }
                try {
                    info.set(obj, value)
                } catch (e: IllegalTypeException) {
                    throw accessException(indexed,
                        'cannot write member ${field} of ${cti} with value of type ${TypeInfo.of(value)}: ${e.message}')
                } catch (e: IllegalSetException) {
                    throw accessException(indexed, 'cannot write member ${field} of ${cti}: ${e.message}')
                } catch (e: UnsupportedException) {
                    throw accessException(indexed, 'cannot write member ${field} of ${cti}: ${e.message}')
                }
            case None => throw accessException(indexed, 'member ${field} is not found in ${cti}')
        }
    }
}

internal class ExternFieldInfo {
    ExternFieldInfo(
        public let name: String,
        public let classTypeInfo: ClassTypeInfo,
        public let typeInfo: TypeInfo,
        public let mutable: Bool,
        private let getter: (Any) -> Any,
        private let setter: ?(Any, Any) -> Unit
    ) {}

    public func get(instance: Any): Any {
        getter(instance)
    }

    public func set(instance: Any, value: Any): Unit {
        match (setter) {
            case Some(fn) => fn(instance, value)
            case None => throw DataException('field ${name} of ${classTypeInfo} is read-only')
        }
    }
}

public class ExternFieldAccessor {
    public ExternFieldAccessor(public let name: String, public let typeInfo: TypeInfo, public let mutable: Bool,
        private let getter: (Any) -> Any, private let setter: ?(Any, Any) -> Unit) {}

    public func get(instance: Any): Any {
        getter(instance)
    }

    public func set(instance: Any, value: Any): Unit {
        match (setter) {
            case Some(fn) => fn(instance, value)
            case None => throw DataException('field ${name} is read-only')
        }
    }
}

/** 宏 `@ExternDataFields` 生成的字段访问器注册表；`ExternDataObject` 读取时优先于反射。 */
public class ExternDataRegistry {
    private static let accessorsMap = ConcurrentHashMap<TypeInfo, Array<ExternFieldAccessor>>()

    public static func register(classTypeInfo: TypeInfo, accessors: Array<ExternFieldAccessor>): Unit {
        accessorsMap.addIfAbsent(classTypeInfo, accessors)
        ()
    }

    internal static func accessorsOf(classTypeInfo: TypeInfo): ?Array<ExternFieldAccessor> {
        var current: ?TypeInfo = Some(classTypeInfo)
        while (let Some(ti) <- current) {
            if (let Some(list) <- accessorsMap.get(ti)) {
                return Some(list)
            }
            match (ti) {
                case cti: ClassTypeInfo =>
                    if (cti == ClassTypeInfo.of<Object>()) {
                        current = None
                    } else {
                        match (cti.superClass) {
                            case Some(sc) => current = sc
                            case None => current = None
                        }
                    }
                case _ => current = None
            }
        }
        None
    }
}

internal class ExternFields {
    private static let cache = ConcurrentHashMap<TypeInfo, ExternFields>()
    private let readables = HashMap<String, ReadableField>()
    private let mutables = HashMap<String, MutableField>()
    private let infos = HashMap<String, ExternFieldInfo>()
    private let ordered = ArrayList<ExternFieldInfo>()

    private ExternFields(public let classTypeInfo: ClassTypeInfo) {}

    public static func get(classTypeInfo: ClassTypeInfo): ExternFields {
        cache.computeIfAbsent(classTypeInfo) {
            build(classTypeInfo)
        }
    }

    private static func build(classTypeInfo: ClassTypeInfo): ExternFields {
        let result = ExternFields(classTypeInfo)
        if (let Some(accessors) <- ExternDataRegistry.accessorsOf(classTypeInfo)) {
            for (accessor in accessors) {
                let acc = accessor
                let getter: (Any) -> Any = { instance => acc.get(instance) }
                let setter: ?(Any, Any) -> Unit = if (acc.mutable) {
                    let fn: (Any, Any) -> Unit = { instance, value => acc.set(instance, value) }
                    Some(fn)
                } else {
                    None
                }
                let annotations: Collection<Annotation> = if (let Some(p) <- TypeMemberInfos.instanceProperty(classTypeInfo, acc.name)) {
                    p.annotations
                } else if (let Some(v) <- TypeMemberInfos.instanceVariable(classTypeInfo, acc.name)) {
                    v.annotations
                } else {
                    []
                }
                result.addField(acc.name, acc.typeInfo, acc.mutable, getter, setter, annotations)
            }
            return result
        }
        for (v in classTypeInfo.instanceVariables) {
            let variable = v
            let getter: (Any) -> Any = { instance => variable.getValue(asObject(instance)) }
            let setter: ?(Any, Any) -> Unit = if (variable.isMutable()) {
                let fn: (Any, Any) -> Unit = { instance, value => variable.setValue(asObject(instance), value) }
                Some(fn)
            } else {
                None
            }
            result.addField(variable.name, variable.typeInfo, variable.isMutable(), getter, setter, variable.annotations)
        }
        for (p in classTypeInfo.instanceProperties) {
            let property = p
            let getter: (Any) -> Any = { instance => property.getValue(asObject(instance)) }
            let setter: ?(Any, Any) -> Unit = if (property.isMutable()) {
                let fn: (Any, Any) -> Unit = { instance, value => property.setValue(asObject(instance), value) }
                Some(fn)
            } else {
                None
            }
            result.addField(property.name, property.typeInfo, property.isMutable(), getter, setter, property.annotations)
        }
        result
    }

    private static func asObject(instance: Any): Object {
        match (instance as Object) {
            case Some(o) => o
            case None => throw DataException(
                'ExternDataObject requires a class instance, got ${TypeInfo.of(instance)}')
        }
    }

    private func addField(
        name: String,
        typeInfo: TypeInfo,
        mutable: Bool,
        getter: (Any) -> Any,
        setter: ?(Any, Any) -> Unit,
        annotations: Collection<Annotation>
    ): Unit {
        if (readables.contains(name)) {
            throw DataException('duplicate field ${name}')
        }
        let info = ExternFieldInfo(name, classTypeInfo, typeInfo, mutable, getter, setter)
        infos[name] = info
        ordered.add(info)
        let dataGetter: (Any) -> Data = {
            instance => ExternDynamicConvert.valueToDataTyped(ExternDataSupport.readViaExtern(instance, name), info.typeInfo)
        }
        if (mutable) {
            let dataSetter: (Any, Data, UInt64) -> Bool = {
                instance, data, flag => ExternDataSupport.setFieldValue(info, instance, data, flag)
            }
            let field = MutableField(name, classTypeInfo, typeInfo, dataGetter, dataSetter)
            mutables[name] = field
            readables[name] = field
        } else {
            readables[name] = ReadonlyField(name, classTypeInfo, typeInfo, dataGetter)
        }
        let field = readables.get(name).getOrThrow()
        for (annotation in annotations) {
            if (let alias: FieldAlias <- annotation) {
                for (aliasName in alias.name.split(',')) {
                    addAlias(aliasName, field)
                }
            }
        }
    }

    private func addAlias(alias: String, field: ReadableField): Unit {
        if (alias.size == 0) {
            return
        }
        if (readables.addIfAbsent(alias, field).isSome()) {
            throw DataException('duplicate field ${alias}')
        }
        if (let mutableField: MutableField <- field) {
            mutables.addIfAbsent(alias, mutableField)
        }
    }

    public func size(): Int64 {
        readables.size
    }

    public func fields(): Iterator<ReadableField> {
        readables.values().iterator()
    }

    public func mutableFields(): Iterator<MutableField> {
        mutables.values().iterator()
    }

    public func readableField(name: String): ?ReadableField {
        readables.get(name)
    }

    public func mutableField(name: String): ?MutableField {
        mutables.get(name)
    }

    public func fieldInfo(name: String): ?ExternFieldInfo {
        infos.get(name)
    }

    public func orderedInfos(): Array<ExternFieldInfo> {
        ordered.toArray()
    }
}

internal class ExternDataSupport {
    private static let convertFunction: GlobalFunctionInfo = lookupConvertFunction()

    private static func lookupConvertFunction(): GlobalFunctionInfo {
        PackageInfo.get('fountain::f_data.base').getFunction('convert',
            [TypeInfo.of<Data>(), TypeInfo.of<UInt64>()])
    }

    public static func staticClassInfo<T>(): ClassTypeInfo {
        match (TypeInfo.of<T>()) {
            case cti: ClassTypeInfo => cti
            case _ => throw DataException('ExternDataObject requires a class type, got ${TypeInfo.of<T>()}')
        }
    }

    public static func createInstance(classTypeInfo: ClassTypeInfo): Any {
        for (ctor in classTypeInfo.constructors) {
            if (ctor.parameters.size == 0) {
                return ctor.apply([])
            }
        }
        throw DataException('cannot create instance of ${classTypeInfo}: no public zero-argument constructor')
    }

    public static func createTyped<T>(classTypeInfo: ClassTypeInfo): T {
        let value = createInstance(classTypeInfo)
        match (value as T) {
            case Some(v) => v
            case None => throw DataException('created instance of ${classTypeInfo} cannot be cast to target type')
        }
    }

    public static func readViaExtern(instance: Any, name: String): Any {
        let handle: Extern<ExternDataRuntime> = instance
        let member: Extern<ExternDataRuntime> = handle[name]
        ExternDataRuntime.fromExtern<Any>(member)
    }

    public static func writeViaExtern(instance: Any, name: String, value: Any): Unit {
        let handle: Extern<ExternDataRuntime> = instance
        handle[name] = value
    }

    public static func valueToData(value: Any): Data {
        if (let td: ToData <- value) {
            return td.toData()
        }
        match (value as Object) {
            case Some(obj) =>
                let dict = DataDict()
                let cti = ClassTypeInfo.of(obj)
                for (info in ExternFields.get(cti).orderedInfos()) {
                    dict.add(info.name,
                        ExternDynamicConvert.valueToDataTyped(readViaExtern(obj, info.name), info.typeInfo))
                }
                return dict
            case None => throw DataException('value is not convertible to Data')
        }
    }

    internal static func convertDataFields(fieldType: TypeInfo, data: Data,
        flag: DataConversionFlag): ?Any {
        let raw: Any = convertFunction.apply([fieldType], [data, flag])
        let optionType = TypeInfo.of(raw)
        let some = (optionType.getInstanceFunction('isSome', []).apply(raw, []) as Bool).getOrThrow()
        if (some) {
            let value: Any = optionType.getInstanceFunction('getOrThrow', []).apply(raw, [])
            Some<Any>(value)
        } else {
            None<Any>
        }
    }

    public static func setFieldValue(info: ExternFieldInfo, instance: Any, data: Data,
        flag: DataConversionFlag): Bool {
        let isOption = ExternDynamicConvert.isOptionType(info.typeInfo)
        if (data is DataNone) {
            if (isOption) {
                if ((flag & IGNORE_NONE) != 0) {
                    return false
                }
                match (ExternDynamicConvert.makeNoneValue(info.typeInfo)) {
                    case Some(noneValue) =>
                        writeViaExtern(instance, info.name, noneValue)
                        return true
                    case None => return false
                }
            }
            if ((flag & IGNORE_NONE) == 0) {
                throw DataException('data none for field ${info.name} of ${info.classTypeInfo}')
            }
            return false
        }
        if (ExternDynamicConvert.isDynamicType(info.typeInfo)) {
            match (ExternDynamicConvert.dataToValue(data, info.typeInfo, flag)) {
                case Some(value) =>
                    writeViaExtern(instance, info.name, value)
                    return true
                case None =>
                    if ((flag & IGNORE_FIELD_NOT_CONVERTABLE) == 0) {
                        throw DataException('data ${data} cannot be converted to ${info.typeInfo}')
                    }
                    return false
            }
        }
        let converted: ?Any = try {
            convertDataFields(info.typeInfo, data, flag)
        } catch (e: IllegalTypeException) {
            return setPlainFieldValue(info, instance, data, flag)
        }
        match (converted) {
            case Some(value) =>
                writeViaExtern(instance, info.name, unwrapDataAnyValue(value))
                true
            case None => false
        }
    }

    private static func unwrapDataAnyValue(value: Any): Any {
        match (value as DataAny) {
            case Some(any) => any.data
            case None => value
        }
    }

    private static func setPlainFieldValue(info: ExternFieldInfo, instance: Any, data: Data,
        flag: DataConversionFlag): Bool {
        match (info.typeInfo) {
            case fieldClass: ClassTypeInfo =>
                let current = info.get(instance)
                match (current as Object) {
                    case Some(existing) =>
                        populatePlain(ClassTypeInfo.of(existing), existing, data, flag)
                        true
                    case None =>
                        let created: Any = try {
                            createInstance(fieldClass)
                        } catch (e: DataException) {
                            if ((flag & IGNORE_FIELD_NOT_CONVERTABLE) == 0) {
                                throw e
                            }
                            return false
                        }
                        populatePlain(fieldClass, created, data, flag)
                        writeViaExtern(instance, info.name, created)
                        true
                }
            case _ =>
                if ((flag & IGNORE_FIELD_NOT_CONVERTABLE) == 0) {
                    throw DataException('data ${data} cannot be converted to ${info.typeInfo}')
                }
                false
        }
    }

    public static func populatePlain(classTypeInfo: ClassTypeInfo, target: Any, src: Data,
        flag: DataConversionFlag): Unit {
        match (src) {
            case any: DataAny => populatePlain(classTypeInfo, target, any.data, flag)
            case entries: Iterable<(String, Data)> =>
                let fields = ExternFields.get(classTypeInfo)
                for ((name, data) in entries) {
                    setPlainField(classTypeInfo, fields, target, name, data, flag)
                }
            case _ where (flag & IGNORE_FIELD_NOT_CONVERTABLE) == 0 => throw DataException(
                'src cannot be converted to ${classTypeInfo}')
            case _ => ()
        }
    }

    public static func setPlainField(classTypeInfo: ClassTypeInfo, fields: ExternFields, target: Any,
        name: String, data: Data, flag: DataConversionFlag): Unit {
        match (fields.mutableField(name)) {
            case Some(field) where field.set(target, data, flag: flag) => ()
            case Some(_) where (flag & IGNORE_FIELD_NOT_CONVERTABLE) == 0 => throw DataException(
                'source field ${name} in ${classTypeInfo} cannot be converted')
            case Some(_) => ()
            case _ where (flag & IGNORE_FIELD_NOT_FOUND) == 0 => throw DataException(
                'field name ${name} is not found from ${classTypeInfo}')
            case _ => ()
        }
    }
}
