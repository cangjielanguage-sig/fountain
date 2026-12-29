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
package fountain::fmq.metrics

import std.collection.ArrayList
import std.collection.concurrent.ConcurrentHashMap
import std.sync.AtomicInt64

/**
 * 节点内指标计数器。
 *
 * 只保存进程启动以来的累计值；`backlog` / `lagMs` 由查询方按游标位置实时计算。
 * 键为 `topic\0group\0name`，并发自增，不阻塞消息路径。
 */
protected class MQMetrics {
    private let counters = ConcurrentHashMap<String, AtomicInt64>()

    private static func key(topic: String @ local?, group: String @ local?, name: String): String {
        "${topic}\u{0}${group}\u{0}${name}"
    }

    /**
     * 自增：用一次 `entryView` 完成「取或建 + 自增」。
     *
     * 分两步（`addIfAbsent` 后 `get().getOrThrow()`）会在并发删除时拿到 `None` 并抛异常，
     * 把指标问题变成消费路径的 `INTERNAL`（R4-G4）。
     */
    private func bump(topic: String @ local?, group: String @ local?, name: String): Unit {
        counters.entryView(key(topic, group, name)) {view =>
            match (view.value) {
                case Some(counter) =>
                    counter.fetchAdd(1)
                    ()
                case None =>
                    view.value = AtomicInt64(1)
            }
        }
        ()
    }

    private func valueOf(topic: String @ local?, group: String @ local?, name: String): Int64 {
        match (counters.get(key(topic, group, name))) {
            case Some(counter) => counter.load()
            case None => 0
        }
    }

    /** 删除主题时清空计数器，避免同名重建复用旧值（A61）。 */
    protected func removeTopic(topic: String @ local?): Unit {
        let prefix = "${topic}\u{0}"
        let victims = ArrayList<String>()
        for ((key, _) in counters) {
            if (key.startsWith(prefix)) {
                victims.add(key)
            }
        }
        for (key in victims) {
            counters.remove(key)
        }
    }

    /** 删除订阅组时清空计数器。 */
    protected func removeGroup(topic: String @ local?, group: String @ local?): Unit {
        let prefix = "${topic}\u{0}${group}\u{0}"
        let victims = ArrayList<String>()
        for ((key, _) in counters) {
            if (key.startsWith(prefix)) {
                victims.add(key)
            }
        }
        for (key in victims) {
            counters.remove(key)
        }
    }

    /** 当前计数器条目数（用例断言清理效果）。 */
    protected prop size: Int64 {
        get() {
            counters.size
        }
    }

    protected func incDelivered(topic: String @ local?, group: String @ local?): Unit {
        bump(topic, group, "delivered")
    }

    protected func incAcked(topic: String @ local?, group: String @ local?): Unit {
        bump(topic, group, "acked")
    }

    protected func incRedelivered(topic: String @ local?, group: String @ local?): Unit {
        bump(topic, group, "redelivered")
    }

    protected func incDeadLettered(topic: String @ local?, group: String @ local?): Unit {
        bump(topic, group, "deadLettered")
    }

    protected func deliveredOf(topic: String @ local?, group: String @ local?): Int64 {
        valueOf(topic, group, "delivered")
    }

    protected func ackedOf(topic: String @ local?, group: String @ local?): Int64 {
        valueOf(topic, group, "acked")
    }

    protected func redeliveredOf(topic: String @ local?, group: String @ local?): Int64 {
        valueOf(topic, group, "redelivered")
    }

    protected func deadLetteredOf(topic: String @ local?, group: String @ local?): Int64 {
        valueOf(topic, group, "deadLettered")
    }

    // ===== 跳过计数（R3-M4/M8）：只统计「越过」，损坏不计入 =====

    protected func incSkippedUnreadable(topic: String @ local?, group: String @ local?): Unit {
        bump(topic, group, "skippedUnreadable")
    }

    protected func incSkippedNoMatch(topic: String @ local?, group: String @ local?): Unit {
        bump(topic, group, "skippedNoMatch")
    }

    protected func incSkippedUnsupported(topic: String @ local?, group: String @ local?): Unit {
        bump(topic, group, "skippedUnsupported")
    }

    protected func skippedUnreadableOf(topic: String @ local?, group: String @ local?): Int64 {
        valueOf(topic, group, "skippedUnreadable")
    }

    protected func skippedNoMatchOf(topic: String @ local?, group: String @ local?): Int64 {
        valueOf(topic, group, "skippedNoMatch")
    }

    protected func skippedUnsupportedOf(topic: String @ local?, group: String @ local?): Int64 {
        valueOf(topic, group, "skippedUnsupported")
    }
}