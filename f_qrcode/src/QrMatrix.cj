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
package fountain::f_qrcode

public class QrMatrix {
    private let w: Int64
    private let h: Int64
    private let cells: Array<Bool>

    public init(width: Int64, height: Int64) {
        if (width <= 0 || height <= 0 || width > 177 || height > 177) {
            throw QrException("矩阵尺寸必须在 1..177：${width}x${height}", kind: QrErrorKind.InvalidArgument)
        }
        this.w = width
        this.h = height
        this.cells = Array<Bool>(width * height, repeat: false)
    }

    public func width(): Int64 {
        this.w
    }

    public func height(): Int64 {
        this.h
    }

    public func get(x: Int64, y: Int64): Bool {
        this.check(x, y)
        this.cells[y * this.w + x]
    }

    public func set(x: Int64, y: Int64, dark: Bool): Unit {
        this.check(x, y)
        this.cells[y * this.w + x] = dark
    }

    public func withQuietZone(modules: Int64): QrMatrix {
        if (modules < 0) {
            throw QrException("静区不能为负：${modules}", kind: QrErrorKind.InvalidArgument)
        }
        let result = QrMatrix(this.w + modules * 2, this.h + modules * 2)
        for (y in 0..this.h) {
            for (x in 0..this.w) {
                if (this.cells[y * this.w + x]) {
                    result.set(x + modules, y + modules, true)
                }
            }
        }
        result
    }

    public func toLines(): Array<String> {
        let lines = Array<String>(this.h, repeat: "")
        for (y in 0..this.h) {
            var line = ""
            for (x in 0..this.w) {
                if (this.cells[y * this.w + x]) {
                    line += "#"
                } else {
                    line += "."
                }
            }
            lines[y] = line
        }
        lines
    }

    private func check(x: Int64, y: Int64): Unit {
        if (x < 0 || x >= this.w || y < 0 || y >= this.h) {
            throw QrException("矩阵坐标越界：(${x}, ${y})", kind: QrErrorKind.InvalidArgument)
        }
    }
}
