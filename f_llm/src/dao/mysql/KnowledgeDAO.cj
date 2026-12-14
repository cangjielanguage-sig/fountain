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
package fountain::f_llm.dao.mysql

import std.collection.*
import fountain::f_base.StringGenerator

import fountain::f_orm.*
import fountain::f_orm.macros.*

/** MySQL 知识文档 DAO（3.3）：同 docId 覆盖写。 */
@DAO
public interface MySqlKnowledgeDAO <: RootDAO {
    func docGet(docId: String): ?Map<String, Any> {
        let sql = '''
            SELECT title, content FROM llm_document WHERE doc_id = ${arg(docId)}
        '''
        let row = executor.setSql(sql).firstToMap()
        if(row.isEmpty()){
            None
        }else{
            Some<Map<String, Any>>(row)
        }
    }

    func docUpsert(docId: String, title: String, content: String): Unit {
        let sql = '''
            INSERT INTO llm_document (doc_id, title, content, update_time)
            VALUES (${arg(docId)}, ${arg(title)}, ${arg(content)}, UTC_TIMESTAMP())
            ON DUPLICATE KEY UPDATE
                title = VALUES(title),
                content = VALUES(content),
                update_time = UTC_TIMESTAMP()
        '''
        executor.setSql(sql).update
    }

    func docDelete(docId: String): Int64 {
        let sql = 'DELETE FROM llm_document WHERE doc_id = ${arg(docId)}'
        let deleted = executor.setSql(sql).update
        return deleted
    }

    func chunkDelete(docId: String): Int64 {
        let sql = 'DELETE FROM llm_document_chunk WHERE doc_id = ${arg(docId)}'
        let deleted = executor.setSql(sql).update
        return deleted
    }

    func chunkInsert(docId: String, seq: Int64, content: String): Unit {
        let sql = '''
            INSERT INTO llm_document_chunk (doc_id, seq, content, update_time)
            VALUES (${arg(docId)}, ${arg(seq)}, ${arg(content)}, UTC_TIMESTAMP())
        '''
        executor.setSql(sql).update
    }

    /** 带块向量的写入：myvector_construct 只接受字面量，向量文本转义后内联 */
    func chunkInsertVector(docId: String, seq: Int64, content: String, vector: String): Unit {
        let sql = '''
            INSERT INTO llm_document_chunk (doc_id, seq, content, content_vec, update_time)
            VALUES (${arg(docId)}, ${arg(seq)}, ${arg(content)},
                    myvector_construct('${daoEscape(vector)}'), UTC_TIMESTAMP())
        '''
        executor.setSql(sql).update
    }

    /** MyVector 的 `MYVECTOR_IS_ANN` 需要 `db.table.column`，当前库名运行时取 */
    func chunkCurrentDatabase(): ?Map<String, Any> {
        let row = executor.setSql('SELECT DATABASE() AS db').firstToMap()
        if(row.isEmpty()){
            None
        }else{
            Some<Map<String, Any>>(row)
        }
    }

    /**
     * dense 召回：`myvector_distance` 是余弦距离，调用方换算成相似度。
     *
     * MyVector 的 `MYVECTOR_IS_ANN` / `myvector_construct` 是 prepare 期重写成
     * JSON_TABLE 的扩展，参数与过滤子查询都必须是字面量（实测 1064：
     * `near '?', 'id', ...` 与 `near '? AND namespace in (?) )) _mvjson ...`）。
     * 因此这里字符串一律经 [daoEscape] 转义、整数直接格式化，不走占位符；
     * 其余非 ANN 的 SQL 仍全部用占位符。
     */
    func chunkSearchDense(annPath: String, vector: String, docIds: Array<String>,
                          limit: Int64): ArrayList<HashMap<String, Any>> {
        let vecLiteral = daoEscape(vector)
        let pathLiteral = daoEscape(annPath)
        var filter = 'SELECT JSON_ARRAYAGG(id) FROM llm_document_chunk'
        if(docIds.size > 0){
            filter += ' WHERE doc_id IN (' + sqlLiteralList(docIds) + ')'
        }
        let sql = '''
            SELECT m.doc_id, m.seq, m.content,
                   myvector_distance(m.content_vec, myvector_construct('${vecLiteral}')) AS dist
            FROM llm_document_chunk m
            WHERE MYVECTOR_IS_ANN('${pathLiteral}', 'id', myvector_construct('${vecLiteral}'),
                                  ${limit}, (${filter}))
        '''
        executor.setSql(sql).mapList()
    }

    func docIds(offset: Int64, limit: Int64): ArrayList<HashMap<String, Any>> {
        let sql = '''
            SELECT doc_id FROM llm_document
            ORDER BY doc_id
            LIMIT ${arg(offset)}, ${arg(limit)}
        '''
        executor.setSql(sql).mapList()
    }

    func chunkSearch(pattern: String, limit: Int64, offset: Int64): ArrayList<HashMap<String, Any>> {
        let sql = '''
            SELECT doc_id, seq, content FROM llm_document_chunk
            WHERE content LIKE ${arg(pattern)}
            ORDER BY doc_id, seq
            LIMIT ${arg(offset)}, ${arg(limit)}
        '''
        executor.setSql(sql).mapList()
    }
}
