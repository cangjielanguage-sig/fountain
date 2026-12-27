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
import fountain::f_base.TypeMemberInfos

public class ExternDataObject<T> <: SimpleDataObject & Collection<(String, Data)> & NamedData {
    public ExternDataObject(public let data: T) {
        let _ = classInfo
    }

    private prop classInfo: ClassTypeInfo {
        get() {
            let any: Any = data
            match (any as Object) {
                case Some(o) => ClassTypeInfo.of(o)
                case None => throw DataException('ExternDataObject requires a class instance, got ${TypeInfo.of<T>()}')
            }
        }
    }

    private func fieldsMeta(): ExternFields {
        ExternFields.get(classInfo)
    }

    public func getData(): Any {
        data
    }

    public prop typeInfo: TypeInfo {
        get() {
            classInfo
        }
    }

    public prop size: Int64 {
        get() {
            fieldsMeta().size()
        }
    }

    public func isEmpty(): Bool {
        size == 0
    }

    public func iterator(): Iterator<(String, Data)> {
        let list = ArrayList<(String, Data)>()
        for (field in fieldsMeta().fields()) {
            list.add((field.name, field.get(data)))
        }
        list.iterator()
    }

    public func fields(): Iterator<ReadableField> {
        fieldsMeta().fields()
    }

    public func mutableFields(): Iterator<MutableField> {
        fieldsMeta().mutableFields()
    }

    public func get(name: String): ?Data {
        fieldsMeta().readableField(name)?.get(data)
    }

    public func get<V>(name: String, flag: DataConversionFlag): ?V where V <: DataFields<V> {
        match (get(name)) {
            case Some(x) => match (V.tryFromData(x, flag)) {
                case x: ?V => x
                case x: V => x
                case _ where (flag & IGNORE_FIELD_NOT_FOUND) == 0 => throw DataException(
                    'field ${name} is not found in ${classInfo}')
                case _ => None<V>
            }
            case _ where (flag & IGNORE_FIELD_NOT_FOUND) == 0 => throw DataException(
                'field ${name} is not found in ${classInfo}')
            case _ => None<V>
        }
    }

    public func set(name: String, value: Data, flag: DataConversionFlag): Unit {
        ExternDataSupport.setPlainField(classInfo, fieldsMeta(), data, name, value, flag)
    }

    public func set(name: String, value: Data): Unit {
        set(name, value, DEFAULT_DATA_FLAG)
    }

    public func annotations(name: String): Collection<Annotation> {
        if (let Some(p) <- TypeMemberInfos.instanceProperty(classInfo, name)) {
            p.annotations
        } else if (let Some(v) <- TypeMemberInfos.instanceVariable(classInfo, name)) {
            v.annotations
        } else {
            []
        }
    }

    public func annotation<A>(name: String): ?A where A <: Annotation {
        if (let Some(p) <- TypeMemberInfos.instanceProperty(classInfo, name)) {
            p.findAnnotation<A>()
        } else if (let Some(v) <- TypeMemberInfos.instanceVariable(classInfo, name)) {
            v.findAnnotation<A>()
        } else {
            None
        }
    }

    public operator func [](name: String): Data {
        get(name).getOrThrow {DataException('field ${name} is not found in ${classInfo}')}
    }

    public operator func [](name: String, value!: Data): Unit {
        set(name, value)
    }

    public func toString(): String {
        match (data) {
            case x: ToString => x.toString()
            case x =>
                let s = StringGenerator()
                s.append("{")
                for ((k, v) in this) {
                    if (s.size > 1) {
                        s.append(",")
                    }
                    s.append('"').append(k).append('":').append(v)
                }
                s.append("}")
                s.toString()
        }
    }

    public func dataCreator(): () -> SimpleDataObject {
        let cti = classInfo
        {
            =>
            let created: SimpleDataObject = ExternDataObject<T>(ExternDataSupport.createTyped<T>(cti))
            created
        }
    }

    public static func populate(src: Data, target: T, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?T {
        let targetData = ExternDataObject<T>(target)
        ExternDataSupport.populatePlain(targetData.classInfo, target, src, flag)
        target
    }

    public static func populate(src: Data, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?T {
        if ((flag & DEEP) == 0 && let d: ExternDataObject<T> <- src) {
            return d.data
        }
        let cti = ExternDataSupport.staticClassInfo<T>()
        let instance = ExternDataSupport.createTyped<T>(cti)
        populate(src, instance, flag: flag)
    }

    public static func populate<S>(src: S, target: T, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?T
        where S <: ObjectData<S> {
        populate(DataObject<S>(src), target, flag: flag)
    }

    public static func populate<S>(src: S, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?T
        where S <: ObjectData<S> {
        populate(DataObject<S>(src), flag: flag)
    }

    /** 将 Option<T> 转为 Data：None 为 DataNone，Some(v) 为 v 的数据表示（普通类递归为 DataDict）。 */
    public static func optionToData(value: Option<T>): Data {
        ExternDynamicConvert.valueToDataTyped(value, TypeInfo.of<Option<T>>())
    }

    /** 从 Data 还原 Option<T>：DataNone 得 None，其余与 populate(src) 相同。 */
    public static func populateOption(src: Data, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?Option<T> {
        match (ExternDynamicConvert.dataToValue(src, TypeInfo.of<Option<T>>(), flag)) {
            case Some(v) =>
                match (v as Option<T>) {
                    case Some(o) => Some<Option<T>>(o)
                    case None => None<Option<T>>
                }
            case None => None<Option<T>>
        }
    }

    /** Option 目标重载：Some 目标原地填充；DataNone 在未设置 IGNORE_NONE 时返回 None；新建 Some 需 T 有无参构造。 */
    public static func populate(src: Data, target: Option<T>, flag!: DataConversionFlag = DEFAULT_DATA_FLAG): ?Option<T> {
        match (target) {
            case Some(existing) =>
                if (src is DataNone) {
                    if ((flag & IGNORE_NONE) == 0) {
                        return Some<Option<T>>(None<T>)
                    }
                    return Some<Option<T>>(target)
                }
                let targetData = ExternDataObject<T>(existing)
                ExternDataSupport.populatePlain(targetData.classInfo, existing, src, flag)
                Some<Option<T>>(target)
            case None => populateOption(src, flag: flag)
        }
    }
}
