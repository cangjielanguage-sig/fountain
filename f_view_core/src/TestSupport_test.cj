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
package fountain::f_view_core

import fountain::f_ui.layout.*
import fountain::f_ui.runtime.{SemanticsNode, UiApp}

func expectViewError(action: () -> Unit, kind: String): Unit {
    var caught = false
    try {
        action()
    } catch (e: UiException) {
        caught = true
        if (e.kind.toString() != kind) {
            @Assert(false)
        }
    }
    @Assert(caught)
}

func findButtonSemantics(app: UiApp, label: String): SemanticsNode {
    for (s in app.semantics()) {
        if (s.role == "button" && s.label == label) {
            return s
        }
    }
    throw UiException(InvalidArgument, "按钮语义未找到：${label}")
}

func buttonCenter(s: SemanticsNode): (Float64, Float64) {
    (s.bounds.x + s.bounds.width / 2.0, s.bounds.y + s.bounds.height / 2.0)
}

func nearView(a: Float64, b: Float64): Bool {
    let d = a - b
    (if (d < 0.0) { -d } else { d }) < 1e-4
}
