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
package fountain::fhydra

import std.collection.*

import fountain::f_data.*
import fountain::f_data.macros.DataAssist
import fountain::f_hydra.*

/** upsert 参数：过滤字段用显式三件套，避免 JSON 嵌套映射的不确定性 */
@DataAssist[fields props]
public class UpsertParam {
    protected var collection: String = ''
    protected var id: String = ''
    protected var payload: String = ''
    protected var dense: Array<Float64> = Array<Float64>()
    /** f32 小端原始字节的 Base64；非空时优先于 `dense` */
    protected var denseB64: String = ''
    protected var kind: String = ''
    protected var saveDay: String = ''
    protected var tags: String = ''
    /** 命名 dense（方案 C）：标题向量 */
    protected var titleDense: ArrayList<Float64> = ArrayList<Float64>()
    /** 命名 dense（方案 C）：正文字向量 */
    protected var contentDense: ArrayList<Float64> = ArrayList<Float64>()
    /** 业务时间（epoch 秒），ids 排序用 */
    protected var saveTime: Int64 = 0
    /** sparse：tokenIds 与 weights 一一对应 */
    protected var tokenIds: ArrayList<Int64> = ArrayList<Int64>()
    protected var weights: ArrayList<Float64> = ArrayList<Float64>()

    public init() {
    }
}

@DataAssist[fields props]
public class GetParam {
    protected var collection: String = ''
    protected var id: String = ''

    public init() {
    }
}

@DataAssist[fields props]
public class RemoveParam {
    protected var collection: String = ''
    protected var id: String = ''

    public init() {
    }
}

@DataAssist[fields props]
public class SearchParam {
    protected var collection: String = ''
    /** `dense`（默认）/ `title` / `content` */
    protected var field: String = 'dense'
    protected var dense: Array<Float64> = Array<Float64>()
    /** f32 小端原始字节的 Base64；非空时优先于 `dense` */
    protected var denseB64: String = ''
    protected var limit: Int64 = 10
    /** IVF 探测簇数；默认取 f_hydra `VectorTuning.DEFAULT_NPROBE`（8）；`<= 0` 同样回退默认值；仅默认 `dense` 字段的 IVF 检索生效 */
    protected var nprobe: Int64 = VectorTuning.DEFAULT_NPROBE
    /** 按簇数比例探测；`> 0` 时覆盖 `nprobe`（`>= 1` 等价全部簇）；默认 `VectorTuning.DEFAULT_NPROBE_RATIO`（0 = 关闭） */
    protected var nprobeRatio: Float64 = VectorTuning.DEFAULT_NPROBE_RATIO
    /** `true` 跳过 IVF 走精确扫描；默认 `VectorTuning.DEFAULT_EXACT`（false） */
    protected var exact: Bool = VectorTuning.DEFAULT_EXACT
    /** 追加探测直到累计唯一候选 id 数达标；默认 `VectorTuning.DEFAULT_PROBE_TARGET_CANDIDATES`（0 = 关闭） */
    protected var probeTargetCandidates: Int64 = VectorTuning.DEFAULT_PROBE_TARGET_CANDIDATES
    protected var kind: String = ''
    protected var saveDay: String = ''
    protected var tags: String = ''

    public init() {
    }
}

@DataAssist[fields props]
public class SparseParam {
    protected var collection: String = ''
    protected var tokenIds: Array<Int64> = Array<Int64>()
    protected var weights: Array<Float64> = Array<Float64>()
    protected var limit: Int64 = 10
    protected var kind: String = ''
    protected var saveDay: String = ''
    protected var tags: String = ''

    public init() {
    }
}

@DataAssist[fields props]
public class CollectionParam {
    protected var collection: String = ''

    public init() {
    }
}

@DataAssist[fields props]
public class IdsParam {
    protected var collection: String = ''
    protected var offset: Int64 = 0
    protected var limit: Int64 = 100
    /** 元数据过滤：多字段 AND、单字段多值 OR；为空表示不过滤 */
    protected var filters: HashMap<String, String> = HashMap<String, String>()

    public init() {
    }
}

@DataAssist[fields props]
public class BuildIndexParam {
    protected var collection: String = ''
    protected var clusters: Int64 = 0
    /** k-means 训练轮数；默认取 f_hydra `VectorTuning.DEFAULT_KMEANS_ITERATIONS`（10）；`<= 0` 回退默认值 */
    protected var kmeansIterations: Int64 = VectorTuning.DEFAULT_KMEANS_ITERATIONS
    /** 自动重建策略：构建后新增记录达到 `构建时记录数 × ratio` 时自动重建；默认 `VectorTuning.DEFAULT_REBUILD_GROWTH_RATIO`（0 = 关闭） */
    protected var rebuildGrowthRatio: Float64 = VectorTuning.DEFAULT_REBUILD_GROWTH_RATIO

    public init() {
    }
}

@DataAssist[fields props]
public class RerankParam {
    protected var collection: String = ''
    protected var ids: ArrayList<String> = ArrayList<String>()
    protected var colbert: Array<Array<Float64>> = Array<Array<Float64>>()

    public init() {
    }
}

@DataAssist[fields props]
public class ExportParam {
    protected var collection: String = ''
    protected var targetCollection: String = ''

    public init() {
    }
}

@DataAssist[fields props]
public class TtlParam {
    protected var collection: String = ''
    protected var seconds: Int64 = 0

    public init() {
    }
}
