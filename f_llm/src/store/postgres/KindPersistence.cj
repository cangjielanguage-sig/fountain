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
package fountain::f_llm.store.postgres

import fountain::f_orm.*

import fountain::f_llm.dao.postgres.*
import fountain::f_llm.store.*

/** PostgreSQL 记忆种类持久化（P1）：`llm_memory_kind` 的补种入口。 */
public class PostgresKindPersistence <: KindPersistence & RootService {
    public init() {
    }

    public func has(kind: String): Bool {
        dao<PostgresKindDAO>('postgres').kindHas(kind).isSome()
    }

    public func insert(kind: String, predefined: Bool): Unit {
        dao<PostgresKindDAO>('postgres').kindInsert(kind, predefined, MemoryKinds.weightOf(kind))
    }

    public func allCustom(): HashMap<Int64, ArrayList<String>> {
        let result = HashMap<Int64, ArrayList<String>>()
        for(row in dao<PostgresKindDAO>('postgres').kindAllCustom()){
            let userId = kindIntOf(row.get('user_id'))
            let kind = kindTextOf(row.get('kind'))
            if(kind.isEmpty()){
                continue
            }
            match(result.get(userId)){
                case Some(kinds) => kinds.add(kind)
                case None =>
                    let kinds = ArrayList<String>()
                    kinds.add(kind)
                    result[userId] = kinds
            }
        }
        result
    }

    public func insertCustom(userId: Int64, kind: String): Unit {
        dao<PostgresKindDAO>('postgres').kindInsertCustom(userId, kind, MemoryKinds.weightOf(kind))
    }

    public func deleteCustom(userId: Int64, kind: String): Unit {
        dao<PostgresKindDAO>('postgres').kindDeleteCustom(userId, kind)
        ()
    }
}

private func kindTextOf(value: ?Any): String {
    match(value){
        case Some(raw) =>
            match(raw){
                case text: String => text
                case option: Option<String> => option ?? ''
                case _ => ''
            }
        case None => ''
    }
}

private func kindIntOf(value: ?Any): Int64 {
    match(value){
        case Some(raw) =>
            match(raw){
                case number: Int64 => number
                case number: Int32 => Int64(number)
                // 可空列经 toMap 返回 Option<T>
                case option: Option<Int64> => option ?? 0
                case option: Option<Int32> => match(option){
                    case Some(number) => Int64(number)
                    case None => 0
                }
                case _ => 0
            }
        case None => 0
    }
}
