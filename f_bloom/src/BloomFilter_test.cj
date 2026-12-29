/*
Copyright (c) 2025 WuJingrun（吴京润）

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
package fountain::f_bloom

import std.binary.*
import std.collection.*
import fountain::f_base.*
import std.unittest.*
import std.unittest.testmacro.*

/** 只实现 ToString 的类型，验证 add(ToString) 取 toString() 的字节 */
class Named <: ToString {
    private let s: String

    init(s: String) {
        this.s = s
    }

    public func toString(): String {
        s
    }
}

/** 只实现 Hashable 的类型，验证 add(Hashable) 取 hashCode 的 8 字节 */
class Key <: Hashable {
    private let v: Int64

    init(v: Int64) {
        this.v = v
    }

    public func hashCode(): Int64 {
        v
    }
}

/** 读取小端 Int64（测试侧独立解码，不复用被测私有方法） */
func le64(b: Array<Byte>, off: Int64): Int64 {
    var v = 0u64
    for (i in 0..8) {
        v |= UInt64(b[off + i]) << (i * 8)
    }
    v.toInt()
}

func seedList(f: BloomFilter): ArrayList<UInt64> {
    let out = ArrayList<UInt64>()
    for (s in f.seeds) {
        out.add(s)
    }
    out
}

@Test
public class BloomFilterTest {
    /** 空过滤器不应误报任何元素 */
    @TestCase
    public func emptyFilterContainsNothing() {
        let f = BloomFilter.new(100, 0.01)
        @Assert(!f.mightContain('alpha'))
        @Assert(!f.mightContain(Array<Byte>(4, repeat: 0x5au8)))
        @Assert(f.bitCount > 0)
    }

    /** 已添加的元素必须全部被找到（无假阴性） */
    @TestCase
    public func addedElementsAreAlwaysFound() {
        let f = BloomFilter.new(500, 0.01)
        for (i in 0..500) {
            f.add('item-${i}')
        }
        for (i in 0..500) {
            @Assert(f.mightContain('item-${i}'))
        }
    }

    /** 位图位数与哈希个数按 n、p 计算 */
    @TestCase
    public func optimalParametersForCommonInputs() {
        let f = BloomFilter.new(100, 0.01)
        // m = ceil(-(100 * ln 0.01) / (ln 2)^2) = ceil(958.49) = 959
        // k = ceil(959 / 100 * ln 2) = ceil(6.647) = 7
        @Assert(f.bitCount == 959)
        @Assert(seedList(f).size == 7)
        @Assert(f.n == 100)
        @Assert(f.p == 0.01)

        let g = BloomFilter.new(1, 0.01)
        // m = ceil(9.585) = 10, k = ceil(6.93) = 7
        @Assert(g.bitCount == 10)
        @Assert(seedList(g).size == 7)

        let h = BloomFilter.new(100, 0.001)
        // m = ceil(100 * 6.9078 / 0.48045) = ceil(1437.8) = 1438
        // k = ceil(14.38 * 0.6931) = ceil(9.97) = 10
        @Assert(h.bitCount == 1438)
        @Assert(seedList(h).size == 10)
    }

    /** 显式种子：迭代器按序返回；同种子同数据产生的序列化字节完全一致 */
    @TestCase
    public func explicitSeedsAreReportedAndDeterministic() {
        let seeds = [0x1111u64, 0x2222u64, 0x3333u64]
        let f1 = BloomFilter.new(50, 0.01, seeds)
        let f2 = BloomFilter.new(50, 0.01, seeds)
        let reported = seedList(f1)
        @Assert(reported.size == 3)
        for (i in 0..3) {
            @Assert(reported[i] == seeds[i])
        }
        f1.add('abc')
        f1.add('def')
        f2.add('abc')
        f2.add('def')
        @Assert(f1.serialize() == f2.serialize())
    }

    /** 不同种子：同样的数据落在不同的位上 */
    @TestCase
    public func differentSeedsChangeBitPattern() {
        let f1 = BloomFilter.new(50, 0.01, [1u64, 2u64])
        let f2 = BloomFilter.new(50, 0.01, [3u64, 4u64])
        f1.add('abc')
        f2.add('abc')
        let s1 = f1.serialize()
        let s2 = f2.serialize()
        // 头部含种子本身必然不同，这里只比较种子区之后的位图区
        let bitsStart = 8 + 8 + 8 + 2 * 8 + 8
        @Assert(s1[bitsStart .. s1.size] != s2[bitsStart .. s2.size])
        // 且各自都包含自己的元素
        @Assert(f1.mightContain('abc'))
        @Assert(f2.mightContain('abc'))
    }

    /** 序列化格式：n(8)+p(8)+seedCount(8)+seeds+bitCount(8)+bits，小端 */
    @TestCase
    public func serializeLayoutHasDocumentedSizeAndFields() {
        let seeds = [10u64, 20u64, 30u64, 40u64]
        let f = BloomFilter.new(100, 0.01, seeds)
        f.add('abc')
        let s = f.serialize()
        let wordCount = (f.bitCount + 63) / 64
        @Assert(s.size == 8 + 8 + 8 + 4 * 8 + 8 + wordCount * 8)
        @Assert(le64(s, 0) == 100)
        @Assert(Float64.readLittleEndian(s[8 .. 16]) == 0.01)
        @Assert(le64(s, 16) == 4)
        for (i in 0..4) {
            @Assert(le64(s, 24 + i * 8) == Int64(seeds[i]))
        }
        @Assert(le64(s, 24 + 4 * 8) == f.bitCount)
        // 位图区至少有 1 个位被置上
        var nonzero = false
        let bitsStart = 8 + 8 + 8 + 4 * 8 + 8
        for (i in bitsStart..s.size) {
            if (s[i] != 0) {
                nonzero = true
                break
            }
        }
        @Assert(nonzero)
    }

    /** 序列化→反序列化：元数据、成员、位图都保留，再次序列化字节完全一致 */
    @TestCase
    public func serializeDeserializeRoundTripPreservesState() {
        let seeds = [7u64, 8u64, 9u64]
        let f = BloomFilter.new(200, 0.01, seeds)
        let members = ['m0', 'm1', 'm2', 'm3', 'm4']
        for (m in members) {
            f.add(m)
        }
        let restored = BloomFilter.deserialize(f.serialize())
        @Assert(restored.n == f.n)
        @Assert(restored.p == f.p)
        @Assert(restored.bitCount == f.bitCount)
        let r1 = seedList(f)
        let r2 = seedList(restored)
        @Assert(r1.size == r2.size)
        for (i in 0..r1.size) {
            @Assert(r1[i] == r2[i])
        }
        for (m in members) {
            @Assert(restored.mightContain(m))
        }
        @Assert(!restored.mightContain('never-added'))
        @Assert(restored.serialize() == f.serialize())
        @Assert(!f.mightContain('never-added'))
    }

    /** 输入不足 24 字节：回退为 n=1,p=0.01 的默认过滤器 */
    @TestCase
    public func deserializeRejectsShortInput() {
        let f = BloomFilter.deserialize(Array<Byte>(23, repeat: 0u8))
        @Assert(f.n == 1)
        @Assert(f.p == 0.01)
        @Assert(f.bitCount == 10)
        @Assert(!f.mightContain('x'))
    }

    /** 非法 n / p / seedCount：拒绝并回退默认，不得按损坏值分配 */
    @TestCase
    public func deserializeRejectsInvalidHeader() {
        // 构造一个合法序列，然后逐项破坏头部字段
        let good = BloomFilter.new(10, 0.01, [1u64]).serialize()
        func withHeader(n: Int64, p: Float64, seedCount: Int64): Array<Byte> {
            let b = good.clone()
            for (i in 0..8) {
                b[i] = UInt8((n.toUInt() >> (i * 8)) & 0xFFu64)
                b[16 + i] = UInt8((seedCount.toUInt() >> (i * 8)) & 0xFFu64)
            }
            let pBytes = Array<Byte>(8, repeat: 0u8)
            p.writeLittleEndian(pBytes)
            pBytes.copyTo(b, 0, 8, 8)
            b
        }
        // n 为 0 或超过上界
        @Assert(BloomFilter.deserialize(withHeader(0, 0.01, 1)).n == 1)
        @Assert(BloomFilter.deserialize(withHeader(10000001, 0.01, 1)).n == 1)
        // p 必须在 (0, 1) 内
        @Assert(BloomFilter.deserialize(withHeader(10, 0.0, 1)).p == 0.01)
        @Assert(BloomFilter.deserialize(withHeader(10, 1.0, 1)).p == 0.01)
        // seedCount 为 0 或超过上界
        @Assert(BloomFilter.deserialize(withHeader(10, 0.01, 0)).n == 1)
        @Assert(BloomFilter.deserialize(withHeader(10, 0.01, 65)).n == 1)
        // 未破坏原序列
        @Assert(BloomFilter.deserialize(good).n == 10)
    }

    /** 种子区/位图区被截断：回退默认，不越界读取 */
    @TestCase
    public func deserializeRejectsTruncatedPayload() {
        let f = BloomFilter.new(50, 0.01, [1u64, 2u64])
        f.add('abc')
        let s = f.serialize()
        // 截断种子区（声明 2 个种子，但只保留 1 个种子的字节）
        let cutSeeds = s[0 .. 24 + 8]
        @Assert(BloomFilter.deserialize(cutSeeds).n == 1)
        // 截断位图区
        let cutBits = s[0 .. s.size - 8]
        @Assert(BloomFilter.deserialize(cutBits).n == 1)
    }

    /** 误判率统计：固定种子下非成员误判数量不超过配置 p 的宽松上界 */
    @TestCase
    public func falsePositiveRateStaysNearConfiguredP() {
        let f = BloomFilter.new(200, 0.01, [0x1111u64, 0x2222u64, 0x3333u64, 0x4444u64])
        for (i in 0..200) {
            f.add('member-${i}')
        }
        var fp = 0
        for (i in 0..1000) {
            let probe = 'other-${i}'
            if (f.mightContain(probe)) {
                fp += 1
            }
        }
        // k=4、m≈1917 时理论误判率约 1.3%，1000 次里给 4% 的宽松上界
        @Assert(fp <= 40)
        // 成员全部命中（假阴性为 0）
        for (i in 0..200) {
            @Assert(f.mightContain('member-${i}'))
        }
    }

    /** add(ToString) 与 add(String) 对同一文本等价 */
    @TestCase
    public func addToStringHashesTextBytes() {
        let seeds = [0x55u64, 0x66u64, 0x77u64]
        let f1 = BloomFilter.new(50, 0.01, seeds)
        let f2 = BloomFilter.new(50, 0.01, seeds)
        f1.add(Named('hello'))
        f2.add('hello')
        @Assert(f1.serialize() == f2.serialize())
        f1.add('world')
        f2.add(Named('world'))
        @Assert(f1.mightContain(Named('world')))
        @Assert(f1.serialize() == f2.serialize())
    }

    /** add(Hashable) 按 hashCode 的 8 字节计算：同值等价、异值区分 */
    @TestCase
    public func addHashableUsesHashCodeBytes() {
        let seeds = [0x88u64, 0x99u64]
        let f1 = BloomFilter.new(50, 0.01, seeds)
        let f2 = BloomFilter.new(50, 0.01, seeds)
        f1.add(Key(7))
        f2.add(Key(7))
        @Assert(f1.serialize() == f2.serialize())
        @Assert(f1.mightContain(Key(7)))
        let f3 = BloomFilter.new(50, 0.01, seeds)
        f3.add(Key(8))
        @Assert(f3.serialize() != f1.serialize())
    }
}
