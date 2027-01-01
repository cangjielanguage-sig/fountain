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
package fountain::f_gui_showcase_app

import fountain::f_gui_showcase.{ShowcaseModel, buildShowcase}
import fountain::f_view.*
import fountain::f_view_core.session.{SessionOptions, ViewSession}

@When[os == "Windows"]
func showcaseFontPath(): String {
    "C:/Windows/Fonts/simhei.ttf"
}

@When[os != "Windows"]
func showcaseFontPath(): String {
    "/mnt/c/Windows/Fonts/simhei.ttf"
}

main(): Int64 {
    let width: Int64 = 1040
    let height: Int64 = 760
    let driver = createPlatformDriver(options: NativeOptions(title: "Fountain GUI 控件总览", widthPx: width,
        heightPx: height, fontFiles: [FontFile(family: "Sans", path: showcaseFontPath())]))
    let model = ShowcaseModel()
    let session = ViewSession({ => buildShowcase(model, Float64(width), Float64(height)) }, driver,
        options: SessionOptions(fontFamily: Some("Sans")))
    let _ = session.run()
    session.dispose()
    0
}
