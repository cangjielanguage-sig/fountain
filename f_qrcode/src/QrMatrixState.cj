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

/** 矩阵状态：值矩阵 + 功能模块标记。 */
class QrMatrixState {
    let matrix: QrMatrix
    let funcs: Array<Bool>

    init(width: Int64, height: Int64) {
        this.matrix = QrMatrix(width, height)
        this.funcs = Array<Bool>(width * height, repeat: false)
    }

    func setFunc(x: Int64, y: Int64, dark: Bool): Unit {
        this.matrix.set(x, y, dark)
        this.funcs[y * this.matrix.width() + x] = true
    }

    func markFunc(x: Int64, y: Int64): Unit {
        this.funcs[y * this.matrix.width() + x] = true
    }

    func isFunc(x: Int64, y: Int64): Bool {
        this.funcs[y * this.matrix.width() + x]
    }
}

func qrFinderValue(r: Int64, c: Int64): Bool {
    r >= 1 && r <= 7 && c >= 1 && c <= 7 &&
        (r == 1 || r == 7 || c == 1 || c == 7 || (r >= 3 && r <= 5 && c >= 3 && c <= 5))
}

/** 8×8 定位图案 + 分隔符：按 9×9 模板（带 1 圈白边）的偏移裁切 8×8 区域。 */
func qrPutFinder8(
    state: QrMatrixState,
    originX: Int64,
    originY: Int64,
    rowOffset: Int64,
    colOffset: Int64
): Unit {
    for (rr in 0..8) {
        for (cc in 0..8) {
            state.setFunc(originX + cc, originY + rr, qrFinderValue(rowOffset + rr, colOffset + cc))
        }
    }
}

func qrCopyMatrix(matrix: QrMatrix): QrMatrix {
    let copy = QrMatrix(matrix.width(), matrix.height())
    for (y in 0..matrix.height()) {
        for (x in 0..matrix.width()) {
            if (matrix.get(x, y)) {
                copy.set(x, y, true)
            }
        }
    }
    copy
}

func qrAbsF(value: Float64): Float64 {
    if (value < 0.0) {
        -value
    } else {
        value
    }
}
