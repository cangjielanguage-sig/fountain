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

import std.collection.*
import std.collection.concurrent.ConcurrentHashMap
import std.reflect.*

/**
 * 动态转换结果：`ok=false` 表示当前 flag 下应忽略/失败，由调用方按 flag 决定抛异常或跳过。
 */
public class ExternConvertResult {
    public ExternConvertResult(public let ok: Bool, public let value: Any) {}

    public static func success(value: Any): ExternConvertResult {
        ExternConvertResult(true, value)
    }

    public static func failed(): ExternConvertResult {
        ExternConvertResult(false, 0)
    }
}

private class ExternTypeShape {
    public ExternTypeShape(public let base: String, public let args: ArrayList<String>) {}
}

private func splitExternTypeArgs(text: String): ArrayList<String> {
    let result = ArrayList<String>()
    var start = 0
    var i = 0
    var angle = 0
    var paren = 0
    let n = text.size
    while (i < n) {
        let c = text[i]
        if (c == b'<') {
            angle++
        } else if (c == b'>') {
            if (angle > 0) {
                angle--
            }
        } else if (c == b'(') {
            paren++
        } else if (c == b')') {
            if (paren > 0) {
                paren--
            }
        } else if (c == b',' && angle == 0 && paren == 0) {
            result.add(text[start .. i])
            start = i + 1
        }
        i++
    }
    result.add(text[start .. n])
    result
}

private func parseExternTypeShape(typeInfo: TypeInfo): ?ExternTypeShape {
    let text = typeInfo.qualifiedName
    let lt = text.indexOf("<") ?? -1
    if (lt <= 0 || !text.endsWith(">")) {
        return None
    }
    let base = text[0 .. lt].trimAscii()
    let inner = text[lt + 1 .. text.size - 1]
    let args = ArrayList<String>()
    for (part in splitExternTypeArgs(inner)) {
        let trimmed = part.trimAscii()
        if (!trimmed.isEmpty()) {
            args.add(trimmed)
        }
    }
    Some(ExternTypeShape(base, args))
}

private func simpleExternTypeBase(base: String): String {
    let dot = base.lastIndexOf(".") ?? -1
    if (dot >= 0 && dot + 1 < base.size) {
        base[dot + 1 .. base.size]
    } else {
        base
    }
}

private func externListConverterName(name: String): ?String {
    match (name) {
        case "Array" => Some("externArrayFromData")
        case "ArrayList" => Some("externArrayListFromData")
        case "LinkedList" => Some("externLinkedListFromData")
        case "HashSet" => Some("externHashSetFromData")
        case "TreeSet" => Some("externTreeSetFromData")
        case "LinkedHashSet" => Some("externLinkedHashSetFromData")
        case _ => None
    }
}

private func externMapConverterName(name: String): ?String {
    match (name) {
        case "HashMap" => Some("externHashMapFromData")
        case "LinkedHashMap" => Some("externLinkedHashMapFromData")
        case "TreeMap" => Some("externTreeMapFromData")
        case "ConcurrentHashMap" => Some("externConcurrentHashMapFromData")
        case _ => None
    }
}

private class ExternReflectFunctions {
    private static let cache = ConcurrentHashMap<String, GlobalFunctionInfo>()

    public static func get(name: String): GlobalFunctionInfo {
        if (let Some(f) <- cache.get(name)) {
            return f
        }
        let fns = PackageInfo.get('fountain::f_data.base').getFunctions(name)
        if (fns.size == 0) {
            throw DataException('reflection function ${name} not found')
        }
        let info = fns[0]
        cache.addIfAbsent(name, info)
        info
    }

    public static func invoke(name: String, genericArgs: Array<TypeInfo>, args: Array<Any>): Any {
        get(name).apply(genericArgs, args)
    }

    public static func invokeResult(name: String, genericArgs: Array<TypeInfo>, args: Array<Any>): ExternConvertResult {
        let raw = invoke(name, genericArgs, args)
        match (raw as ExternConvertResult) {
            case Some(r) => r
            case None => ExternConvertResult.failed()
        }
    }

    public static func invokeData(name: String, genericArgs: Array<TypeInfo>, args: Array<Any>): Data {
        let raw = invoke(name, genericArgs, args)
        match (raw as Data) {
            case Some(d) => d
            case None => throw DataException('reflection function ${name} did not return Data')
        }
    }
}

internal class ExternDynamicConvert {
    public static func isOptionType(typeInfo: TypeInfo): Bool {
        match (parseExternTypeShape(typeInfo)) {
            case Some(sh) =>
                simpleExternTypeBase(sh.base) == "Option" && sh.args.size == 1
            case None => false
        }
    }

    public static func isDynamicType(typeInfo: TypeInfo): Bool {
        match (parseExternTypeShape(typeInfo)) {
            case Some(sh) =>
                let b = simpleExternTypeBase(sh.base)
                (b == "Option" && sh.args.size == 1) ||
                    (externListConverterName(b).isSome() && sh.args.size == 1) ||
                    (externMapConverterName(b).isSome() && sh.args.size == 2)
            case None => false
        }
    }

    public static func unwrapDataAny(data: Data): Data {
        var current = data
        while (let any: DataAny <- current) {
            current = any.data
        }
        current
    }

    public static func valueToDataTyped(value: Any, typeInfo: TypeInfo): Data {
        if (let td: ToData <- value) {
            return td.toData()
        }
        match (parseExternTypeShape(typeInfo)) {
            case Some(sh) =>
                let b = simpleExternTypeBase(sh.base)
                if (b == "Option" && sh.args.size == 1) {
                    let uInfo = TypeInfo.get(sh.args[0])
                    return ExternReflectFunctions.invokeData("externOptionToData", [uInfo], [value])
                }
                if (externListConverterName(b).isSome() && sh.args.size == 1) {
                    let uInfo = TypeInfo.get(sh.args[0])
                    return ExternReflectFunctions.invokeData("externIterableToData", [uInfo], [value])
                }
                if (externMapConverterName(b).isSome() && sh.args.size == 2) {
                    let kInfo = TypeInfo.get(sh.args[0])
                    let vInfo = TypeInfo.get(sh.args[1])
                    return ExternReflectFunctions.invokeData("externMapToData", [kInfo, vInfo], [value])
                }
            case None => ()
        }
        ExternDataSupport.valueToData(value)
    }

    public static func dataToValue(data: Data, typeInfo: TypeInfo, flag: DataConversionFlag): ?Any {
        let actual = unwrapDataAny(data)
        match (parseExternTypeShape(typeInfo)) {
            case Some(sh) =>
                let b = simpleExternTypeBase(sh.base)
                if (b == "Option" && sh.args.size == 1) {
                    let uInfo = TypeInfo.get(sh.args[0])
                    let r = ExternReflectFunctions.invokeResult("externOptionFromData", [uInfo], [actual, flag])
                    if (r.ok) {
                        return Some<Any>(r.value)
                    }
                    return None<Any>
                }
                if (let Some(fnName) <- externListConverterName(b)) {
                    if (sh.args.size != 1) {
                        throw DataException('invalid generic arity for ${typeInfo}')
                    }
                    let uInfo = TypeInfo.get(sh.args[0])
                    let r = ExternReflectFunctions.invokeResult(fnName, [uInfo], [actual, flag])
                    if (r.ok) {
                        return Some<Any>(r.value)
                    }
                    return None<Any>
                }
                if (let Some(fnName) <- externMapConverterName(b)) {
                    if (sh.args.size != 2) {
                        throw DataException('invalid generic arity for ${typeInfo}')
                    }
                    let kInfo = TypeInfo.get(sh.args[0])
                    let vInfo = TypeInfo.get(sh.args[1])
                    let r = ExternReflectFunctions.invokeResult(fnName, [kInfo, vInfo], [actual, flag])
                    if (r.ok) {
                        return Some<Any>(r.value)
                    }
                    return None<Any>
                }
            case None => ()
        }
        match (typeInfo) {
            case cti: ClassTypeInfo =>
                let converted: ?Any = try {
                    ExternDataSupport.convertDataFields(typeInfo, actual, flag)
                } catch (e: IllegalTypeException) {
                    let r = ExternReflectFunctions.invokeResult("externClassFromData", [typeInfo], [actual, flag])
                    if (r.ok) {
                        return Some<Any>(r.value)
                    }
                    return None<Any>
                }
                converted
            case _ =>
                try {
                    ExternDataSupport.convertDataFields(typeInfo, actual, flag)
                } catch (e: IllegalTypeException) {
                    None<Any>
                }
        }
    }

    public static func makeNoneValue(typeInfo: TypeInfo): ?Any {
        match (parseExternTypeShape(typeInfo)) {
            case Some(sh) where simpleExternTypeBase(sh.base) == "Option" && sh.args.size == 1 =>
                let uInfo = TypeInfo.get(sh.args[0])
                let r = ExternReflectFunctions.invokeResult("externNoneValue", [uInfo], Array<Any>())
                if (r.ok) {
                    Some<Any>(r.value)
                } else {
                    None<Any>
                }
            case _ => None<Any>
        }
    }

    public static func listDataElements(data: Data): ArrayList<Data> {
        let actual = unwrapDataAny(data)
        let result = ArrayList<Data>()
        match (actual) {
            case itr: Iterable<Data> =>
                for (d in itr) {
                    result.add(d)
                }
            case _ => result.add(actual)
        }
        result
    }

    public static func mapDataPairs(data: Data): ArrayList<(Data, Data)> {
        let actual = unwrapDataAny(data)
        let result = ArrayList<(Data, Data)>()
        match (actual) {
            case itr: Iterable<(Data, Data)> =>
                for (p in itr) {
                    result.add(p)
                }
            case itr: Iterable<(String, Data)> =>
                for ((k, v) in itr) {
                    result.add((k.toData(), v))
                }
            case _ => ()
        }
        result
    }
}

private func externNeedsFail(flag: DataConversionFlag): Bool {
    !ignoreNotConvertable(flag)
}

public func externOptionToData<U>(value: Option<U>): Data {
    match (value) {
        case Some(v) => ExternDynamicConvert.valueToDataTyped(v, TypeInfo.of<U>())
        case None => DataNone.INSTANCE
    }
}

public func externIterableToData<U>(value: Any): Data {
    let list = DataList()
    match (value as Iterable<U>) {
        case Some(itr) =>
            for (item in itr) {
                list.add(ExternDynamicConvert.valueToDataTyped(item, TypeInfo.of<U>()))
            }
        case None => throw DataException('value is not an iterable of ${TypeInfo.of<U>()}')
    }
    list
}

public func externMapToData<K, V>(value: Any): Data {
    let tuples = DataTuples()
    match (value as Iterable<(K, V)>) {
        case Some(itr) =>
            for ((k, v) in itr) {
                tuples.add(ExternDynamicConvert.valueToDataTyped(k, TypeInfo.of<K>()),
                    ExternDynamicConvert.valueToDataTyped(v, TypeInfo.of<V>()))
            }
        case None => throw DataException('value is not a map of ${TypeInfo.of<K>()} -> ${TypeInfo.of<V>()}')
    }
    tuples
}

public func externOptionFromData<U>(data: Data, flag: DataConversionFlag): ExternConvertResult {
    let actual = ExternDynamicConvert.unwrapDataAny(data)
    if (actual is DataNone) {
        return ExternConvertResult.success(None<U>)
    }
    try {
        match (ExternDynamicConvert.dataToValue(actual, TypeInfo.of<U>(), flag)) {
            case Some(v) =>
                match (v as U) {
                    case Some(x) => ExternConvertResult.success(Some<U>(x))
                    case None => ExternConvertResult.failed()
                }
            case None => ExternConvertResult.failed()
        }
    } catch (e: DataException) {
        ExternConvertResult.failed()
    }
}

public func externNoneValue<U>(): ExternConvertResult {
    ExternConvertResult.success(None<U>)
}

public func externClassFromData<T>(data: Data, flag: DataConversionFlag): ExternConvertResult {
    try {
        match (ExternDataObject<T>.populate(data, flag: flag)) {
            case Some(v) => ExternConvertResult.success(v)
            case None => ExternConvertResult.failed()
        }
    } catch (e: DataException) {
        ExternConvertResult.failed()
    }
}

private func fillExternListFromData<U>(data: Data, flag: DataConversionFlag): ?ArrayList<U> {
    let target = ArrayList<U>()
    for (d in ExternDynamicConvert.listDataElements(data)) {
        match (ExternDynamicConvert.dataToValue(d, TypeInfo.of<U>(), flag)) {
            case Some(v) =>
                match (v as U) {
                    case Some(x) => target.add(x)
                    case None =>
                        if (externNeedsFail(flag)) {
                            return None<ArrayList<U>>
                        }
                }
            case None =>
                if (externNeedsFail(flag)) {
                    return None<ArrayList<U>>
                }
        }
    }
    Some<ArrayList<U>>(target)
}

public func externArrayListFromData<U>(data: Data, flag: DataConversionFlag): ExternConvertResult {
    try {
        match (fillExternListFromData<U>(data, flag)) {
            case Some(list) => ExternConvertResult.success(list)
            case None => ExternConvertResult.failed()
        }
    } catch (e: DataException) {
        ExternConvertResult.failed()
    }
}

public func externArrayFromData<U>(data: Data, flag: DataConversionFlag): ExternConvertResult {
    match (externArrayListFromData<U>(data, flag)) {
        case r where r.ok =>
            match (r.value as ArrayList<U>) {
                case Some(list) => ExternConvertResult.success(list.toArray())
                case None => ExternConvertResult.failed()
            }
        case _ => ExternConvertResult.failed()
    }
}

public func externLinkedListFromData<U>(data: Data, flag: DataConversionFlag): ExternConvertResult {
    try {
        let target = LinkedList<U>()
        for (d in ExternDynamicConvert.listDataElements(data)) {
            match (ExternDynamicConvert.dataToValue(d, TypeInfo.of<U>(), flag)) {
                case Some(v) =>
                    match (v as U) {
                        case Some(x) => target.addLast(x)
                        case None =>
                            if (externNeedsFail(flag)) {
                                return ExternConvertResult.failed()
                            }
                    }
                case None =>
                    if (externNeedsFail(flag)) {
                        return ExternConvertResult.failed()
                    }
            }
        }
        ExternConvertResult.success(target)
    } catch (e: DataException) {
        ExternConvertResult.failed()
    }
}

public func externHashSetFromData<U>(data: Data, flag: DataConversionFlag): ExternConvertResult
    where U <: Hashable & Equatable<U> {
    try {
        let target = HashSet<U>()
        for (d in ExternDynamicConvert.listDataElements(data)) {
            match (ExternDynamicConvert.dataToValue(d, TypeInfo.of<U>(), flag)) {
                case Some(v) =>
                    match (v as U) {
                        case Some(x) => target.add(x)
                        case None =>
                            if (externNeedsFail(flag)) {
                                return ExternConvertResult.failed()
                            }
                    }
                case None =>
                    if (externNeedsFail(flag)) {
                        return ExternConvertResult.failed()
                    }
            }
        }
        ExternConvertResult.success(target)
    } catch (e: DataException) {
        ExternConvertResult.failed()
    }
}

public func externTreeSetFromData<U>(data: Data, flag: DataConversionFlag): ExternConvertResult
    where U <: Comparable<U> {
    try {
        let target = TreeSet<U>()
        for (d in ExternDynamicConvert.listDataElements(data)) {
            match (ExternDynamicConvert.dataToValue(d, TypeInfo.of<U>(), flag)) {
                case Some(v) =>
                    match (v as U) {
                        case Some(x) => target.add(x)
                        case None =>
                            if (externNeedsFail(flag)) {
                                return ExternConvertResult.failed()
                            }
                    }
                case None =>
                    if (externNeedsFail(flag)) {
                        return ExternConvertResult.failed()
                    }
            }
        }
        ExternConvertResult.success(target)
    } catch (e: DataException) {
        ExternConvertResult.failed()
    }
}

public func externLinkedHashSetFromData<U>(data: Data, flag: DataConversionFlag): ExternConvertResult
    where U <: Hashable & Equatable<U> {
    try {
        let target = LinkedHashSet<U>()
        for (d in ExternDynamicConvert.listDataElements(data)) {
            match (ExternDynamicConvert.dataToValue(d, TypeInfo.of<U>(), flag)) {
                case Some(v) =>
                    match (v as U) {
                        case Some(x) => target.add(x)
                        case None =>
                            if (externNeedsFail(flag)) {
                                return ExternConvertResult.failed()
                            }
                    }
                case None =>
                    if (externNeedsFail(flag)) {
                        return ExternConvertResult.failed()
                    }
            }
        }
        ExternConvertResult.success(target)
    } catch (e: DataException) {
        ExternConvertResult.failed()
    }
}

private func fillExternMapFromData<K, V>(data: Data, flag: DataConversionFlag,
    put: (K, V) -> Unit): Bool {
    try {
        for ((dk, dv) in ExternDynamicConvert.mapDataPairs(data)) {
            let kOpt = ExternDynamicConvert.dataToValue(dk, TypeInfo.of<K>(), flag)
            let vOpt = ExternDynamicConvert.dataToValue(dv, TypeInfo.of<V>(), flag)
            if (let Some(kv) <- kOpt && let Some(vv) <- vOpt) {
                if (let Some(k) <- (kv as K) && let Some(v) <- (vv as V)) {
                    put(k, v)
                } else if (externNeedsFail(flag)) {
                    return false
                }
            } else if (externNeedsFail(flag)) {
                return false
            }
        }
        true
    } catch (e: DataException) {
        false
    }
}

public func externHashMapFromData<K, V>(data: Data, flag: DataConversionFlag): ExternConvertResult
    where K <: Hashable & Equatable<K> {
    let target = HashMap<K, V>()
    if (fillExternMapFromData<K, V>(data, flag, {k, v => target[k] = v})) {
        ExternConvertResult.success(target)
    } else {
        ExternConvertResult.failed()
    }
}

public func externLinkedHashMapFromData<K, V>(data: Data, flag: DataConversionFlag): ExternConvertResult
    where K <: Hashable & Equatable<K> {
    let target = LinkedHashMap<K, V>()
    if (fillExternMapFromData<K, V>(data, flag, {k, v => target[k] = v})) {
        ExternConvertResult.success(target)
    } else {
        ExternConvertResult.failed()
    }
}

public func externTreeMapFromData<K, V>(data: Data, flag: DataConversionFlag): ExternConvertResult
    where K <: Comparable<K> {
    let target = TreeMap<K, V>()
    if (fillExternMapFromData<K, V>(data, flag, {k, v => target[k] = v})) {
        ExternConvertResult.success(target)
    } else {
        ExternConvertResult.failed()
    }
}

public func externConcurrentHashMapFromData<K, V>(data: Data, flag: DataConversionFlag): ExternConvertResult
    where K <: Hashable & Equatable<K> {
    let target = ConcurrentHashMap<K, V>()
    if (fillExternMapFromData<K, V>(data, flag, {k, v => target[k] = v})) {
        ExternConvertResult.success(target)
    } else {
        ExternConvertResult.failed()
    }
}
