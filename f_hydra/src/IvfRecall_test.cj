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
import std.env.getVariable
import std.fs.{File, Path}
import std.time.DateTime
import std.unittest.*
import std.unittest.testmacro.*

/**
 * IVF-Flat 召回率基准（两个用例默认跳过，按需用环境变量开启）。
 *
 * 口径：同一集合先在不建索引时跑 `searchDense` 得到精确 top-k（暴力扫描），
 * 再 `buildIndex` 后跑同一批查询得到 IVF top-k，统计 ID 重合：
 * - `recallAtK` = Σ |IVF_topk ∩ Exact_topk| / (queries × k)
 * - `recallAt1` = IVF 第一名与精确第一名一致的比例
 *
 * `testIvfRecallBenchmark`（`F_HYDRA_RECALL_BENCH=1`）用固定种子合成数据：
 * `latent=0` 是球面均匀随机向量（无聚类结构），`latent>0` 是隐簇中心 + 高斯扰动后归一化。
 * `testIvfRecallEmbeddings`（`F_HYDRA_RECALL_EMBEDDINGS=<bin>`）读真实 embedding 文件：
 * 头部 int32 nDocs、int32 nQueries，随后每个向量按 `VectorCodec.encodeDense` 布局
 * （int32 dim + f32 LE × dim）连续存放，先全部文档向量再全部查询向量。
 *
 * 所有场景的 kSpec=0 表示按实现默认 √n 估算；nprobeSpec=0 表示 VectorQuery 默认（8）。
 */
@Test
public class IvfRecall_test {

    @TestCase
    func testIvfRecallBenchmark(): Unit {
        if (!recallBenchEnabled('F_HYDRA_RECALL_BENCH')) {
            println("HYDRA_RECALL_BENCH skipped (F_HYDRA_RECALL_BENCH != 1)")
            return
        }
        // 无聚类结构（最不利）：n=2000，k = 8(全探)/16/64/auto，按 nprobe 扫召回
        recallBenchRun('uniform', 2000, 128, 0, 0.0f64, 100, 10, [8, 16, 64, 0], [0, 16, 32], 20261225, 1)
        // 隐簇结构：n=2000，128 个隐簇（每簇约 15.6 条），k = 16/64/auto
        recallBenchRun('clustered', 2000, 128, 128, 0.4f64, 100, 10, [16, 64, 0], [0, 32], 20261225, 2)
        // 规模对照：n=500 与 n=4000，默认 k = √n
        recallBenchRun('uniform-small', 500, 128, 0, 0.0f64, 100, 10, [0], [0, 16], 20261225, 3)
        recallBenchRun('uniform-large', 4000, 128, 0, 0.0f64, 50, 10, [0], [0, 32], 20261225, 4)
    }

    @TestCase
    func testIvfRecallEmbeddings(): Unit {
        let path = recallBenchEnv('F_HYDRA_RECALL_EMBEDDINGS')
        if (path.isEmpty()) {
            println("HYDRA_RECALL_BENCH embeddings skipped (F_HYDRA_RECALL_EMBEDDINGS unset)")
            return
        }
        let raw = File.readFrom(Path(path))
        let nDocs = recallBenchReadInt32(raw, 0)
        let nQueries = recallBenchReadInt32(raw, 4)
        let docs = ArrayList<Array<Float64>>()
        let queries = ArrayList<Array<Float64>>()
        var offset: Int64 = 8
        for (_ in 0..(nDocs + nQueries)) {
            let dim = recallBenchReadInt32(raw, offset)
            let size = 4 + dim * 4
            let bytes = raw[offset..offset + size]
            let vector = VectorCodec.decodeDense(bytes)
            @Expect(Int64(vector.size), dim)
            if (Int64(docs.size) < nDocs) {
                docs.add(vector)
            } else {
                queries.add(vector)
            }
            offset += size
        }
        println('HYDRA_RECALL_BENCH embeddings loaded nDocs=${nDocs} nQueries=${nQueries} dim=${docs[0].size}')
        // 真 embedding：默认 k=√n 与 k=16/64 对照，nprobe 8/16/32/64
        recallBenchRunVectors('embeddings', docs, queries, 10, [16, 64, 0], [0, 16, 32, 64],
                              'n=${nDocs} dim=${docs[0].size}', 1)
    }

    private func recallBenchEnabled(variable: String): Bool {
        recallBenchEnv(variable) == '1'
    }

    private func recallBenchEnv(variable: String): String {
        match (getVariable(variable)) {
            case Some(v) => v
            case None => ''
        }
    }

    private func recallBenchRun(name: String, n: Int64, dim: Int64, latent: Int64, noise: Float64,
                                queries: Int64, limit: Int64, clusterSpecs: Array<Int64>,
                                nprobeSpecs: Array<Int64>, seed: Int64, seq: Int64): Unit {
        let rng = RecallBenchRng(seed)
        let centers = ArrayList<Array<Float64>>()
        for (_ in 0..latent) {
            centers.add(recallBenchUnitVector(rng, dim))
        }
        let docs = ArrayList<Array<Float64>>()
        for (_ in 0..n) {
            docs.add(recallBenchSample(rng, dim, centers, noise))
        }
        // 查询向量与语料同分布独立生成
        let queryVectors = ArrayList<Array<Float64>>()
        for (_ in 0..queries) {
            queryVectors.add(recallBenchSample(rng, dim, centers, noise))
        }
        recallBenchRunVectors(name, docs, queryVectors, limit, clusterSpecs, nprobeSpecs,
                              'n=${n} dim=${dim} latent=${latent}', seq)
    }

    private func recallBenchRunVectors(name: String, docs: ArrayList<Array<Float64>>,
                                       queryVectors: ArrayList<Array<Float64>>, limit: Int64,
                                       clusterSpecs: Array<Int64>, nprobeSpecs: Array<Int64>,
                                       meta: String, seq: Int64): Unit {
        let path = '/tmp/fhydra-recall-${name}-${DateTime.now().toUnixTimeStamp().toMilliseconds()}-${seq}'
        let store = FStoreVectorStore(path)
        let collection = 'c'
        var docIndex: Int64 = 0
        for (vector in docs) {
            store.upsert(collection, VectorRecord('r${docIndex}', '{}', vector))
            docIndex++
        }

        // 精确基线：未建索引，searchDense 走全量暴力扫描
        let exactHits = ArrayList<ArrayList<VectorHit>>()
        for (q in queryVectors) {
            exactHits.add(store.searchDense(VectorQuery(collection, q, limit: limit)))
        }

        for (spec in clusterSpecs) {
            let built = store.buildIndex(collection, clusters: spec)
            for (np in nprobeSpecs) {
                let requested = if (np <= 0) { 8 } else { np }
                let probes = if (requested < built) { requested } else { built }
                var overlap: Int64 = 0
                var top1: Int64 = 0
                var total: Int64 = 0
                var short: Int64 = 0
                for (qi in 0..queryVectors.size) {
                    let exact = exactHits[qi]
                    let approx = store.searchDense(VectorQuery(collection, queryVectors[qi],
                                                               limit: limit, nprobe: np))
                    if (approx.size < limit) {
                        short++
                    }
                    if (!approx.isEmpty() && !exact.isEmpty() && approx[0].id == exact[0].id) {
                        top1++
                    }
                    for (h in approx) {
                        for (e in exact) {
                            if (h.id == e.id) {
                                overlap++
                            }
                        }
                    }
                    total += limit
                }
                let recallAtK = Float64(overlap) / Float64(total)
                let recallAt1 = Float64(top1) / Float64(queryVectors.size)
                println('HYDRA_RECALL_BENCH scenario=${name} ${meta} kSpec=${spec} k=${built} nprobeSpec=${np} probes=${probes} limit=${limit} queries=${queryVectors.size} recallAtK=${recallAtK} recallAt1=${recallAt1} short=${short}')
            }
        }
        store.close()
    }

    private func recallBenchReadInt32(bytes: Array<Byte>, offset: Int64): Int64 {
        let bits = UInt32(bytes[offset]) |
                   (UInt32(bytes[offset + 1]) << 8) |
                   (UInt32(bytes[offset + 2]) << 16) |
                   (UInt32(bytes[offset + 3]) << 24)
        Int64(bits)
    }
}

class RecallBenchRng {
    private var state: Int64

    init(seed: Int64) {
        state = seed % 2147483647
        if (state <= 0) {
            state = 1
        }
    }

    func nextFloat(): Float64 {
        state = (state * 1103515245 + 12345) % 2147483648
        Float64(state) / 2147483648.0f64
    }

    func nextInt(bound: Int64): Int64 {
        Int64(nextFloat() * Float64(bound)) % bound
    }
}

private func recallBenchGauss(rng: RecallBenchRng): Float64 {
    var sum = 0.0f64
    for (_ in 0..12) {
        sum += rng.nextFloat()
    }
    sum - 6.0f64
}

private func recallBenchSqrt(value: Float64): Float64 {
    if (value <= 0.0f64) {
        return 0.0f64
    }
    var guess = value
    for (_ in 0..30) {
        guess = (guess + value / guess) / 2.0f64
    }
    guess
}

private func recallBenchNormalize(vector: Array<Float64>): Array<Float64> {
    var sum = 0.0f64
    for (x in vector) {
        sum += x * x
    }
    let norm = recallBenchSqrt(sum)
    let out = Array<Float64>(vector.size, repeat: 0.0f64)
    if (norm <= 0.0f64) {
        return out
    }
    for (i in 0..vector.size) {
        out[i] = vector[i] / norm
    }
    out
}

private func recallBenchUnitVector(rng: RecallBenchRng, dim: Int64): Array<Float64> {
    let vector = Array<Float64>(dim, repeat: 0.0f64)
    for (i in 0..dim) {
        vector[i] = recallBenchGauss(rng)
    }
    recallBenchNormalize(vector)
}

private func recallBenchSample(rng: RecallBenchRng, dim: Int64,
                               centers: ArrayList<Array<Float64>>, noise: Float64): Array<Float64> {
    if (centers.isEmpty()) {
        return recallBenchUnitVector(rng, dim)
    }
    let center = centers[rng.nextInt(Int64(centers.size))]
    let scale = noise / recallBenchSqrt(Float64(dim))
    let vector = Array<Float64>(dim, repeat: 0.0f64)
    for (i in 0..dim) {
        vector[i] = center[i] + scale * recallBenchGauss(rng)
    }
    recallBenchNormalize(vector)
}
