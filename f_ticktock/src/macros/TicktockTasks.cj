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
macro package fountain::f_ticktock.macros

import std.ast.*
import fountain::f_macros.*
import fountain::f_ticktock.exception.*

public import fountain::f_aspect.macros.Pointcut
public import fountain::f_bean.macros.Bean

public macro TicktockTasks(input: Tokens): Tokens {
    input |> parseDecl |> expand
}
public macro WeavedTicktockTasks(input: Tokens): Tokens {
    quote(
        @Pointcut
        @TicktockTasks
        $input
    )
}

private func expand(decl: Decl): Tokens {
    quote(
        @Bean
        $decl
        $(doExpand(decl))
    )
}
private func doExpand(decl: Decl): Tokens {
    if (let d: ClassDecl <- unwrapIfAnnotated(decl)) {
        expand(d)
    } else {
        diagReport(ERROR, decl.toTokens(), 'only class decl is allowed', '')
        throw TicktockException('only class decl is allowed')
    }
}

private func expand(decl: ClassDecl): Tokens {
    let name = decl.identifier
    var map = quote(
        let map = HashMap<String, () -> Unit>()
    ) + `nl`
    for(m in decl.body.decls){
        let member = unwrapIfAnnotated(m)
        if(isPublic(member) && !isStatic(member)){
            if(let f: FuncDecl <- member && f.funcParams.isEmpty()){
                map += quote(
                    map[$(f.identifier.value)] = {=> 
                        lookup<$name>().$(f.identifier)()
                        return ()
                    }
                ) + `nl`
            }
        }
    }
    // 任务名 = "类名#方法名"：时间轮按 name 登记，同名会被后登记的覆盖。
    let taskNamePrefix = Token(TokenKind.STRING_LITERAL, "${name.value}#")
    quote(
        private let _ = {=>
            $map
            for ((t, n) in TicktockTaskAnnotation.extract<$name>()) {
                TicktockTaskAnnotation.register($taskNamePrefix + n, t, map[n])
            }
        }()
    )
}