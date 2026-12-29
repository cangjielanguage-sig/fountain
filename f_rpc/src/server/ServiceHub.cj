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
package fountain::f_rpc.server

import std.collection.{ArrayQueue, HashSet}
import std.collection.concurrent.ConcurrentHashMap
import std.env
import std.fs.{File, exists}
import std.reflect.*

public struct ServiceHub {
    private init(){}
    private static let version = extractVersion()
    private static let exactlyVersion = ServerConfig.exactlyVersion
    private static let hub = ConcurrentHashMap<ServiceMeta, (String, Array<DataAny>) -> ToData>()
    public static func register<T>(funcName: String, argTypes: Array<TypeInfo>, weight: Float64, fn: (String, Array<DataAny>) -> ToData): Unit where T <: Object {
        let classInfo = ClassTypeInfo.of<T>()
        let name = if(let Some(beanMeta) <- classInfo.findAnnotation<BeanMeta>()){
            beanMeta.name
        }else{
            ''
        }
        let argTypeNames = Array<String>(argTypes.size){i => argTypes[i].qualifiedName}
        let beanName = if(name.size > 0){
            name
        }else{
            '<UnspecifiedName>'
        }
        let argTypeNameStr = argTypeNames.toString().replace('[', '').replace(']', '')
        rpclog.debug{'[FOUNTAIN_RPC.${SKELETON}] [${beanName}(${version})]class-${classInfo.qualifiedName}.${funcName}(${argTypeNameStr});${exactlyVersion}'}
        let types = HashSet<String>()
        let q = ArrayQueue<TypeInfo>()
        q.add(classInfo)
        while(let Some(t) <- q.remove()){
            if(let ti: InterfaceTypeInfo <- t && 
               try{
                   ti.getInstanceFunction(funcName, argTypes)
               }catch(_){
                   None<InstanceFunctionInfo>
               }.isSome()){
                //如果在try块返回true，在catch块返回false，可能会由于getInstanceFunction的结果没有实际应用而被编译器剪枝。
                //并不确定是否发生这种情况，但是以防万一，而改为这种方式
                types.add(ti.qualifiedName)//只要判定当前接口拥有这个函数声明，这个接口和之前遍历过的子接口都要注册这个函数
                for(tin in types){
                    var meta = ServiceMeta(version, name, tin, funcName, argTypeNames, weight, exactlyVersion: exactlyVersion)
                    let m1 = meta
                    rpclog.debug{'[FOUNTAIN_RPC.${SKELETON}] [${beanName}(${version})]interface-${tin}.${funcName}(${argTypeNameStr});${hub.contains(m1)}'}
                    hub.addIfAbsent(meta, fn)
                    meta = ServiceMeta('*', name, tin, funcName, argTypeNames, weight, exactlyVersion: exactlyVersion)
                    let m2 = meta
                    rpclog.debug{'[FOUNTAIN_RPC.${SKELETON}] [${beanName}(*)]interface-${tin}.${funcName}(${argTypeNameStr});${hub.contains(m2)}'}
                    hub.addIfAbsent(meta, fn)
                    if(name.size != 0){
                        meta = ServiceMeta(version, '', tin, funcName, argTypeNames, weight, exactlyVersion: exactlyVersion)
                        let m3 = meta
                        rpclog.debug{'[FOUNTAIN_RPC.${SKELETON}] [<WithoutName>(${version})]interface-${tin}.${funcName}(${argTypeNameStr});${hub.contains(m3)}'}
                        hub.addIfAbsent(meta, fn)
                        meta = ServiceMeta('*', '', tin, funcName, argTypeNames, weight, exactlyVersion: exactlyVersion)
                        let m4 = meta
                        rpclog.debug{'[FOUNTAIN_RPC.${SKELETON}] [<WithoutName>(*)]interface-${tin}.${funcName}(${argTypeNameStr});${hub.contains(m4)}'}
                        hub.addIfAbsent(meta, fn)
                    }
                }
            }
            if(let cti: ClassTypeInfo <- t && cti != ClassTypeInfo.of<Object>() && let Some(sti) <- cti.superClass && sti != ClassTypeInfo.of<Object>() && sti != cti){
                q.add(sti)
            }
            func isNotStdInterface(sti: InterfaceTypeInfo){
                if(sti == TypeInfo.of<Any>() || sti == t){
                    return false
                }
                let qualifiedName = sti.qualifiedName
                // 只排除标准库接口。曾经连 `fountain::` 前缀一起排除，导致“应用接口恰好也在 fountain:: 下”
                // （例如 demo 的 fountain::rpcdef.EchoRPC）永远遍历不到 ⇒ 骨架注册不进去 ⇒ 服务列表为空。
                // 真正决定“要不要注册”的是下面的 getInstanceFunction 判定，前缀过滤只需挡住标准库。
                !(qualifiedName.startsWith('std.') || 
                  qualifiedName.startsWith('Equatable') || qualifiedName.startsWith('Comparable') || 
                  qualifiedName.startsWith('Iterable') || qualifiedName.startsWith('Collection') || 
                  qualifiedName.startsWith('Equal') || qualifiedName.startsWith('NotEqual') ||
                  qualifiedName.startsWith('Less') || qualifiedName.startsWith('LessOrEqual') ||
                  qualifiedName.startsWith('Greater') || qualifiedName.startsWith('GreaterOrEqual'))
            }
            for(sti in t.superInterfaces where isNotStdInterface(sti)){
                q.add(sti)
            }
        }
    }
    internal static func call(message: RPCMessage): Data {
        let meta = message.meta
        hub[meta](meta.name, message.params).toData()
    }
    internal static prop metas: Array<ServiceMeta> {
        get(){
            let itr = hub.iterator().map{e => e[0]}
            Array<ServiceMeta>(hub.size){_ => itr.next().getOrThrow()}
        }
    }
    private static func stripTomlValue(raw: String): String {
        let trimmed = raw.trimAscii()
        if (trimmed.isEmpty()) {
            return ''
        }
        let delim = trimmed[0]
        if (delim == b'"' || delim == b'\'') {
            let rest = trimmed[1..]
            match (rest.indexOf(delim)) {
                case Some(endIdx) => return rest[0..endIdx].trimAscii()
                case None => return rest.trimAscii()
            }
        }
        match (trimmed.indexOf(b'#')) {
            case Some(commentIdx) => trimmed[0..commentIdx].trimAscii()
            case None => trimmed
        }
    }
    private static func extractVersionFromToml(cjpm: String): ?String {
        var inPackage = false
        var fallback = None<String>
        for (rawLine in cjpm.lines()) {
            let line = rawLine.trimAscii()
            if (line.isEmpty() || line.startsWith('#')) {
                continue
            }
            if (line.startsWith('[')) {
                inPackage = line == '[package]' || line.startsWith('[package]')
                continue
            }
            if (let Some(eqIdx) <- line.indexOf(b'=')) {
                let key = line[0..eqIdx].trimAscii()
                if (key == 'version') {
                    let parsed = stripTomlValue(line[eqIdx + 1..])
                    if (!parsed.isEmpty()) {
                        if (inPackage) {
                            return Some(parsed)
                        }
                        if (fallback.isNone()) {
                            fallback = Some(parsed)
                        }
                    }
                }
            }
        }
        fallback
    }
    private static func extractVersion(): String {
        let path = env.getWorkingDirectory().join('cjpm.toml')
        if (!exists(path)) {
            throw RPCVersionException('There is no cjpm.toml in ${env.getWorkingDirectory()}')
        }
        let cjpm = try {
            path |> File.readFrom |> String.fromUtf8
        } catch (e: Exception) {
            throw RPCVersionException('Failed to read cjpm.toml in ${env.getWorkingDirectory()}', e)
        }
        match (extractVersionFromToml(cjpm)) {
            case Some(v) => v
            case None => throw RPCVersionException('There is no version in cjpm.toml which is in ${env.getWorkingDirectory()}')
        }
    }
}
public class RPCVersionException <: BaseException {
    public init() {}

    public init(message: String) {
        super(message)
    }
    public init(caused: Exception) {
        super(caused)
    }
    public init(message: String, caused: Exception) {
        super(message, caused)
    }
}