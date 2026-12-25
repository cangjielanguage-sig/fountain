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
package fountain::f_hydra

import std.collection.*

/**
 * 一条向量记录（f_hydra 只认识 collection / id / payload / 三路向量）。
 *
 * `payload` 是不透明 JSON：业务字段（标题、正文、kind…）由调用方决定，
 * f_hydra 不解析、不索引（过滤索引留到 v0.2）。
 */
public class VectorRecord {
    public let id: String
    public let payload: String
    public let dense: Array<Float64>
    public let sparse: HashMap<Int64, Float64>
    /** 多头向量（每 token 一个向量），只用于重排，不建索引 */
    public let colbert: Array<Array<Float64>>
    /**
     * 过滤字段（白名单：`kind` / `save_day` / `tags`）。
     *
     * `tags` 用逗号分隔多值，写入时按单个 tag 建索引；
     * 值里不要出现 `:`（key 用 `:` 分段），出现时该值会被跳过。
     */
    public let filters: HashMap<String, String>
    /**
     * 命名的额外 dense 向量（方案 C）：`title` / `content` 等，各自独立建索引、独立检索。
     *
     * `dense` 是默认向量（字段名 `dense`），向后兼容；命名向量存 `v:f:{name}:{id}`。
     */
    public let vectors: HashMap<String, Array<Float64>>
    /** 记录的业务时间（epoch 秒），`ids` 按它排序；0 表示未提供 */
    public let saveTime: Int64

    public init(id: String, payload: String, dense: Array<Float64>,
                sparse!: HashMap<Int64, Float64> = HashMap<Int64, Float64>(),
                colbert!: Array<Array<Float64>> = Array<Array<Float64>>(),
                filters!: HashMap<String, String> = HashMap<String, String>(),
                vectors!: HashMap<String, Array<Float64>> = HashMap<String, Array<Float64>>(),
                saveTime!: Int64 = 0) {
        this.id = id
        this.payload = payload
        this.dense = dense
        this.sparse = sparse
        this.colbert = colbert
        this.filters = filters
        this.vectors = vectors
        this.saveTime = saveTime
    }
}

/** dense 检索请求 */
public class VectorQuery {
    public let collection: String
    public let dense: Array<Float64>
    public let limit: Int64
    /** 过滤条件（AND）；空表示不过滤 */
    public let filters: HashMap<String, String>
    /**
     * IVF 探测簇数；`<= 0` 表示用实现默认值（当前 8）。
     *
     * 只影响默认 `dense` 字段的 IVF 检索：探测簇越多召回越高、候选打分越慢；
     * 超过当前簇数时等价于探测全部簇。命名向量（`title`/`content`）不走 IVF，忽略此值。
     */
    public let nprobe: Int64

    public init(collection: String, dense: Array<Float64>, limit!: Int64 = 10,
                filters!: HashMap<String, String> = HashMap<String, String>(),
                nprobe!: Int64 = 0) {
        this.collection = collection
        this.dense = dense
        this.limit = limit
        this.filters = filters
        this.nprobe = nprobe
    }
}

/** 稀疏（词面）检索请求：`tokens` 是查询侧的 token→权重 */
public class SparseQuery {
    public let collection: String
    public let tokens: HashMap<Int64, Float64>
    public let limit: Int64
    public let filters: HashMap<String, String>

    public init(collection: String, tokens: HashMap<Int64, Float64>, limit!: Int64 = 10,
                filters!: HashMap<String, String> = HashMap<String, String>()) {
        this.collection = collection
        this.tokens = tokens
        this.limit = limit
        this.filters = filters
    }
}

/** 检索结果 */
public class VectorHit {
    public let id: String
    public let payload: String
    public let score: Float64

    public init(id: String, payload: String, score: Float64) {
        this.id = id
        this.payload = payload
        this.score = score
    }
}
