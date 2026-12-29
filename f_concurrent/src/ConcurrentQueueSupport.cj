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
package fountain::f_concurrent

/** 将数组队列初始容量归一化为 >= 16 的 2 的幂。 */
func normalizeConcurrentQueueCapacity(initialCapacity: Int64): Int64 {
    if (initialCapacity <= 0) {
        throw IllegalArgumentException("initialCapacity must be positive")
    }
    var cap = 16i64
    while (cap < initialCapacity) {
        if (cap > (Int64.Max / 2)) {
            throw IllegalArgumentException("initialCapacity is too large")
        }
        cap *= 2
    }
    cap
}

/** 弱一致快照迭代器：基于调用 iterator()/toArray() 时的数组快照。 */
class ConcurrentSnapshotIterator<T> <: Iterator<T> {
    private let snapshot: Array<T>
    private var index = 0i64

    init(snapshot: Array<T>) {
        this.snapshot = snapshot
    }

    public func next(): ?T {
        if (index < snapshot.size) {
            let value = snapshot[index]
            index += 1
            return Some(value)
        }
        None<T>
    }
}
