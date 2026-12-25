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

/**
 * IVF 检索/构建调优参数的默认值（唯一来源）。
 *
 * fhydra 请求参数（`SearchParam` / `BuildIndexParam`）的默认值直接引用这里的常量，
 * 不另设第二套默认值；语义见 `f_hydra/README.md` 的 IVF 段。
 */
public class VectorTuning {
    private init() {
    }

    /** 基础探测簇数；`nprobe <= 0` 也回退到该值，上限为当前簇数 */
    public static let DEFAULT_NPROBE: Int64 = 8
    /** 按簇数比例探测；`> 0` 时覆盖 `nprobe`，`0.0` 关闭 */
    public static let DEFAULT_NPROBE_RATIO: Float64 = 0.0
    /** 跳过 IVF、强制全量精确扫描；`false` 关闭 */
    public static let DEFAULT_EXACT: Bool = false
    /** k-means 训练轮数；`kmeansIterations <= 0` 回退到该值 */
    public static let DEFAULT_KMEANS_ITERATIONS: Int64 = 10
    /** 追加探测直到累计唯一候选 id 数达标；`0` 关闭 */
    public static let DEFAULT_PROBE_TARGET_CANDIDATES: Int64 = 0
    /** 索引构建后新增记录达到 `构建时记录数 × ratio` 时自动重建；`0.0` 关闭 */
    public static let DEFAULT_REBUILD_GROWTH_RATIO: Float64 = 0.0
}
