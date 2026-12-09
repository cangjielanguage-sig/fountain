package fountain::f_redis.pool

import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*

/** 假 SCAN：按 (节点, 游标) 返回预设页，并记录调用顺序。 */
class FakeScan <: Resource {
    let pages = ArrayList<(String, String, String, ArrayList<String>)>() // (node, cursor, next, keys)
    let calls = ArrayList<String>()                                      // "node|cursor|count"

    public func isClosed(): Bool {
        return false
    }

    public func close(): Unit {}

    func add(node: String, cursor: String, next: String, keys: Array<String>): Unit {
        let list = ArrayList<String>()
        for (k in keys) {
            list.add(k)
        }
        pages.add((node, cursor, next, list))
    }

    func scan(node: String, cursor: String, count: Int64): (String, ArrayList<String>) {
        calls.add(node + "|" + cursor + "|" + count.toString())
        for (p in pages) {
            if (p[0] == node && p[1] == cursor) {
                return (p[2], p[3])
            }
        }
        return ("0", ArrayList<String>())
    }
}

@Test
public class KeyIterator_test {
    private func nodes(items: Array<String>): ArrayList<String> {
        let out = ArrayList<String>()
        for (i in items) {
            out.add(i)
        }
        return out
    }

    @TestCase
    public func iteratesAllPagesOfOneNode(): Unit {
        let fake = FakeScan()
        fake.add("a:6379", "0", "7", ["k1", "k2"])
        fake.add("a:6379", "7", "0", ["k3"])
        let it = KeyIterator(nodes(["a:6379"]), fake.scan, count: 10)
        let seen = ArrayList<String>()
        while (true) {
            match (it.next()) {
                case Some(k) => seen.add(k)
                case None => break
            }
        }
        @Assert(3, seen.size)
        @Assert("k1", seen[0])
        @Assert("k3", seen[2])
        @Assert(2, fake.calls.size)
        @Assert("a:6379|0|10", fake.calls[0])
    }

    @TestCase
    public func walksNodesInOrder(): Unit {
        let fake = FakeScan()
        fake.add("a:6379", "0", "0", ["a1"])
        fake.add("b:6379", "0", "0", ["b1", "b2"])
        let it = KeyIterator(nodes(["a:6379", "b:6379"]), fake.scan, count: 5)
        let seen = ArrayList<String>()
        while (true) {
            match (it.next()) {
                case Some(k) => seen.add(k)
                case None => break
            }
        }
        @Assert(3, seen.size)
        @Assert("a1", seen[0])
        @Assert("b2", seen[2])
        @Assert("b:6379|0|5", fake.calls[1])
    }

    @TestCase
    public func emptyPageStillAdvancesNode(): Unit {
        let fake = FakeScan()
        fake.add("a:6379", "0", "0", ["a1"])
        fake.add("b:6379", "0", "0", [])
        let it = KeyIterator(nodes(["a:6379", "b:6379"]), fake.scan, count: 100)
        var n = 0
        while (true) {
            match (it.next()) {
                case Some(_) => n += 1
                case None => break
            }
        }
        @Assert(1, n)
    }

    @TestCase
    public func exhaustedIteratorKeepsReturningNone(): Unit {
        let fake = FakeScan()
        fake.add("a:6379", "0", "0", ["k"])
        let it = KeyIterator(nodes(["a:6379"]), fake.scan, count: 10)
        @Assert(Some("k"), it.next())
        @Assert(true, it.next().isNone())
        @Assert(true, it.next().isNone())
        @Assert(1, fake.calls.size)
    }
}
