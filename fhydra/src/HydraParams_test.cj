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

import std.unittest.*
import std.unittest.testmacro.*

import fountain::f_data.*
import fountain::f_data.base.DataObject
import fountain::f_hydra.*

/** fhydra 请求参数默认值必须与 f_hydra `VectorTuning` 常量一致，且新字段可从 JSON 填充 */
@Test
public class HydraParams_test {

    @TestCase
    func testSearchParamDefaultsMatchFhydra(): Unit {
        let param = SearchParam()
        @Expect(param.nprobe, VectorTuning.DEFAULT_NPROBE)
        @Expect(param.nprobeRatio, VectorTuning.DEFAULT_NPROBE_RATIO)
        @Expect(param.exact, VectorTuning.DEFAULT_EXACT)
        @Expect(param.probeTargetCandidates, VectorTuning.DEFAULT_PROBE_TARGET_CANDIDATES)
    }

    @TestCase
    func testBuildIndexParamDefaultsMatchFhydra(): Unit {
        let param = BuildIndexParam()
        @Expect(param.clusters, 0)
        @Expect(param.kmeansIterations, VectorTuning.DEFAULT_KMEANS_ITERATIONS)
        @Expect(param.rebuildGrowthRatio, VectorTuning.DEFAULT_REBUILD_GROWTH_RATIO)
    }

    @TestCase
    func testNewSearchFieldsPopulateFromJson(): Unit {
        let json = '{"collection":"c","dense":[1.0,0.0],"limit":5,"nprobe":16,'
                 + '"nprobeRatio":0.5,"exact":true,"probeTargetCandidates":64}'
        let param = match (DataObject<SearchParam>.populate(JsonValue.fromStr(json).toData())) {
            case Some(value) => value
            case None => throw Exception('cannot populate SearchParam')
        }
        @Expect(param.collection, 'c')
        @Expect(param.nprobe, 16)
        @Expect(param.nprobeRatio, 0.5f64)
        @Expect(param.exact, true)
        @Expect(param.probeTargetCandidates, 64)
    }

    @TestCase
    func testNewBuildFieldsPopulateFromJson(): Unit {
        let json = '{"collection":"c","clusters":16,"kmeansIterations":25,"rebuildGrowthRatio":0.25}'
        let param = match (DataObject<BuildIndexParam>.populate(JsonValue.fromStr(json).toData())) {
            case Some(value) => value
            case None => throw Exception('cannot populate BuildIndexParam')
        }
        @Expect(param.collection, 'c')
        @Expect(param.clusters, 16)
        @Expect(param.kmeansIterations, 25)
        @Expect(param.rebuildGrowthRatio, 0.25f64)
    }
}
