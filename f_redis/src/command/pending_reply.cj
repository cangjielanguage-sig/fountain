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
package fountain::f_redis.command

/**
 * 返回类型尚未定型的占位类型。
 *
 * 仅用于 03 清单中标记为 `T` 的命令（当前 103 条）：这些命令要么因选项不同返回不同形状
 * （`HRANDFIELD`/`LPOS`/`GEORADIUS`/`EVAL`），要么返回的嵌套结构还没定义专用类型
 * （`XRANGE`/`FT.SEARCH`/`CLUSTER SLOTS`）。
 *
 * **不对外承诺任何行为**：T3.4 定型后这些签名会逐个替换成专用类型，本类随之删除。
 */
public class PendingReply {
    public init() {}
}
