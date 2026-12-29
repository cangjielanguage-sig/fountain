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
package fountain::f_llm.loom

import std.sync.*
import std.time.*

class TimeoutBox {
    private let mutex = Mutex()
    private var doneFlag: Bool = false
    private var valueText: String = ''
    private var errorText: String = ''

    public func finish(value!: String = '', error!: String = ''): Unit {
        synchronized(mutex) {
            valueText = value
            errorText = error
            doneFlag = true
        }
    }

    public func isDone(): Bool {
        let box = TimeoutFlagBox()
        synchronized(mutex) {
            box.value = doneFlag
        }
        box.value
    }

    public func valueOf(): String {
        let box = TimeoutTextHolder()
        synchronized(mutex) {
            box.value = valueText
        }
        box.value
    }

    public func errorOf(): String {
        let box = TimeoutTextHolder()
        synchronized(mutex) {
            box.value = errorText
        }
        box.value
    }
}

class TimeoutFlagBox {
    public var value: Bool = false
}

class TimeoutTextHolder {
    public var value: String = ''
}

class TokenBoolBox {
    public var value: Bool = false
}

/** 取消令牌：超时/取消时置位，让迟到动作在写外部状态前检查并放弃 */
public class LoomCancelToken {
    private let mutex = Mutex()
    private var cancelled: Bool = false

    public init() {
    }

    public func cancel(): Unit {
        synchronized(mutex) {
            cancelled = true
        }
    }

    public func isCancelled(): Bool {
        let box = TokenBoolBox()
        synchronized(mutex) {
            box.value = cancelled
        }
        box.value
    }
}

/**
 * 带超时的调用包装。
 *
 * Cangjie 无法强杀线程，所以超时的语义是「**调用方按时返回**，被调用方在后台自行结束」——
 * 对 loom 来说够用：步骤失败会被流程记为错误，不会把整个流程挂死。
 */
public class LoomTimeout {
    private init() {
    }

    /** @return 正常时返回结果；超时返回 `timeout after Nms`；异常返回 `error: …` */
    public static func call(action: () -> String, timeoutMs: Int64, token!: ?LoomCancelToken = None): String {
        let box = TimeoutBox()
        spawn { =>
            try{
                let value = action()
                box.finish(value: value)
            }catch(error: Exception){
                box.finish(error: error.message)
            }
        }
        var waited: Int64 = 0
        while(!box.isDone() && waited < timeoutMs){
            sleep(Duration.millisecond * 10)
            waited += 10
        }
        if(!box.isDone()){
            // 超时即吊销令牌：迟到动作在写外部状态前检查到取消并放弃
            match(token){
                case Some(value) => value.cancel()
                case None => ()
            }
            return 'timeout after ${timeoutMs}ms'
        }
        let errorText = box.errorOf()
        if(!errorText.isEmpty()){
            return 'error: ${errorText}'
        }
        box.valueOf()
    }
}
