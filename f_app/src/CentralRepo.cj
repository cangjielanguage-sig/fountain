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
package fountain::f_app

/**
 * 查询中心仓中某模块的最新已发布版本（一次请求，不做重试）。
 *
 * 返回：
 * - `Some(Some(version))`：查到最新已发布版本
 * - `Some(None)`：中心仓尚无该模块的任何制品（code 600009）
 * - `None`：本次查询失败（网络/解析异常或其它返回码），可重试
 */
func fetchLatestPublished(organization: String, module: String): ?Option<String> {
    let url = 'https://pkg.cangjie-lang.cn/v1/artifact/getPackageMetadata?group=${organization}&moduleName=${module}'
    println('querying latest published version of ${organization}::${module} ...; url: ${url}')
    var tls = TlsClientConfig()
    tls.verifyMode = TrustAll
    let client = ClientBuilder().tlsConfig(tls).build()
    try{
        let resp = client.get(url)
        let body = StringReader(resp.body).readToEnd()
        let json = JsonValue.fromStr(body).asObject()
        let code = (json.get('code')?.asInt().toInt64()) ?? 0
        let msg = (json.get('msg')?.asString().value) ?? ''
        println('query url response - code: ${code}, msg: ${msg}')
        if(code == 200 && msg == 'success'){
            let dataObj = json.get('data')?.asObject()
            let latest = if (let Some(obj) <- dataObj) {
                match (obj.get('version')) {
                    case Some(v) => v.asString().value
                    case None => ''
                }
            } else {
                ''
            }
            return Some(if(latest.isEmpty()){ None<String> } else { Some(latest) })
        }else if(code == 600009){
            return Some(None<String>)
        }
        None<Option<String>>
    }catch(e: Exception){
        e.printStackTrace()
        None<Option<String>>
    } finally{
        client.close()
    }
}
