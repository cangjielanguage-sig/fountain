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
package fountain::f_llm.llm

/**
 * 模型地址：`<model-name>` 或 `<provider>/<model-name>`。
 *
 * - 没有 `/` 时按无前缀处理，`provider` 为 `None`；
 * - 有 `/` 时按**第一个** `/` 切分，供应商与模型名都非空才合法，否则视为非法地址；
 * - `<model-name>` 指统一模型名（`llm_name`），平台实际模型名（`actual_llm_name`）只用于请求报文，不参与寻址。
 */
public class ModelAddress {
    /** 供应商前缀；无前缀为 `None` */
    public let provider: ?String

    /** 统一模型名（`LLMConf.llmName`） */
    public let modelName: String

    private init(provider: ?String, modelName: String) {
        this.provider = provider
        this.modelName = modelName
    }

    /**
     * 解析模型地址；空串、前缀为空、模型名为空返回 `None`（非法地址不得退化为整串模型名）。
     */
    public static func parse(raw: String): ?ModelAddress {
        if(raw.isEmpty()){
            return None<ModelAddress>
        }
        match(raw.indexOf('/')){
            case Some(index) =>
                if(index == 0 || index == raw.size - 1){
                    return None<ModelAddress>
                }
                return Some(ModelAddress(Some(raw[0 .. index]), raw[index + 1 .. raw.size]))
            case None =>
                return Some(ModelAddress(None<String>, raw))
        }
    }

    /** 规范写法：带前缀为 `provider/modelName`，否则为 `modelName`；同时用作调度器缓存键 */
    public func toString(): String {
        match(provider){
            case Some(p) => '${p}/${modelName}'
            case None => modelName
        }
    }
}
