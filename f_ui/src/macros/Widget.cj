/*
Copyright (c) 2027 WuJingrun（吴京润）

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
macro package fountain::f_ui.macros

internal import std.ast.*

/** `@Widget` 语法糖：为省略返回类型的函数声明补 `: Widget` 并在单表达式函数体前插入 `return`。 */
public macro Widget(input: Tokens): Tokens {
    expandWidget(input)
}

func expandWidget(input: Tokens): Tokens {
    let n = input.size
    let toks = ArrayList<Token>()
    for (i in 0..n) { toks.add(input[i]) }
    var parenDepth: Int64 = 0
    var bracketDepth: Int64 = 0
    var sawParen = false
    var returnTypeColon = false
    var braceIdx: Int64 = -1
    for (i in 0..n) {
        let k = toks[i].kind
        if (k == TokenKind.LPAREN) { parenDepth += 1; sawParen = true }
        else if (k == TokenKind.RPAREN && parenDepth > 0) { parenDepth -= 1 }
        else if (k == TokenKind.LSQUARE) { bracketDepth += 1 }
        else if (k == TokenKind.RSQUARE && bracketDepth > 0) { bracketDepth -= 1 }
        else if (k == TokenKind.COLON && parenDepth == 0 && bracketDepth == 0 && sawParen) {
            returnTypeColon = true
        } else if (k == TokenKind.LCURL && parenDepth == 0 && bracketDepth == 0) {
            braceIdx = i
            break
        }
    }
    if (braceIdx < 0) {
        diagReport(ERROR, input, '@Widget 只能修饰带函数体的函数声明', '')
        return input
    }
    if (returnTypeColon) { return input }
    let head = input[0..braceIdx]
    let brace = input[braceIdx..(braceIdx + 1)]
    let rest = input[(braceIdx + 1)..n]
    let ret: Tokens = quote(: Widget )
    let retStmt: Tokens = quote(return )
    head + ret + brace + retStmt + rest
}
