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
import std.convert.*

import fountain::f_store.Store

/** IVF 配置：维度与簇数 */
public class IvfConfig {
    public let dim: Int64
    public let clusters: Int64

    public init(dim: Int64, clusters: Int64) {
        this.dim = dim
        this.clusters = clusters
    }
}

/**
 * IVF-Flat 索引（v0.4）。
 *
 * 布局（`{c}` = collection）：
 * ```
 * h:{c}:m:ivf              cfg 文本 `dim,clusters`
 * h:{c}:m:cent:{i}         簇心（VectorCodec dense 二进制）
 * h:{c}:i:c:{i}:{id}       桶成员（value 空）
 * h:{c}:i:r:{id}           反向指针（所属簇），删除时用
 * ```
 *
 * 训练用确定性 k-means（初始簇心按等距抽样，迭代 10 轮），不引入随机性，便于测试复现。
 * 写入时若索引已存在，会按最近簇心增量挂桶；簇心变化后通过 `build()` 重建纠正。
 * 簇心缺失或解码失败时索引视为不可用：检索回退全量扫描，增量写入不写桶（避免紧凑下标错位）。
 */
class IvfIndex {
    private static let MAX_ITERATIONS: Int64 = 10

    private let store: Store
    private let collection: String

    init(store: Store, collection: String) {
        this.store = store
        this.collection = collection
    }

    public func config(): ?IvfConfig {
        match(store.get(cfgKey().toArray())){
            case Some(bytes) =>
                let parts = String.fromUtf8(bytes).split(',')
                if(parts.size != 2){
                    return None
                }
                Some(IvfConfig(Int64.parse(parts[0]), Int64.parse(parts[1])))
            case None => None
        }
    }

    public func clusters(): Int64 {
        match(config()){
            case Some(cfg) => cfg.clusters
            case None => 0
        }
    }

    /**
     * 训练/重建，返回簇数；数据为空时清空索引与策略并返回 0；混合维度在 clear 前抛 IllegalArgumentException（不改动旧索引）。
     * `iterations <= 0` 回退默认 10 轮；`growthRatio > 0` 持久化自动重建策略，`<= 0` 清除策略。
     */
    public func build(requested: Int64,
                      iterations!: Int64 = VectorTuning.DEFAULT_KMEANS_ITERATIONS,
                      growthRatio!: Float64 = VectorTuning.DEFAULT_REBUILD_GROWTH_RATIO): Int64 {
        let items = loadVectors()
        if(items.isEmpty()){
            clear()
            clearPolicy()
            return 0
        }
        let dim = items[0].vector.size
        var mismatched: Int64 = 0
        for(item in items){
            if(item.vector.size != dim){
                mismatched++
            }
        }
        if(mismatched > 0){
            throw IllegalArgumentException('mixed dense dimensions in collection ${collection}: expected ${dim}, ${mismatched} mismatched')
        }
        clear()
        let count = Int64(items.size)
        var k = if(requested > 0){ requested }else{ Int64(sqrt(Float64(count))) }
        if(k < 1){
            k = 1
        }
        if(k > count){
            k = count
        }
        let centroids = ArrayList<Array<Float64>>()
        for(index in 0..k){
            centroids.add(copyOf(items[Int64(index) * count / k].vector))
        }
        let rounds = if(iterations > 0){ iterations }else{ VectorTuning.DEFAULT_KMEANS_ITERATIONS }
        for(_ in 0..rounds){
            let sums = ArrayList<Array<Float64>>()
            let counts = Array<Int64>(k, repeat: 0)
            for(_ in 0..k){
                sums.add(Array<Float64>(dim, repeat: 0.0f64))
            }
            for(item in items){
                let cluster = nearest(centroids, item.vector)
                counts[cluster] = counts[cluster] + 1
                for(index in 0..dim){
                    sums[cluster][index] += item.vector[index]
                }
            }
            for(cluster in 0..k){
                if(counts[cluster] == 0){
                    continue
                }
                for(index in 0..dim){
                    centroids[cluster][index] = sums[cluster][index] / Float64(counts[cluster])
                }
            }
        }

        store.add(cfgKey().toArray(), '${dim},${k}'.toArray())
        for(cluster in 0..k){
            store.add(centroidKey(cluster).toArray(), VectorCodec.encodeDense(centroids[cluster]))
        }
        for(item in items){
            let cluster = nearest(centroids, item.vector)
            store.add(bucketKey(cluster, item.id).toArray(), [0u8])
            store.add(reverseKey(item.id).toArray(), cluster.toString().toArray())
        }
        if(growthRatio > 0.0){
            store.add(growthKey().toArray(), growthRatio.toString().toArray())
            store.add(builtNKey().toArray(), count.toString().toArray())
            store.add(addedKey().toArray(), '0'.toArray())
            store.add(iterKey().toArray(), rounds.toString().toArray())
        }else{
            clearPolicy()
        }
        k
    }

    /** 增量挂桶：索引存在时把新向量挂到最近簇（簇心漂移由 build 纠正；维度不符使索引失效并清策略） */
    public func record(id: String, vector: Array<Float64>): Unit {
        match(config()){
            case Some(cfg) =>
                if(cfg.dim != vector.size){
                    // 维度漂移：使旧索引失效，检索回退全量精确扫描，不静默跳过
                    store.remove(cfgKey().toArray())
                    clearPolicy()
                    return
                }
                let centroids = loadCentroids(cfg.clusters)
                if(centroids.isEmpty() || !centroidsValid(centroids, cfg)){
                    return
                }
                let cluster = nearest(centroids, vector)
                // 先写反向指针再写桶成员：中途崩溃时 unrecord 能定位并清掉桶项
                store.add(reverseKey(id).toArray(), cluster.toString().toArray())
                store.add(bucketKey(cluster, id).toArray(), [0u8])
            case None => ()
        }
    }

    /**
     * 新记录写入后调用：若启用了自动重建策略则累计新增计数；
     * 达到 `构建时记录数 × ratio` 时以当前簇数/已存轮数/同一比例同步重建。
     * 重建失败（如底层混入异维度）保留旧索引并清除策略，不向写入方抛错。
     */
    public func noteNewRecord(): Unit {
        match(readPolicyRatio()){
            case Some(ratio) =>
                if(ratio <= 0.0){
                    return
                }
                let builtN = readPolicyInt(builtNKey())
                if(builtN <= 0){
                    return
                }
                match(config()){
                    case Some(cfg) =>
                        let added = readPolicyInt(addedKey()) + 1
                        store.add(addedKey().toArray(), added.toString().toArray())
                        if(Float64(added) >= Float64(builtN) * ratio){
                            let storedIterations = readPolicyInt(iterKey())
                            try {
                                build(cfg.clusters, iterations: storedIterations, growthRatio: ratio)
                            } catch (e: Exception) {
                                clearPolicy()
                            }
                        }
                    case None => clearPolicy()
                }
            case None => ()
        }
    }

    private func growthKey(): String {
        'h:${collection}:m:ivfGrowth'
    }

    private func builtNKey(): String {
        'h:${collection}:m:ivfBuiltN'
    }

    private func addedKey(): String {
        'h:${collection}:m:ivfAdded'
    }

    private func iterKey(): String {
        'h:${collection}:m:ivfIter'
    }

    private func clearPolicy(): Unit {
        store.remove(growthKey().toArray())
        store.remove(builtNKey().toArray())
        store.remove(addedKey().toArray())
        store.remove(iterKey().toArray())
    }

    private func readPolicyRatio(): ?Float64 {
        match(store.get(growthKey().toArray())){
            case Some(bytes) => Float64.tryParse(String.fromUtf8(bytes))
            case None => None
        }
    }

    private func readPolicyInt(key: String): Int64 {
        match(store.get(key.toArray())){
            case Some(bytes) => Int64.tryParse(String.fromUtf8(bytes)) ?? 0
            case None => 0
        }
    }

    public func unrecord(id: String): Unit {
        match(store.get(reverseKey(id).toArray())){
            case Some(bytes) =>
                match(Int64.tryParse(String.fromUtf8(bytes))){
                    case Some(cluster) => store.remove(bucketKey(cluster, id).toArray())
                    case None => ()
                }
                store.remove(reverseKey(id).toArray())
            case None => ()
        }
    }

    /** 返回探测到的候选 id（可能为空：索引未建/维度不符） */
    public func candidates(query: Array<Float64>,
                           nprobe!: Int64 = VectorTuning.DEFAULT_NPROBE,
                           nprobeRatio!: Float64 = VectorTuning.DEFAULT_NPROBE_RATIO,
                           probeTargetCandidates!: Int64 = VectorTuning.DEFAULT_PROBE_TARGET_CANDIDATES): ArrayList<String> {
        let ids = ArrayList<String>()
        match(config()){
            case Some(cfg) =>
                if(cfg.dim != query.size){
                    return ids
                }
                let centroids = loadCentroids(cfg.clusters)
                if(centroids.isEmpty() || !centroidsValid(centroids, cfg)){
                    return ids
                }
                let scored = ArrayList<ClusterScore>()
                for(cluster in 0..centroids.size){
                    scored.add(ClusterScore(Int64(cluster),
                                            VectorMath.cosine(query, centroids[cluster])))
                }
                sortClusters(scored)
                let probes = resolveProbes(cfg.clusters, nprobe, nprobeRatio)
                let seen = HashMap<String, Bool>()
                var probed: Int64 = 0
                for(index in 0..scored.size){
                    if(probed >= probes &&
                       (probeTargetCandidates <= 0 || Int64(ids.size) >= probeTargetCandidates)){
                        break
                    }
                    let cluster = scored[index].cluster
                    let prefix = bucketPrefix(cluster)
                    for((key, _) in store.prefix(prefix.toArray())){
                        let text = String.fromUtf8(key)
                        let id = text[Int64(prefix.size)..Int64(text.size)]
                        if(!seen.contains(id)){
                            seen[id] = true
                            ids.add(id)
                        }
                    }
                    probed++
                }
            case None => ()
        }
        ids
    }

    /** 基础探测簇数：ratio>0 覆盖 nprobe（按簇数比例取整），否则 nprobe>0 用它，<=0 回退默认值；上限为簇数 */
    private static func resolveProbes(clusters: Int64, nprobe: Int64, nprobeRatio: Float64): Int64 {
        let cap = if(clusters < 1){ 1 } else { clusters }
        var probes: Int64 = 0
        if(nprobeRatio > 0.0){
            if(nprobeRatio >= 1.0){
                probes = cap
            }else{
                let scaled = Float64(cap) * nprobeRatio
                probes = Int64(scaled)
                if(Float64(probes) < scaled){
                    probes++
                }
                if(probes < 1){
                    probes = 1
                }
            }
        }else if(nprobe > 0){
            probes = nprobe
        }else{
            probes = VectorTuning.DEFAULT_NPROBE
        }
        if(probes > cap){
            probes = cap
        }
        probes
    }

    // ---- internal ----

    private func loadVectors(): ArrayList<IndexedVector> {
        let items = ArrayList<IndexedVector>()
        let prefix = densePrefix()
        for((key, value) in store.prefix(prefix.toArray())){
            let text = String.fromUtf8(key)
            let id = text[Int64(prefix.size)..Int64(text.size)]
            let vector = VectorCodec.decodeDense(value)
            if(!vector.isEmpty()){
                items.add(IndexedVector(id, vector))
            }
        }
        items
    }

    /**
     * 按 0..k-1 读取簇心并保留位置：缺失或无法解码的簇用空数组占位，
     * 避免「紧凑下标」被误当作真实簇号（桶错位）。
     */
    private func loadCentroids(k: Int64): ArrayList<Array<Float64>> {
        let centroids = ArrayList<Array<Float64>>()
        for(cluster in 0..k){
            match(store.get(centroidKey(cluster).toArray())){
                case Some(bytes) => centroids.add(VectorCodec.decodeDense(bytes))
                case None => centroids.add(Array<Float64>())
            }
        }
        centroids
    }

    /** 簇心完整且维度与配置一致；不完整时索引不可用，检索回退全量扫描 */
    private func centroidsValid(centroids: ArrayList<Array<Float64>>, cfg: IvfConfig): Bool {
        if(Int64(centroids.size) != cfg.clusters){
            return false
        }
        for(centroid in centroids){
            if(centroid.isEmpty() || Int64(centroid.size) != cfg.dim){
                return false
            }
        }
        true
    }

    private func clear(): Unit {
        let prefixes = ArrayList<String>()
        prefixes.add(centroidPrefix())
        prefixes.add(bucketBasePrefix())
        prefixes.add(reversePrefix())
        for(prefix in prefixes){
            let keys = ArrayList<String>()
            for((key, _) in store.prefix(prefix.toArray())){
                keys.add(String.fromUtf8(key))
            }
            for(key in keys){
                store.remove(key.toArray())
            }
        }
        store.remove(cfgKey().toArray())
    }

    private func nearest(centroids: ArrayList<Array<Float64>>, vector: Array<Float64>): Int64 {
        var best: Int64 = 0
        var bestScore: Float64 = -2.0f64
        for(cluster in 0..centroids.size){
            let score = VectorMath.cosine(vector, centroids[cluster])
            if(score > bestScore){
                bestScore = score
                best = Int64(cluster)
            }
        }
        best
    }

    // ---- keys ----

    private func cfgKey(): String {
        'h:${collection}:m:ivf'
    }

    private func centroidPrefix(): String {
        'h:${collection}:m:cent:'
    }

    private func centroidKey(cluster: Int64): String {
        'h:${collection}:m:cent:${cluster}'
    }

    private func bucketBasePrefix(): String {
        'h:${collection}:i:c:'
    }

    private func bucketPrefix(cluster: Int64): String {
        'h:${collection}:i:c:${cluster}:'
    }

    private func bucketKey(cluster: Int64, id: String): String {
        'h:${collection}:i:c:${cluster}:${id}'
    }

    private func reversePrefix(): String {
        'h:${collection}:i:r:'
    }

    private func reverseKey(id: String): String {
        'h:${collection}:i:r:${id}'
    }

    private func densePrefix(): String {
        'h:${collection}:v:d:'
    }

    // ---- math ----

    private static func copyOf(vector: Array<Float64>): Array<Float64> {
        vector.clone()
    }

    private static func sqrt(value: Float64): Float64 {
        if(value <= 0.0f64){
            return 0.0f64
        }
        var guess = value
        for(_ in 0..30){
            guess = (guess + value / guess) / 2.0f64
        }
        guess
    }

    private static func sortClusters(items: ArrayList<ClusterScore>): Unit {
        for(index in 1..items.size){
            let current = items[index]
            var position = index - 1
            while(position >= 0 && items[position].score < current.score){
                items[position + 1] = items[position]
                position--
            }
            items[position + 1] = current
        }
    }
}

class IndexedVector {
    public let id: String
    public let vector: Array<Float64>

    init(id: String, vector: Array<Float64>) {
        this.id = id
        this.vector = vector
    }
}

class ClusterScore {
    public let cluster: Int64
    public let score: Float64

    init(cluster: Int64, score: Float64) {
        this.cluster = cluster
        this.score = score
    }
}
