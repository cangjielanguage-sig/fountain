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
package fountain::f_pool

internal import std.time.MonoTime

class Ref<T> {
    private var pooledTime_: ?MonoTime = None
    //value是?T，目的是为了判定是否执行过终结器
    Ref(private var value: ?T, private let idleTimeout: Duration, private let destroy: (T) -> Unit){
        if (idleTimeout > Duration.Zero) {
            pooledTime_ = Some(MonoTime.now())
        }
    }
    ~init(){
        if(let Some(v) <- value){
            try{
                destroy(v)
            }catch(e: Exception){
                logger.warn('Error on destroying', e)
            }finally{
                value = None
            }
        }
    }
    func get(): ?T {
        value
    }
    /**
     * 取走值并把 `value` 置空：**借出**与**显式销毁**之后都必须调用它。
     * 终结器只看 `value` 是否还在 —— 不 `take()` 的话，借出的池项会在借用方手里被销毁，
     * 显式销毁过的池项会被终结器销毁第二次（见 .autocode/bugs/bug-pool.md §1.1）。
     */
    func take(): ?T {
        let v = value
        value = None
        v
    }
    prop pooledTime: MonoTime {
        get(){
            match(pooledTime_) {
                case Some(t) => t
                case None => MonoTime.now()
            }
        }
    }
    func reset(): Unit {
        if (idleTimeout > Duration.Zero) {
            pooledTime_ = Some(MonoTime.now())
        }
    }
    func isIdleTimeout(): Bool {
        idleTimeout > Duration.Zero && match(pooledTime_) {
            case Some(t) => MonoTime.now() - t >= idleTimeout
            case None => true
        }
    }
}