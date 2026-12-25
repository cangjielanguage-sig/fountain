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
import std.sync.*
import std.time.DateTime
import std.unittest.*
import std.unittest.testmacro.*

import fountain::f_store.Store

/** 每个用例独立目录，避免 f_store 的单实例可见性把用例串起来 */
private var pathSeq: Int64 = 0
/** 用例并行执行：计数器必须加锁，否则两个用例会拿到同一个目录 */
private let pathSeqMutex = Mutex()

class PathSeqBox {
    public var value: Int64 = 0
}

class UpsertObs {
    public var readyAbsent: Bool = false
    public var filterWritten: Bool = false
    public var reverseWritten: Bool = false
    public var hidden: Bool = false
    public var crashed: Bool = false
}

private func newPath(): String {
    let box = PathSeqBox()
    synchronized(pathSeqMutex){
        pathSeq++
        box.value = pathSeq
    }
    // 带时间戳：跨进程重跑也不会撞到上次留下的目录
    let stamp = DateTime.now().toUnixTimeStamp().toSeconds()
    '/tmp/fhydra-test-${stamp}-${box.value}'
}

private func newStore(): FStoreVectorStore {
    FStoreVectorStore(newPath())
}

private func kindFilters(kind: String): HashMap<String, String> {
    let filters = HashMap<String, String>()
    filters['kind'] = kind
    return filters
}

private func fieldFilter(field: String, value: String): HashMap<String, String> {
    let filters = HashMap<String, String>()
    filters[field] = value
    return filters
}

@Test
public class FStoreVectorStoreTest {

    /** 白名单可配置：新增字段要重建索引后才对旧记录生效 */
    @TestCase
    func testFilterFieldsConfigurable(): Unit {
        let store = newStore()
        let collection = 'u1:global'
        store.upsert(collection, VectorRecord('r1', '{}', [1.0f64, 0.0f64],
            filters: fieldFilter('namespace', 'work'), saveTime: 1))

        // 默认白名单里没有 namespace：查不到（不是报错）
        @Expect(store.idsFiltered(collection, fieldFilter('namespace', 'work'), 0, 10).size, 0)

        store.setFilterFields(['kind', 'namespace'])
        @Expect(store.filterFields().size, 2)
        // 白名单变更只影响新写入，旧记录要重建
        @Expect(store.rebuildFilterEntries(collection), 1)
        @Expect(store.idsFiltered(collection, fieldFilter('namespace', 'work'), 0, 10).size, 1)

        // 大小写、空白归一并去重
        store.setFilterFields([' Namespace ', 'namespace', ''])
        @Expect(store.filterFields().size, 1)
        @Expect(store.filterFields()[0], 'namespace')
        store.close()
    }

    /** 启动装配：白名单变了自动重建，没变则不动 */
    @TestCase
    func testApplyFilterFieldsRebuildsOnChange(): Unit {
        let store = newStore()
        let collection = 'u1:global'
        store.upsert(collection, VectorRecord('r1', '{}', [1.0f64, 0.0f64],
            filters: fieldFilter('namespace', 'work'), saveTime: 1))
        @Expect(store.idsFiltered(collection, fieldFilter('namespace', 'work'), 0, 10).size, 0)

        // 变更 → 重建 1 条
        @Expect(store.applyFilterFields(['kind', 'namespace']), 1)
        @Expect(store.idsFiltered(collection, fieldFilter('namespace', 'work'), 0, 10).size, 1)
        // 再调一次：配置没变，不重建
        @Expect(store.applyFilterFields(['kind', 'namespace']), 0)
        store.close()
    }

    /** 配置持久化：换个实例再装配同样白名单，不应重复重建 */
    @TestCase
    func testApplyFilterFieldsPersistsAcrossInstances(): Unit {
        let path = newPath()
        let collection = 'u1:global'
        let first = FStoreVectorStore(path)
        first.upsert(collection, VectorRecord('r1', '{}', [1.0f64, 0.0f64],
            filters: fieldFilter('namespace', 'work'), saveTime: 1))
        @Expect(first.applyFilterFields(['kind', 'namespace']), 1)
        first.close()

        let second = FStoreVectorStore(path)
        @Expect(second.storedFilterFields().size, 2)
        @Expect(second.applyFilterFields(['kind', 'namespace']), 0)
        @Expect(second.idsFiltered(collection, fieldFilter('namespace', 'work'), 0, 10).size, 1)
        second.close()
    }

    /** 过滤值里带 `;` `=`：统一分隔符后必须原样读回 */
    @TestCase
    func testFilterValueWithSeparatorsRoundTrips(): Unit {
        let store = newStore()
        let collection = 'u1:global'
        store.setFilterFields(['note'])
        store.upsert(collection, VectorRecord('r1', '{}', [1.0f64, 0.0f64],
            filters: fieldFilter('note', 'a;b=c'), saveTime: 1))
        @Expect(store.get(collection, 'r1').getOrThrow().filters.get('note').getOrThrow(), 'a;b=c')
        store.close()
    }

    /** 白名单不能清空：空了会让所有过滤查询静默返回空 */
    @TestCase
    func testEmptyFilterFieldsRejected(): Unit {
        let store = newStore()
        var thrown = false
        try{
            store.setFilterFields(Array<String>())
        }catch(e: Exception){
            thrown = true
        }
        @Expect(thrown, true)
        store.close()
    }

    /** 元数据过滤走倒排：只返回命中的 kind，且分页在过滤之后 */
    @TestCase
    func testIdsFilteredUsesMetadataIndex(): Unit {
        let store = newStore()
        let collection = 'u1:global'
        // 交错写入：fact / note 各三条，saveTime 递增
        let kinds = ['fact', 'note', 'fact', 'note', 'fact']
        var seq: Int64 = 0
        for(kind in kinds){
            seq++
            store.upsert(collection, VectorRecord('r${seq}', '{}', [1.0f64, 0.0f64],
                filters: kindFilters(kind), saveTime: seq))
        }

        let facts = store.idsFiltered(collection, kindFilters('fact'), 0, 10)
        @Expect(facts.size, 3)
        for(id in facts){
            @Expect(store.get(collection, id).getOrThrow().filters.get('kind').getOrThrow(), 'fact')
        }

        // 分页在过滤之后：limit=1 也必须拿到 fact
        let page = store.idsFiltered(collection, kindFilters('fact'), 0, 1)
        @Expect(page.size, 1)
        @Expect(store.get(collection, page[0]).getOrThrow().filters.get('kind').getOrThrow(), 'fact')

        // 没有命中时返回空
        @Expect(store.idsFiltered(collection, kindFilters('missing'), 0, 10).size, 0)
        store.close()
    }

    @TestCase
    func testUpsertAndGet(): Unit {
        let store = newStore()
        let sparse = HashMap<Int64, Float64>()
        sparse[7] = 0.5f64
        store.upsert('u1:global', VectorRecord('r1', '{"title":"a"}', [1.0f64, 0.0f64], sparse: sparse))

        let record = store.get('u1:global', 'r1').getOrThrow()
        @Expect(record.payload, '{"title":"a"}')
        @Expect(record.dense.size, 2)
        @Expect(record.sparse.get(7).getOrThrow(), 0.5f64)
        store.close()
    }

    @TestCase
    func testSearchOrdersByCosine(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('near', 'p-near', [1.0f64, 0.0f64]))
        store.upsert('c', VectorRecord('mid', 'p-mid', [0.7f64, 0.7f64]))
        store.upsert('c', VectorRecord('far', 'p-far', [0.0f64, 1.0f64]))

        let hits = store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 2))
        @Expect(hits.size, 2)
        @Expect(hits[0].id, 'near')
        @Expect(hits[0].payload, 'p-near')
        @Expect(hits[0].score > hits[1].score, true)
        store.close()
    }

    @TestCase
    func testCollectionsAreIsolated(): Unit {
        let store = newStore()
        store.upsert('a', VectorRecord('x', 'A', [1.0f64, 0.0f64]))
        store.upsert('b', VectorRecord('x', 'B', [1.0f64, 0.0f64]))

        @Expect(store.count('a'), 1)
        @Expect(store.count('b'), 1)
        @Expect(store.get('a', 'x').getOrThrow().payload, 'A')
        @Expect(store.get('b', 'x').getOrThrow().payload, 'B')
        store.close()
    }

    @TestCase
    func testOverwriteAndRemove(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r', 'v1', [1.0f64, 0.0f64]))
        store.upsert('c', VectorRecord('r', 'v2', [0.0f64, 1.0f64]))

        @Expect(store.count('c'), 1)
        @Expect(store.get('c', 'r').getOrThrow().payload, 'v2')

        @Expect(store.remove('c', 'r'), true)
        @Expect(store.get('c', 'r').isNone(), true)
        @Expect(store.remove('c', 'r'), false)
        @Expect(store.searchDense(VectorQuery('c', [1.0f64, 0.0f64])).size, 0)
        store.close()
    }

    @TestCase
    func testLimitZeroOrEmptyQueryReturnsNothing(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r', 'p', [1.0f64, 0.0f64]))

        @Expect(store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 0)).size, 0)
        @Expect(store.searchDense(VectorQuery('c', Array<Float64>())).size, 0)
        store.close()
    }

    // ---- sparse ----

    private func tokens(items: Array<(Int64, Float64)>): HashMap<Int64, Float64> {
        let map = HashMap<Int64, Float64>()
        for((token, weight) in items){
            map[token] = weight
        }
        map
    }

    @TestCase
    func testSparseSearchAccumulatesWeights(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r1', 'p1', [1.0f64, 0.0f64],
                                       sparse: tokens([(1, 1.0f64), (2, 0.5f64)])))
        store.upsert('c', VectorRecord('r2', 'p2', [1.0f64, 0.0f64],
                                       sparse: tokens([(1, 1.0f64)])))

        let hits = store.searchSparse(SparseQuery('c', tokens([(1, 1.0f64), (2, 1.0f64)]), limit: 5))
        @Expect(hits.size, 2)
        @Expect(hits[0].id, 'r1')
        @Expect(hits[0].score, 1.5f64)
        @Expect(hits[1].score, 1.0f64)
        store.close()
    }

    @TestCase
    func testSparseOverwriteClearsStalePostings(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r', 'p1', [1.0f64], sparse: tokens([(1, 1.0f64)])))
        store.upsert('c', VectorRecord('r', 'p2', [1.0f64], sparse: tokens([(2, 1.0f64)])))

        @Expect(store.searchSparse(SparseQuery('c', tokens([(1, 1.0f64)]))).size, 0)
        @Expect(store.searchSparse(SparseQuery('c', tokens([(2, 1.0f64)]))).size, 1)
        store.close()
    }

    @TestCase
    func testSparseRemoveClearsPostings(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r', 'p', [1.0f64], sparse: tokens([(9, 0.7f64)])))
        @Expect(store.remove('c', 'r'), true)
        @Expect(store.searchSparse(SparseQuery('c', tokens([(9, 1.0f64)]))).size, 0)
        store.close()
    }

    // ---- colbert ----

    @TestCase
    func testColbertRoundtrip(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r', 'p', [1.0f64],
                                       colbert: [[1.0f64, 0.0f64], [0.0f64, 1.0f64]]))
        let record = store.get('c', 'r').getOrThrow()
        @Expect(record.colbert.size, 2)
        @Expect(record.colbert[0].size, 2)
        @Expect(record.colbert[1][0], 0.0f64)
        store.close()
    }

    @TestCase
    func testRerankOrdersByMaxSim(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('aligned', 'A', [1.0f64], colbert: [[1.0f64, 0.0f64]]))
        store.upsert('c', VectorRecord('orthogonal', 'B', [1.0f64], colbert: [[0.0f64, 1.0f64]]))

        let hits = store.rerank('c', ArrayList<String>(['orthogonal', 'aligned']), [[1.0f64, 0.0f64]])
        @Expect(hits.size, 2)
        @Expect(hits[0].id, 'aligned')
        @Expect(hits[0].score > hits[1].score, true)
        store.close()
    }

    @TestCase
    func testRerankEmptyQueryOrIds(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r', 'p', [1.0f64], colbert: [[1.0f64, 0.0f64]]))

        @Expect(store.rerank('c', ArrayList<String>(), [[1.0f64, 0.0f64]]).size, 0)
        @Expect(store.rerank('c', ArrayList<String>(['r']), Array<Array<Float64>>()).size, 0)
        store.close()
    }

    @TestCase
    func testSparseCollectionsAreIsolated(): Unit {
        let store = newStore()
        store.upsert('a', VectorRecord('r', 'A', [1.0f64], sparse: tokens([(5, 1.0f64)])))
        store.upsert('b', VectorRecord('r', 'B', [1.0f64], sparse: tokens([(5, 1.0f64)])))

        let hitsA = store.searchSparse(SparseQuery('a', tokens([(5, 1.0f64)])))
        @Expect(hitsA.size, 1)
        @Expect(hitsA[0].payload, 'A')
        store.close()
    }

    // ---- IVF（v0.4） ----

    private func seedTwoClusters(store: FStoreVectorStore, collection: String): Unit {
        store.upsert(collection, VectorRecord('a1', 'A1', [1.0f64, 0.0f64]))
        store.upsert(collection, VectorRecord('a2', 'A2', [0.9f64, 0.1f64]))
        store.upsert(collection, VectorRecord('b1', 'B1', [0.0f64, 1.0f64]))
        store.upsert(collection, VectorRecord('b2', 'B2', [0.1f64, 0.9f64]))
    }

    @TestCase
    func testBuildIndexReportsClusters(): Unit {
        let store = newStore()
        seedTwoClusters(store, 'c')
        @Expect(store.indexClusters('c'), 0)

        let clusters = store.buildIndex('c', clusters: 2)
        @Expect(clusters, 2)
        @Expect(store.indexClusters('c'), 2)
        store.close()
    }

    @TestCase
    func testIvfSearchMatchesBruteForce(): Unit {
        let store = newStore()
        seedTwoClusters(store, 'c')
        let query = VectorQuery('c', [1.0f64, 0.0f64], limit: 2)
        let before = store.searchDense(query)
        @Expect(before[0].id, 'a1')

        store.buildIndex('c', clusters: 2)
        let after = store.searchDense(query)
        @Expect(after.size, before.size)
        @Expect(after[0].id, 'a1')
        @Expect(after[1].id, 'a2')
        store.close()
    }

    @TestCase
    func testIvfSeesRecordAddedAfterBuild(): Unit {
        let store = newStore()
        seedTwoClusters(store, 'c')
        store.buildIndex('c', clusters: 2)

        // 增量挂桶：新记录应能被索引召回，无需重建
        // a3 = [1,0.05] 与查询的余弦 0.9987，低于 a1 的 1.0，但应排到第二
        store.upsert('c', VectorRecord('a3', 'A3', [1.0f64, 0.05f64]))
        let hits = store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 2))
        @Expect(hits.size, 2)
        @Expect(hits[0].id, 'a1')
        @Expect(hits[1].id, 'a3')
        store.close()
    }

    @TestCase
    func testRemoveUpdatesBuckets(): Unit {
        let store = newStore()
        seedTwoClusters(store, 'c')
        store.buildIndex('c', clusters: 2)

        @Expect(store.remove('c', 'a1'), true)
        let hits = store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 4))
        for(hit in hits){
            @Expect(hit.id != 'a1', true)
        }
        // 桶里的残留不能把已删除记录带回来
        @Expect(store.indexClusters('c'), 2)
        store.close()
    }

    @TestCase
    func testNprobeControlsBucketProbing(): Unit {
        let store = newStore()
        // 簇 A（0°）×10；簇 B（约 38°）×10，其中 b9 在 21°（靠近 A/B 边界，归 B 桶）
        let a = [1.0f64, 0.0f64]
        let bDir = [0.7660444431f64, 0.6427876097f64]
        let s = [0.9335804265f64, 0.3583679495f64]
        for(index in 0..10){
            store.upsert('c', VectorRecord('a${index}', 'A', a))
        }
        for(index in 0..9){
            store.upsert('c', VectorRecord('b${index}', 'B', bDir))
        }
        store.upsert('c', VectorRecord('b9', 'S', s))
        let queryVec = [0.9510565163f64, 0.3090169944f64]   // 18°
        let exact = store.searchDense(VectorQuery('c', queryVec, limit: 2))
        @Expect(exact[0].id, 'b9')

        store.buildIndex('c', clusters: 2)
        // 默认 nprobe（8 ≥ 簇数 2）：两个桶都探到，与暴力一致
        let defaults = store.searchDense(VectorQuery('c', queryVec, limit: 2))
        @Expect(defaults[0].id, 'b9')
        // nprobe=1：只探最近簇 A，b9 挂在 B 桶里不召回；
        // A 桶有 10 条 ≥ limit，不会触发「候选不足回退全量扫描」
        let one = store.searchDense(VectorQuery('c', queryVec, limit: 2, nprobe: 1))
        @Expect(one.size, 2)
        @Expect(one[0].id != 'b9', true)
        @Expect(one[1].id != 'b9', true)
        // nprobe=2：两个桶都探，b9 回来
        let two = store.searchDense(VectorQuery('c', queryVec, limit: 2, nprobe: 2))
        @Expect(two[0].id, 'b9')
        store.close()
    }

    @TestCase
    func testFilteredDenseSearchExactAcrossUnprobedBucket(): Unit {
        let store = newStore()
        let a = [1.0f64, 0.0f64]
        let bDir = [0.7660444431f64, 0.6427876097f64]
        let s = [0.9335804265f64, 0.3583679495f64]
        let all = filters([('kind', 'all')])
        for(index in 0..10){
            store.upsert('c', VectorRecord('a${index}', 'A', a, filters: all))
        }
        for(index in 0..9){
            store.upsert('c', VectorRecord('b${index}', 'B', bDir, filters: all))
        }
        store.upsert('c', VectorRecord('b9', 'S', s, filters: all))

        let queryVec = [0.9510565163f64, 0.3090169944f64]
        let baseline = store.searchDense(VectorQuery('c', queryVec, limit: 2, filters: all))
        @Expect(baseline[0].id, 'b9')

        store.buildIndex('c', clusters: 2)
        // nprobe=1 只探最近簇 A；过滤命中的 b9 在 B 桶，但过滤查询必须仍返回精确结果
        let hits = store.searchDense(VectorQuery('c', queryVec, limit: 2, filters: all, nprobe: 1))
        @Expect(hits.size, 2)
        @Expect(hits[0].id, baseline[0].id)
        @Expect(hits[1].id, baseline[1].id)
        store.close()
    }

    @TestCase
    func testFilteredNamedFieldSearchMatchesBruteForce(): Unit {
        let store = newStore()
        let r1Vectors = HashMap<String, Array<Float64>>()
        r1Vectors['title'] = [1.0f64, 0.0f64]
        let r2Vectors = HashMap<String, Array<Float64>>()
        r2Vectors['title'] = [0.0f64, 1.0f64]
        let r3Vectors = HashMap<String, Array<Float64>>()
        r3Vectors['title'] = [0.7f64, 0.7f64]
        store.upsert('c', VectorRecord('r1', 'p1', [1.0f64, 0.0f64], vectors: r1Vectors,
                                       filters: filters([('kind', 'note')])))
        store.upsert('c', VectorRecord('r2', 'p2', [0.0f64, 1.0f64], vectors: r2Vectors,
                                       filters: filters([('kind', 'fact')])))
        store.upsert('c', VectorRecord('r3', 'p3', [0.7f64, 0.7f64], vectors: r3Vectors,
                                       filters: filters([('kind', 'fact')])))

        let hits = store.searchDenseField(
            VectorQuery('c', [0.9f64, 0.1f64], limit: 2, filters: filters([('kind', 'fact')])), 'title')
        @Expect(hits.size, 2)
        @Expect(hits[0].id, 'r3')
        @Expect(hits[1].id, 'r2')
        @Expect(store.searchDenseField(
            VectorQuery('c', [0.9f64, 0.1f64], limit: 2, filters: filters([('kind', 'note')])), 'title')[0].id, 'r1')
        store.close()
    }

    @TestCase
    func testUpsertWritesIndexesBeforeReady(): Unit {
        let raw = Store(newPath())
        let store = FStoreVectorStore(raw)
        store.upsert('c', VectorRecord('seed0', 'p', [1.0f64, 0.0f64]))
        store.upsert('c', VectorRecord('seed1', 'p', [0.0f64, 1.0f64]))
        store.buildIndex('c', clusters: 2)

        let obs = UpsertObs()
        store.upsertStaged('c', VectorRecord('r2', 'p2', [1.0f64, 0.0f64],
                                              filters: kindFilters('note')), {=>
            obs.readyAbsent = !raw.contains('h:c:r:r2'.toArray())
            obs.filterWritten = raw.contains('h:c:fl:r2'.toArray())
            obs.reverseWritten = raw.contains('h:c:i:r:r2'.toArray())
            obs.hidden = store.get('c', 'r2').isNone()
        })
        @Expect(obs.readyAbsent, true)
        @Expect(obs.filterWritten, true)
        @Expect(obs.reverseWritten, true)
        @Expect(obs.hidden, true)
        @Expect(store.get('c', 'r2').isSome(), true)
        store.close()
    }

    @TestCase
    func testOverwriteClearsOldReadyBeforeNewReady(): Unit {
        let raw = Store(newPath())
        let store = FStoreVectorStore(raw)
        store.upsert('c', VectorRecord('r2', 'old', [1.0f64, 0.0f64],
                                       filters: kindFilters('note')))
        @Expect(store.get('c', 'r2').isSome(), true)

        let obs = UpsertObs()
        store.upsertStaged('c', VectorRecord('r2', 'new', [0.0f64, 1.0f64],
                                              filters: kindFilters('fact')), {=>
            obs.readyAbsent = !raw.contains('h:c:r:r2'.toArray())
            obs.hidden = store.get('c', 'r2').isNone()
        })
        @Expect(obs.readyAbsent, true)
        @Expect(obs.hidden, true)
        let latest = store.get('c', 'r2').getOrThrow()
        @Expect(latest.payload, 'new')
        @Expect(store.searchDense(VectorQuery('c', [0.0f64, 1.0f64], limit: 2,
                                              filters: kindFilters('fact'))).size, 1)
        store.close()
    }

    @TestCase
    func testCrashBeforeReadyIsRecovered(): Unit {
        let raw = Store(newPath())
        let store = FStoreVectorStore(raw)
        store.upsert('c', VectorRecord('seed0', 'p', [1.0f64, 0.0f64]))
        store.upsert('c', VectorRecord('seed1', 'p', [0.0f64, 1.0f64]))
        store.buildIndex('c', clusters: 2)

        let obs = UpsertObs()
        try {
            store.upsertStaged('c', VectorRecord('r2', 'p2', [1.0f64, 0.1f64],
                                                  filters: kindFilters('note')), {=>
                obs.filterWritten = raw.contains('h:c:fl:r2'.toArray())
                obs.reverseWritten = raw.contains('h:c:i:r:r2'.toArray())
                throw Exception('simulated crash before ready')
            })
        } catch (e: Exception) {
            obs.crashed = true
        }
        @Expect(obs.crashed, true)
        @Expect(obs.filterWritten, true)
        @Expect(obs.reverseWritten, true)
        @Expect(store.get('c', 'r2').isNone(), true)
        @Expect(store.searchDense(VectorQuery('c', [1.0f64, 0.1f64], limit: 2)).size, 2)
        @Expect(store.recover('c') >= 1, true)
        @Expect(raw.contains('h:c:d:r2'.toArray()), false)
        @Expect(raw.contains('h:c:fl:r2'.toArray()), false)
        @Expect(raw.contains('h:c:i:r:r2'.toArray()), false)
        @Expect(raw.contains('h:c:i:c:0:r2'.toArray()), false)
        @Expect(raw.contains('h:c:i:c:1:r2'.toArray()), false)
        store.close()
    }

    @TestCase
    func testMissingCentroidFallsBackToExactScan(): Unit {
        let raw = Store(newPath())
        let store = FStoreVectorStore(raw)
        let a = [1.0f64, 0.0f64]
        let bDir = [0.7660444431f64, 0.6427876097f64]
        let s = [0.9335804265f64, 0.3583679495f64]
        for(index in 0..10){
            store.upsert('c', VectorRecord('a${index}', 'A', a))
        }
        for(index in 0..9){
            store.upsert('c', VectorRecord('b${index}', 'B', bDir))
        }
        store.upsert('c', VectorRecord('b9', 'S', s))
        let queryVec = [0.9510565163f64, 0.3090169944f64]
        let baseline = store.searchDense(VectorQuery('c', queryVec, limit: 2))
        @Expect(baseline[0].id, 'b9')

        store.buildIndex('c', clusters: 2)
        // 人为删掉一个簇心键：索引不完整，检索必须回退全量扫描而不是按紧凑下标读错桶
        raw.remove('h:c:m:cent:0'.toArray())
        let after = store.searchDense(VectorQuery('c', queryVec, limit: 2))
        @Expect(after.size, 2)
        @Expect(after[0].id, baseline[0].id)
        @Expect(after[1].id, baseline[1].id)

        // 簇心损坏状态下增量写入不得落到错位簇桶里
        store.upsert('c', VectorRecord('b10', 'X', s))
        @Expect(raw.contains('h:c:i:r:b10'.toArray()), false)
        store.close()
    }

    @TestCase
    func testMixedDimensionsBuildRejected(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('d2a', 'p', [1.0f64, 0.0f64]))
        store.upsert('c', VectorRecord('d2b', 'p', [0.0f64, 1.0f64]))
        store.upsert('c', VectorRecord('d3', 'p', [1.0f64, 0.0f64, 0.0f64]))
        var threw = false
        try {
            store.buildIndex('c', clusters: 2)
        } catch (e: IllegalArgumentException) {
            threw = true
        }
        @Expect(threw, true)
        @Expect(store.indexClusters('c'), 0)
        store.close()

        // 已有有效索引时，底层数据混入异维度记录 → build 拒绝且不改动原索引
        let raw = Store(newPath())
        let guarded = FStoreVectorStore(raw)
        guarded.upsert('c', VectorRecord('d2a', 'p', [1.0f64, 0.0f64]))
        guarded.upsert('c', VectorRecord('d2b', 'p', [0.0f64, 1.0f64]))
        @Expect(guarded.buildIndex('c', clusters: 2), 2)
        let before = guarded.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 2))
        @Expect(before[0].id, 'd2a')

        raw.add('h:c:v:d:d3'.toArray(), VectorCodec.encodeDense([1.0f64, 0.0f64, 0.0f64]))
        var threwAgain = false
        try {
            guarded.buildIndex('c', clusters: 2)
        } catch (e: IllegalArgumentException) {
            threwAgain = true
        }
        @Expect(threwAgain, true)
        @Expect(guarded.indexClusters('c'), 2)
        let after = guarded.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 2))
        @Expect(after.size, 2)
        @Expect(after[0].id, before[0].id)
        guarded.close()
    }

    @TestCase
    func testDimensionMismatchUpsertInvalidatesIndex(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('d2a', 'p', [1.0f64, 0.0f64]))
        store.upsert('c', VectorRecord('d2b', 'p', [0.0f64, 1.0f64]))
        @Expect(store.buildIndex('c', clusters: 2), 2)
        @Expect(store.indexClusters('c'), 2)

        store.upsert('c', VectorRecord('d3', 'p', [1.0f64, 0.0f64, 0.0f64]))
        @Expect(store.indexClusters('c'), 0)

        let oldHits = store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 2))
        @Expect(oldHits.size, 2)
        @Expect(oldHits[0].id, 'd2a')
        let newHits = store.searchDense(VectorQuery('c', [1.0f64, 0.0f64, 0.0f64], limit: 1))
        @Expect(newHits.size, 1)
        @Expect(newHits[0].id, 'd3')
        store.close()
    }

    @TestCase
    func testNprobeRatioResolution(): Unit {
        let store = newStore()
        let a = [1.0f64, 0.0f64]
        let bDir = [0.7660444431f64, 0.6427876097f64]
        let s = [0.9335804265f64, 0.3583679495f64]
        for(index in 0..10){
            store.upsert('c', VectorRecord('a${index}', 'A', a))
        }
        for(index in 0..9){
            store.upsert('c', VectorRecord('b${index}', 'B', bDir))
        }
        store.upsert('c', VectorRecord('b9', 'S', s))
        let queryVec = [0.9510565163f64, 0.3090169944f64]
        store.buildIndex('c', clusters: 2)

        // 2 簇 × 0.5 → 探测 1 簇，结果应与显式 nprobe=1 一致（b9 在另一簇，不返回）
        let one = store.searchDense(VectorQuery('c', queryVec, limit: 2, nprobe: 1))
        let ratioHalf = store.searchDense(VectorQuery('c', queryVec, limit: 2, nprobeRatio: 0.5))
        @Expect(ratioHalf.size, 2)
        @Expect(ratioHalf[0].id, one[0].id)
        @Expect(ratioHalf[1].id, one[1].id)
        @Expect(ratioHalf[0].id != 'b9', true)

        // ratio >= 1 等价探测全部簇，并覆盖同时传入的 nprobe=1
        let ratioAll = store.searchDense(VectorQuery('c', queryVec, limit: 2,
                                                      nprobe: 1, nprobeRatio: 1.0))
        @Expect(ratioAll.size, 2)
        @Expect(ratioAll[0].id, 'b9')
        store.close()
    }

    @TestCase
    func testProbeTargetCandidatesExtendsBuckets(): Unit {
        let store = newStore()
        let a = [1.0f64, 0.0f64]
        let bDir = [0.7660444431f64, 0.6427876097f64]
        let s = [0.9335804265f64, 0.3583679495f64]
        for(index in 0..10){
            store.upsert('c', VectorRecord('a${index}', 'A', a))
        }
        for(index in 0..9){
            store.upsert('c', VectorRecord('b${index}', 'B', bDir))
        }
        store.upsert('c', VectorRecord('b9', 'S', s))
        let queryVec = [0.9510565163f64, 0.3090169944f64]
        store.buildIndex('c', clusters: 2)

        // nprobe=1 只探 A（10 个候选）；目标 20 必须追加探测 B 才能命中 b9
        let extended = store.searchDense(VectorQuery('c', queryVec, limit: 2,
                                                     nprobe: 1, probeTargetCandidates: 20))
        @Expect(extended.size, 2)
        @Expect(extended[0].id, 'b9')

        // 目标 5 已被基础 A 桶 10 个候选满足，不追加探测，结果与 nprobe=1 相同
        let enough = store.searchDense(VectorQuery('c', queryVec, limit: 2,
                                                   nprobe: 1, probeTargetCandidates: 5))
        @Expect(enough.size, 2)
        @Expect(enough[0].id != 'b9', true)
        store.close()
    }

    @TestCase
    func testExactSearchBypassesIvf(): Unit {
        let store = newStore()
        let a = [1.0f64, 0.0f64]
        let bDir = [0.7660444431f64, 0.6427876097f64]
        let s = [0.9335804265f64, 0.3583679495f64]
        for(index in 0..10){
            store.upsert('c', VectorRecord('a${index}', 'A', a))
        }
        for(index in 0..9){
            store.upsert('c', VectorRecord('b${index}', 'B', bDir))
        }
        store.upsert('c', VectorRecord('b9', 'S', s))
        let queryVec = [0.9510565163f64, 0.3090169944f64]
        let baseline = store.searchDense(VectorQuery('c', queryVec, limit: 2))
        store.buildIndex('c', clusters: 2)

        // exact=true 即使 nprobe=1 也跳过 IVF，返回与暴力基线一致的结果
        let exact = store.searchDense(VectorQuery('c', queryVec, limit: 2,
                                                  nprobe: 1, exact: true))
        @Expect(exact.size, baseline.size)
        @Expect(exact[0].id, baseline[0].id)
        @Expect(exact[1].id, baseline[1].id)
        @Expect(exact[0].id, 'b9')
        store.close()
    }

    private func bytesEqual(left: Array<Byte>, right: Array<Byte>): Bool {
        if(left.size != right.size){
            return false
        }
        for(index in 0..left.size){
            if(left[index] != right[index]){
                return false
            }
        }
        true
    }

    @TestCase
    func testKmeansIterationsEffectiveAndFallback(): Unit {
        let raw = Store(newPath())
        let store = FStoreVectorStore(raw)
        // 6 点 2 簇：初始簇心取第 0 / 第 3 条（10°），1 轮与收敛后的 10 轮簇心不同
        let seeds: Array<Array<Float64>> = [
            [1.0f64, 0.0f64],
            [0.6427876097f64, 0.7660444431f64],
            [0.6427876097f64, 0.7660444431f64],
            [0.984807753f64, 0.1736481777f64],
            [0.984807753f64, -0.1736481777f64],
            [0.984807753f64, -0.1736481777f64]
        ]
        var index: Int64 = 0
        for(vector in seeds){
            store.upsert('c', VectorRecord('p${index}', 'p', vector))
            index++
        }

        store.buildIndex('c', clusters: 2, kmeansIterations: 1, rebuildGrowthRatio: 0.0)
        let one0 = raw.get('h:c:m:cent:0'.toArray()).getOrThrow()
        let one1 = raw.get('h:c:m:cent:1'.toArray()).getOrThrow()

        store.buildIndex('c', clusters: 2, kmeansIterations: 10, rebuildGrowthRatio: 0.0)
        let ten0 = raw.get('h:c:m:cent:0'.toArray()).getOrThrow()
        let ten1 = raw.get('h:c:m:cent:1'.toArray()).getOrThrow()
        @Expect(!(bytesEqual(one0, ten0) && bytesEqual(one1, ten1)), true)

        // <=0 回退默认 10 轮
        store.buildIndex('c', clusters: 2, kmeansIterations: 0, rebuildGrowthRatio: 0.0)
        @Expect(bytesEqual(raw.get('h:c:m:cent:0'.toArray()).getOrThrow(), ten0), true)
        @Expect(bytesEqual(raw.get('h:c:m:cent:1'.toArray()).getOrThrow(), ten1), true)
        store.close()
    }

    private func keyInt(raw: Store, key: String): Int64 {
        match(raw.get(key.toArray())){
            case Some(bytes) => Int64.tryParse(String.fromUtf8(bytes)) ?? -1
            case None => -1
        }
    }

    private func keyFloat(raw: Store, key: String): Float64 {
        match(raw.get(key.toArray())){
            case Some(bytes) => Float64.tryParse(String.fromUtf8(bytes)) ?? -1.0f64
            case None => -1.0f64
        }
    }

    @TestCase
    func testGrowthPolicyPersistsAndTriggersRebuild(): Unit {
        let raw = Store(newPath())
        let store = FStoreVectorStore(raw)
        store.upsert('c', VectorRecord('p0', 'p', [1.0f64, 0.0f64]))
        store.upsert('c', VectorRecord('p1', 'p', [0.0f64, 1.0f64]))
        @Expect(store.buildIndex('c', clusters: 2, kmeansIterations: 3,
                                 rebuildGrowthRatio: 0.5f64), 2)
        @Expect(keyFloat(raw, 'h:c:m:ivfGrowth'), 0.5f64)
        @Expect(keyInt(raw, 'h:c:m:ivfBuiltN'), 2)
        @Expect(keyInt(raw, 'h:c:m:ivfAdded'), 0)
        @Expect(keyInt(raw, 'h:c:m:ivfIter'), 3)

        // 2 × 0.5 = 1：添 1 条新记录即触发自动重建，基线刷新为 3，比例/轮数保留
        store.upsert('c', VectorRecord('p2', 'p', [1.0f64, 0.0f64]))
        @Expect(keyFloat(raw, 'h:c:m:ivfGrowth'), 0.5f64)
        @Expect(keyInt(raw, 'h:c:m:ivfBuiltN'), 3)
        @Expect(keyInt(raw, 'h:c:m:ivfAdded'), 0)
        @Expect(keyInt(raw, 'h:c:m:ivfIter'), 3)
        let hits = store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 2))
        var found = false
        for(hit in hits){
            if(hit.id == 'p2'){
                found = true
            }
        }
        @Expect(found, true)
        store.close()
    }

    @TestCase
    func testGrowthPolicyBelowThresholdAndOverwrite(): Unit {
        let raw = Store(newPath())
        let store = FStoreVectorStore(raw)
        store.upsert('c', VectorRecord('a', 'p', [1.0f64, 0.0f64]))
        store.upsert('c', VectorRecord('b', 'p', [0.0f64, 1.0f64]))
        store.upsert('c', VectorRecord('c0', 'p', [0.7f64, 0.7f64]))
        @Expect(store.buildIndex('c', clusters: 2, kmeansIterations: 10,
                                 rebuildGrowthRatio: 0.5f64), 2)
        @Expect(keyInt(raw, 'h:c:m:ivfBuiltN'), 3)

        // 3 × 0.5 = 1.5：新增 1 条未达阈值，不重建
        store.upsert('c', VectorRecord('d', 'p', [1.0f64, 0.0f64]))
        @Expect(keyInt(raw, 'h:c:m:ivfBuiltN'), 3)
        @Expect(keyInt(raw, 'h:c:m:ivfAdded'), 1)

        // 覆盖写已有 id 不增加新增计数，也不触发重建
        store.upsert('c', VectorRecord('a', 'updated', [0.0f64, 1.0f64]))
        @Expect(keyInt(raw, 'h:c:m:ivfBuiltN'), 3)
        @Expect(keyInt(raw, 'h:c:m:ivfAdded'), 1)
        @Expect(store.get('c', 'a').getOrThrow().payload, 'updated')
        store.close()
    }

    @TestCase
    func testGrowthPolicyDisabledAndInvalidated(): Unit {
        let raw = Store(newPath())
        let store = FStoreVectorStore(raw)
        store.upsert('c', VectorRecord('a', 'p', [1.0f64, 0.0f64]))
        store.upsert('c', VectorRecord('b', 'p', [0.0f64, 1.0f64]))
        store.buildIndex('c', clusters: 2, kmeansIterations: 10, rebuildGrowthRatio: 0.5f64)
        @Expect(raw.contains('h:c:m:ivfGrowth'.toArray()), true)

        // 显式重建传 0 关闭策略
        store.buildIndex('c', clusters: 2, kmeansIterations: 10, rebuildGrowthRatio: 0.0f64)
        @Expect(raw.contains('h:c:m:ivfGrowth'.toArray()), false)
        @Expect(raw.contains('h:c:m:ivfBuiltN'.toArray()), false)
        @Expect(raw.contains('h:c:m:ivfAdded'.toArray()), false)
        @Expect(raw.contains('h:c:m:ivfIter'.toArray()), false)

        // 空集合构建不留下策略
        store.buildIndex('empty', clusters: 2, kmeansIterations: 10, rebuildGrowthRatio: 0.5f64)
        @Expect(raw.contains('h:empty:m:ivfGrowth'.toArray()), false)

        // 维度不符使索引失效时同时清除策略
        store.buildIndex('c', clusters: 2, kmeansIterations: 10, rebuildGrowthRatio: 0.5f64)
        @Expect(raw.contains('h:c:m:ivfGrowth'.toArray()), true)
        store.upsert('c', VectorRecord('d3', 'p', [1.0f64, 0.0f64, 0.0f64]))
        @Expect(store.indexClusters('c'), 0)
        @Expect(raw.contains('h:c:m:ivfGrowth'.toArray()), false)
        @Expect(raw.contains('h:c:m:ivfBuiltN'.toArray()), false)
        @Expect(raw.contains('h:c:m:ivfAdded'.toArray()), false)
        @Expect(raw.contains('h:c:m:ivfIter'.toArray()), false)
        store.close()
    }

    @TestCase
    func testGrowthPolicyRebuildFailureKeepsIndexAndDisables(): Unit {
        let raw = Store(newPath())
        let store = FStoreVectorStore(raw)
        store.upsert('c', VectorRecord('p0', 'p', [1.0f64, 0.0f64]))
        store.upsert('c', VectorRecord('p1', 'p', [0.0f64, 1.0f64]))
        store.buildIndex('c', clusters: 2, kmeansIterations: 10, rebuildGrowthRatio: 0.5f64)
        @Expect(raw.contains('h:c:m:ivfGrowth'.toArray()), true)

        // 绕过 upsert 注入异维度 dense，使下次自动重建在 clear 前抛 IllegalArgumentException
        raw.add('h:c:v:d:bad'.toArray(), VectorCodec.encodeDense([1.0f64, 0.0f64, 0.0f64]))
        store.upsert('c', VectorRecord('p2', 'p', [1.0f64, 0.0f64]))
        @Expect(store.get('c', 'p2').isSome(), true)
        @Expect(raw.contains('h:c:m:ivfGrowth'.toArray()), false)
        @Expect(raw.contains('h:c:m:ivfBuiltN'.toArray()), false)
        @Expect(store.indexClusters('c'), 2)
        @Expect(store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 2)).size, 2)
        store.close()
    }

    @TestCase
    func testBuildEmptyCollectionReturnsZero(): Unit {
        let store = newStore()
        @Expect(store.buildIndex('empty'), 0)
        @Expect(store.indexClusters('empty'), 0)
        @Expect(store.searchDense(VectorQuery('empty', [1.0f64, 0.0f64])).size, 0)
        store.close()
    }

    @TestCase
    func testUnbuiltIndexFallsBackToFullScan(): Unit {
        let store = newStore()
        seedTwoClusters(store, 'c')
        @Expect(store.indexClusters('c'), 0)
        let hits = store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 4))
        @Expect(hits.size, 4)
        store.close()
    }

    // ---- v0.5 两阶段写 / 恢复 / TTL ----

    /** 绕过 upsert 直接写 payload + dense，模拟「写到一半崩溃」 */
    private func rawPartial(path: String, collection: String, id: String): Store {
        let raw = Store(path)
        raw.add('h:${collection}:d:${id}'.toArray(), '{"partial":true}'.toArray())
        raw.add('h:${collection}:v:d:${id}'.toArray(), VectorCodec.encodeDense([1.0f64, 0.0f64]))
        raw
    }

    @TestCase
    func testPartialWriteIsInvisibleUntilReady(): Unit {
        pathSeq++
        let raw = rawPartial('/tmp/fhydra-partial-${pathSeq}', 'c', 'half')
        let store = FStoreVectorStore(raw)

        @Expect(store.get('c', 'half').isNone(), true)
        @Expect(store.count('c'), 0)
        @Expect(store.searchDense(VectorQuery('c', [1.0f64, 0.0f64])).size, 0)
        store.close()
    }

    @TestCase
    func testRecoverPurgesHalfWrittenRecords(): Unit {
        pathSeq++
        let raw = rawPartial('/tmp/fhydra-recover-${pathSeq}', 'c', 'half')
        let store = FStoreVectorStore(raw)

        @Expect(store.recover('c'), 1)
        // 清理是物理删除，不是仅隐藏
        @Expect(raw.contains('h:c:d:half'.toArray()), false)
        @Expect(raw.contains('h:c:v:d:half'.toArray()), false)
        store.close()
    }

    @TestCase
    func testRecoverKeepsCompleteRecords(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('ok', 'p', [1.0f64, 0.0f64]))
        @Expect(store.recover('c'), 0)
        @Expect(store.get('c', 'ok').getOrThrow().payload, 'p')
        store.close()
    }

    @TestCase
    func testTtlHidesCollectionUntilCleared(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r', 'p', [1.0f64, 0.0f64]))

        store.setTtl('c', 0)   // 立即过期
        @Expect(store.ttlOf('c') > 0, true)
        @Expect(store.get('c', 'r').isNone(), true)
        @Expect(store.count('c'), 0)
        @Expect(store.searchDense(VectorQuery('c', [1.0f64, 0.0f64])).size, 0)

        store.setTtl('c', -1)  // 取消 TTL，数据仍在
        @Expect(store.ttlOf('c'), 0)
        @Expect(store.get('c', 'r').isSome(), true)
        store.close()
    }

    // ---- v0.5.1 过滤索引 ----

    private func filters(items: Array<(String, String)>): HashMap<String, String> {
        let map = HashMap<String, String>()
        for((field, value) in items){
            map[field] = value
        }
        map
    }

    @TestCase
    func testDenseSearchFiltersByKind(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('n1', 'note', [1.0f64, 0.0f64],
                                       filters: filters([('kind', 'note')])))
        store.upsert('c', VectorRecord('f1', 'fact', [1.0f64, 0.0f64],
                                       filters: filters([('kind', 'fact')])))

        let hits = store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 5,
                                                 filters: filters([('kind', 'note')])))
        @Expect(hits.size, 1)
        @Expect(hits[0].id, 'n1')
        store.close()
    }

    @TestCase
    func testTagAndSaveDayFiltersCombine(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r1', 'p', [1.0f64, 0.0f64],
                                       filters: filters([('tags', 'a,b'), ('save_day', '20261031')])))
        store.upsert('c', VectorRecord('r2', 'p', [1.0f64, 0.0f64],
                                       filters: filters([('tags', 'c'), ('save_day', '20260101')])))

        @Expect(store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 5,
                                              filters: filters([('tags', 'b')]))).size, 1)
        @Expect(store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 5,
                                              filters: filters([('tags', 'b'),
                                                                ('save_day', '20260101')]))).size, 0)
        store.close()
    }

    @TestCase
    func testOverwriteReplacesFilterEntries(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r', 'p1', [1.0f64, 0.0f64],
                                       filters: filters([('kind', 'note')])))
        store.upsert('c', VectorRecord('r', 'p2', [1.0f64, 0.0f64],
                                       filters: filters([('kind', 'fact')])))

        @Expect(store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 5,
                                              filters: filters([('kind', 'note')]))).size, 0)
        let facts = store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 5,
                                                  filters: filters([('kind', 'fact')])))
        @Expect(facts.size, 1)
        @Expect(facts[0].id, 'r')
        store.close()
    }

    @TestCase
    func testRemoveClearsFilterEntries(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r', 'p', [1.0f64, 0.0f64],
                                       filters: filters([('kind', 'note')])))
        @Expect(store.remove('c', 'r'), true)
        @Expect(store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 5,
                                              filters: filters([('kind', 'note')]))).size, 0)
        store.close()
    }

    @TestCase
    func testSparseSearchHonorsFilters(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('n1', 'n', [1.0f64], sparse: tokens([(5, 1.0f64)]),
                                       filters: filters([('kind', 'note')])))
        store.upsert('c', VectorRecord('f1', 'f', [1.0f64], sparse: tokens([(5, 1.0f64)]),
                                       filters: filters([('kind', 'fact')])))

        let hits = store.searchSparse(SparseQuery('c', tokens([(5, 1.0f64)]), limit: 5,
                                                  filters: filters([('kind', 'fact')])))
        @Expect(hits.size, 1)
        @Expect(hits[0].id, 'f1')
        store.close()
    }

    @TestCase
    func testUnknownFilterFieldMatchesNothing(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r', 'p', [1.0f64, 0.0f64],
                                       filters: filters([('kind', 'note')])))
        // 不在白名单的字段没有索引，交集为空（明确不匹配）
        @Expect(store.searchDense(VectorQuery('c', [1.0f64, 0.0f64], limit: 5,
                                              filters: filters([('author', 'x')]))).size, 0)
        store.close()
    }

    @TestCase
    func testNamedDenseFieldsAndSaveTimeOrder(): Unit {
        let store = newStore()
        let first = HashMap<String, Array<Float64>>()
        first['title'] = [1.0f64, 0.0f64]
        first['content'] = [0.0f64, 1.0f64]
        store.upsert('c', VectorRecord('r1', 'p1', [0.0f64, 0.0f64], vectors: first, saveTime: 20))

        let second = HashMap<String, Array<Float64>>()
        second['title'] = [0.0f64, 1.0f64]
        second['content'] = [1.0f64, 0.0f64]
        store.upsert('c', VectorRecord('r2', 'p2', [0.0f64, 0.0f64], vectors: second, saveTime: 10))

        // 同一查询按不同字段得到不同结果
        let byContent = store.searchDenseField(VectorQuery('c', [1.0f64, 0.0f64], limit: 1), 'content')
        @Expect(byContent.size, 1)
        @Expect(byContent[0].id, 'r2')
        let byTitle = store.searchDenseField(VectorQuery('c', [1.0f64, 0.0f64], limit: 1), 'title')
        @Expect(byTitle[0].id, 'r1')

        let record = store.get('c', 'r1').getOrThrow()
        @Expect(record.vectors['title'].size, 2)
        @Expect(record.saveTime, 20)

        // ids 按 (saveTime, id) 升序
        let ids = store.ids('c', 0, 10)
        @Expect(ids[0], 'r2')
        @Expect(ids[1], 'r1')
        store.close()
    }

    @TestCase
    func testIdsPagingSkipsPartialRecords(): Unit {
        pathSeq++
        let raw = rawPartial('/tmp/fhydra-ids-${pathSeq}', 'c', 'half')
        let store = FStoreVectorStore(raw)
        store.upsert('c', VectorRecord('b', 'B', [1.0f64]))
        store.upsert('c', VectorRecord('a', 'A', [1.0f64]))

        let first = store.ids('c', 0, 1)
        let second = store.ids('c', 1, 1)
        @Expect(first.size, 1)
        @Expect(first[0], 'a')
        @Expect(second[0], 'b')
        // 半成品（无 ready）不参与导出
        @Expect(store.ids('c', 0, 10).size, 2)
        store.close()
    }

    @TestCase
    func testExportCopiesRecordsToAnotherStore(): Unit {
        let source = newStore()
        source.upsert('c', VectorRecord('r1', 'P1', [1.0f64, 0.0f64],
                                        sparse: tokens([(7, 0.5f64)]),
                                        colbert: [[1.0f64, 0.0f64]]))
        let target = newStore()

        @Expect(source.exportTo('c', target, 'copy'), 1)
        let record = target.get('copy', 'r1').getOrThrow()
        @Expect(record.payload, 'P1')
        @Expect(record.dense.size, 2)
        @Expect(record.sparse.get(7).getOrThrow(), 0.5f64)
        @Expect(record.colbert.size, 1)
        @Expect(target.searchDense(VectorQuery('copy', [1.0f64, 0.0f64])).size, 1)
        source.close()
        target.close()
    }

    @TestCase
    func testPurgeExpiredRemovesEverything(): Unit {
        let store = newStore()
        store.upsert('c', VectorRecord('r', 'p', [1.0f64, 0.0f64]))
        store.setTtl('c', 0)

        @Expect(store.purgeExpired('c') > 0, true)
        @Expect(store.get('c', 'r').isNone(), true)
        @Expect(store.count('c'), 0)

        store.setTtl('c', -1)
        @Expect(store.get('c', 'r').isNone(), true)   // 已物理删除
        store.close()
    }
}
