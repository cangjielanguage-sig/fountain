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


/** 纠错分块组：count 个块，每块 total 个码字、其中 data 个数据码字。 */
class QrBlockGroup {
    let count: Int64
    let total: Int64
    let data: Int64

    init(count!: Int64, total!: Int64, data!: Int64) {
        this.count = count
        this.total = total
        this.data = data
    }
}

class QrMicroLevel {
    let ecc: ?QrEccLevel
    let groups: Array<QrBlockGroup>
    let dataBits: Int64
    let formatSymbol: Int64

    init(ecc!: ?QrEccLevel, groups!: Array<QrBlockGroup>, dataBits!: Int64, formatSymbol!: Int64) {
        this.ecc = ecc
        this.groups = groups
        this.dataBits = dataBits
        this.formatSymbol = formatSymbol
    }
}

class QrMicroSpec {
    let version: Int64
    let size: Int64
    let levels: Array<QrMicroLevel>

    init(version!: Int64, size!: Int64, levels!: Array<QrMicroLevel>) {
        this.version = version
        this.size = size
        this.levels = levels
    }
}

class QrRmqrSpec {
    let indicator: Int64
    let height: Int64
    let width: Int64
    let remainderBits: Int64
    let totalCodewords: Int64
    let dataBitsM: Int64
    let dataBitsH: Int64
    let groupsM: Array<QrBlockGroup>
    let groupsH: Array<QrBlockGroup>
    let ccNumeric: Int64
    let ccAlnum: Int64
    let ccByte: Int64
    let ccKanji: Int64

    init(
        indicator!: Int64, height!: Int64, width!: Int64, remainderBits!: Int64,
        totalCodewords!: Int64, dataBitsM!: Int64, dataBitsH!: Int64,
        groupsM!: Array<QrBlockGroup>, groupsH!: Array<QrBlockGroup>,
        ccNumeric!: Int64, ccAlnum!: Int64, ccByte!: Int64, ccKanji!: Int64
    ) {
        this.indicator = indicator
        this.height = height
        this.width = width
        this.remainderBits = remainderBits
        this.totalCodewords = totalCodewords
        this.dataBitsM = dataBitsM
        this.dataBitsH = dataBitsH
        this.groupsM = groupsM
        this.groupsH = groupsH
        this.ccNumeric = ccNumeric
        this.ccAlnum = ccAlnum
        this.ccByte = ccByte
        this.ccKanji = ccKanji
    }
}

/** Model 2 分块表：索引 [version-1][eccIndex]，eccIndex 顺序 L/M/Q/H。 */
let QR_MODEL2_ECC: Array<Array<Array<QrBlockGroup>>> = [
    [[QrBlockGroup(count: 1, total: 26, data: 19)], [QrBlockGroup(count: 1, total: 26, data: 16)], [QrBlockGroup(count: 1, total: 26, data: 13)], [QrBlockGroup(count: 1, total: 26, data: 9)]],
    [[QrBlockGroup(count: 1, total: 44, data: 34)], [QrBlockGroup(count: 1, total: 44, data: 28)], [QrBlockGroup(count: 1, total: 44, data: 22)], [QrBlockGroup(count: 1, total: 44, data: 16)]],
    [[QrBlockGroup(count: 1, total: 70, data: 55)], [QrBlockGroup(count: 1, total: 70, data: 44)], [QrBlockGroup(count: 2, total: 35, data: 17)], [QrBlockGroup(count: 2, total: 35, data: 13)]],
    [[QrBlockGroup(count: 1, total: 100, data: 80)], [QrBlockGroup(count: 2, total: 50, data: 32)], [QrBlockGroup(count: 2, total: 50, data: 24)], [QrBlockGroup(count: 4, total: 25, data: 9)]],
    [[QrBlockGroup(count: 1, total: 134, data: 108)], [QrBlockGroup(count: 2, total: 67, data: 43)], [QrBlockGroup(count: 2, total: 33, data: 15), QrBlockGroup(count: 2, total: 34, data: 16)], [QrBlockGroup(count: 2, total: 33, data: 11), QrBlockGroup(count: 2, total: 34, data: 12)]],
    [[QrBlockGroup(count: 2, total: 86, data: 68)], [QrBlockGroup(count: 4, total: 43, data: 27)], [QrBlockGroup(count: 4, total: 43, data: 19)], [QrBlockGroup(count: 4, total: 43, data: 15)]],
    [[QrBlockGroup(count: 2, total: 98, data: 78)], [QrBlockGroup(count: 4, total: 49, data: 31)], [QrBlockGroup(count: 2, total: 32, data: 14), QrBlockGroup(count: 4, total: 33, data: 15)], [QrBlockGroup(count: 4, total: 39, data: 13), QrBlockGroup(count: 1, total: 40, data: 14)]],
    [[QrBlockGroup(count: 2, total: 121, data: 97)], [QrBlockGroup(count: 2, total: 60, data: 38), QrBlockGroup(count: 2, total: 61, data: 39)], [QrBlockGroup(count: 4, total: 40, data: 18), QrBlockGroup(count: 2, total: 41, data: 19)], [QrBlockGroup(count: 4, total: 40, data: 14), QrBlockGroup(count: 2, total: 41, data: 15)]],
    [[QrBlockGroup(count: 2, total: 146, data: 116)], [QrBlockGroup(count: 3, total: 58, data: 36), QrBlockGroup(count: 2, total: 59, data: 37)], [QrBlockGroup(count: 4, total: 36, data: 16), QrBlockGroup(count: 4, total: 37, data: 17)], [QrBlockGroup(count: 4, total: 36, data: 12), QrBlockGroup(count: 4, total: 37, data: 13)]],
    [[QrBlockGroup(count: 2, total: 86, data: 68), QrBlockGroup(count: 2, total: 87, data: 69)], [QrBlockGroup(count: 4, total: 69, data: 43), QrBlockGroup(count: 1, total: 70, data: 44)], [QrBlockGroup(count: 6, total: 43, data: 19), QrBlockGroup(count: 2, total: 44, data: 20)], [QrBlockGroup(count: 6, total: 43, data: 15), QrBlockGroup(count: 2, total: 44, data: 16)]],
    [[QrBlockGroup(count: 4, total: 101, data: 81)], [QrBlockGroup(count: 1, total: 80, data: 50), QrBlockGroup(count: 4, total: 81, data: 51)], [QrBlockGroup(count: 4, total: 50, data: 22), QrBlockGroup(count: 4, total: 51, data: 23)], [QrBlockGroup(count: 3, total: 36, data: 12), QrBlockGroup(count: 8, total: 37, data: 13)]],
    [[QrBlockGroup(count: 2, total: 116, data: 92), QrBlockGroup(count: 2, total: 117, data: 93)], [QrBlockGroup(count: 6, total: 58, data: 36), QrBlockGroup(count: 2, total: 59, data: 37)], [QrBlockGroup(count: 4, total: 46, data: 20), QrBlockGroup(count: 6, total: 47, data: 21)], [QrBlockGroup(count: 7, total: 42, data: 14), QrBlockGroup(count: 4, total: 43, data: 15)]],
    [[QrBlockGroup(count: 4, total: 133, data: 107)], [QrBlockGroup(count: 8, total: 59, data: 37), QrBlockGroup(count: 1, total: 60, data: 38)], [QrBlockGroup(count: 8, total: 44, data: 20), QrBlockGroup(count: 4, total: 45, data: 21)], [QrBlockGroup(count: 12, total: 33, data: 11), QrBlockGroup(count: 4, total: 34, data: 12)]],
    [[QrBlockGroup(count: 3, total: 145, data: 115), QrBlockGroup(count: 1, total: 146, data: 116)], [QrBlockGroup(count: 4, total: 64, data: 40), QrBlockGroup(count: 5, total: 65, data: 41)], [QrBlockGroup(count: 11, total: 36, data: 16), QrBlockGroup(count: 5, total: 37, data: 17)], [QrBlockGroup(count: 11, total: 36, data: 12), QrBlockGroup(count: 5, total: 37, data: 13)]],
    [[QrBlockGroup(count: 5, total: 109, data: 87), QrBlockGroup(count: 1, total: 110, data: 88)], [QrBlockGroup(count: 5, total: 65, data: 41), QrBlockGroup(count: 5, total: 66, data: 42)], [QrBlockGroup(count: 5, total: 54, data: 24), QrBlockGroup(count: 7, total: 55, data: 25)], [QrBlockGroup(count: 11, total: 36, data: 12), QrBlockGroup(count: 7, total: 37, data: 13)]],
    [[QrBlockGroup(count: 5, total: 122, data: 98), QrBlockGroup(count: 1, total: 123, data: 99)], [QrBlockGroup(count: 7, total: 73, data: 45), QrBlockGroup(count: 3, total: 74, data: 46)], [QrBlockGroup(count: 15, total: 43, data: 19), QrBlockGroup(count: 2, total: 44, data: 20)], [QrBlockGroup(count: 3, total: 45, data: 15), QrBlockGroup(count: 13, total: 46, data: 16)]],
    [[QrBlockGroup(count: 1, total: 135, data: 107), QrBlockGroup(count: 5, total: 136, data: 108)], [QrBlockGroup(count: 10, total: 74, data: 46), QrBlockGroup(count: 1, total: 75, data: 47)], [QrBlockGroup(count: 1, total: 50, data: 22), QrBlockGroup(count: 15, total: 51, data: 23)], [QrBlockGroup(count: 2, total: 42, data: 14), QrBlockGroup(count: 17, total: 43, data: 15)]],
    [[QrBlockGroup(count: 5, total: 150, data: 120), QrBlockGroup(count: 1, total: 151, data: 121)], [QrBlockGroup(count: 9, total: 69, data: 43), QrBlockGroup(count: 4, total: 70, data: 44)], [QrBlockGroup(count: 17, total: 50, data: 22), QrBlockGroup(count: 1, total: 51, data: 23)], [QrBlockGroup(count: 2, total: 42, data: 14), QrBlockGroup(count: 19, total: 43, data: 15)]],
    [[QrBlockGroup(count: 3, total: 141, data: 113), QrBlockGroup(count: 4, total: 142, data: 114)], [QrBlockGroup(count: 3, total: 70, data: 44), QrBlockGroup(count: 11, total: 71, data: 45)], [QrBlockGroup(count: 17, total: 47, data: 21), QrBlockGroup(count: 4, total: 48, data: 22)], [QrBlockGroup(count: 9, total: 39, data: 13), QrBlockGroup(count: 16, total: 40, data: 14)]],
    [[QrBlockGroup(count: 3, total: 135, data: 107), QrBlockGroup(count: 5, total: 136, data: 108)], [QrBlockGroup(count: 3, total: 67, data: 41), QrBlockGroup(count: 13, total: 68, data: 42)], [QrBlockGroup(count: 15, total: 54, data: 24), QrBlockGroup(count: 5, total: 55, data: 25)], [QrBlockGroup(count: 15, total: 43, data: 15), QrBlockGroup(count: 10, total: 44, data: 16)]],
    [[QrBlockGroup(count: 4, total: 144, data: 116), QrBlockGroup(count: 4, total: 145, data: 117)], [QrBlockGroup(count: 17, total: 68, data: 42)], [QrBlockGroup(count: 17, total: 50, data: 22), QrBlockGroup(count: 6, total: 51, data: 23)], [QrBlockGroup(count: 19, total: 46, data: 16), QrBlockGroup(count: 6, total: 47, data: 17)]],
    [[QrBlockGroup(count: 2, total: 139, data: 111), QrBlockGroup(count: 7, total: 140, data: 112)], [QrBlockGroup(count: 17, total: 74, data: 46)], [QrBlockGroup(count: 7, total: 54, data: 24), QrBlockGroup(count: 16, total: 55, data: 25)], [QrBlockGroup(count: 34, total: 37, data: 13)]],
    [[QrBlockGroup(count: 4, total: 151, data: 121), QrBlockGroup(count: 5, total: 152, data: 122)], [QrBlockGroup(count: 4, total: 75, data: 47), QrBlockGroup(count: 14, total: 76, data: 48)], [QrBlockGroup(count: 11, total: 54, data: 24), QrBlockGroup(count: 14, total: 55, data: 25)], [QrBlockGroup(count: 16, total: 45, data: 15), QrBlockGroup(count: 14, total: 46, data: 16)]],
    [[QrBlockGroup(count: 6, total: 147, data: 117), QrBlockGroup(count: 4, total: 148, data: 118)], [QrBlockGroup(count: 6, total: 73, data: 45), QrBlockGroup(count: 14, total: 74, data: 46)], [QrBlockGroup(count: 11, total: 54, data: 24), QrBlockGroup(count: 16, total: 55, data: 25)], [QrBlockGroup(count: 30, total: 46, data: 16), QrBlockGroup(count: 2, total: 47, data: 17)]],
    [[QrBlockGroup(count: 8, total: 132, data: 106), QrBlockGroup(count: 4, total: 133, data: 107)], [QrBlockGroup(count: 8, total: 75, data: 47), QrBlockGroup(count: 13, total: 76, data: 48)], [QrBlockGroup(count: 7, total: 54, data: 24), QrBlockGroup(count: 22, total: 55, data: 25)], [QrBlockGroup(count: 22, total: 45, data: 15), QrBlockGroup(count: 13, total: 46, data: 16)]],
    [[QrBlockGroup(count: 10, total: 142, data: 114), QrBlockGroup(count: 2, total: 143, data: 115)], [QrBlockGroup(count: 19, total: 74, data: 46), QrBlockGroup(count: 4, total: 75, data: 47)], [QrBlockGroup(count: 28, total: 50, data: 22), QrBlockGroup(count: 6, total: 51, data: 23)], [QrBlockGroup(count: 33, total: 46, data: 16), QrBlockGroup(count: 4, total: 47, data: 17)]],
    [[QrBlockGroup(count: 8, total: 152, data: 122), QrBlockGroup(count: 4, total: 153, data: 123)], [QrBlockGroup(count: 22, total: 73, data: 45), QrBlockGroup(count: 3, total: 74, data: 46)], [QrBlockGroup(count: 8, total: 53, data: 23), QrBlockGroup(count: 26, total: 54, data: 24)], [QrBlockGroup(count: 12, total: 45, data: 15), QrBlockGroup(count: 28, total: 46, data: 16)]],
    [[QrBlockGroup(count: 3, total: 147, data: 117), QrBlockGroup(count: 10, total: 148, data: 118)], [QrBlockGroup(count: 3, total: 73, data: 45), QrBlockGroup(count: 23, total: 74, data: 46)], [QrBlockGroup(count: 4, total: 54, data: 24), QrBlockGroup(count: 31, total: 55, data: 25)], [QrBlockGroup(count: 11, total: 45, data: 15), QrBlockGroup(count: 31, total: 46, data: 16)]],
    [[QrBlockGroup(count: 7, total: 146, data: 116), QrBlockGroup(count: 7, total: 147, data: 117)], [QrBlockGroup(count: 21, total: 73, data: 45), QrBlockGroup(count: 7, total: 74, data: 46)], [QrBlockGroup(count: 1, total: 53, data: 23), QrBlockGroup(count: 37, total: 54, data: 24)], [QrBlockGroup(count: 19, total: 45, data: 15), QrBlockGroup(count: 26, total: 46, data: 16)]],
    [[QrBlockGroup(count: 5, total: 145, data: 115), QrBlockGroup(count: 10, total: 146, data: 116)], [QrBlockGroup(count: 19, total: 75, data: 47), QrBlockGroup(count: 10, total: 76, data: 48)], [QrBlockGroup(count: 15, total: 54, data: 24), QrBlockGroup(count: 25, total: 55, data: 25)], [QrBlockGroup(count: 23, total: 45, data: 15), QrBlockGroup(count: 25, total: 46, data: 16)]],
    [[QrBlockGroup(count: 13, total: 145, data: 115), QrBlockGroup(count: 3, total: 146, data: 116)], [QrBlockGroup(count: 2, total: 74, data: 46), QrBlockGroup(count: 29, total: 75, data: 47)], [QrBlockGroup(count: 42, total: 54, data: 24), QrBlockGroup(count: 1, total: 55, data: 25)], [QrBlockGroup(count: 23, total: 45, data: 15), QrBlockGroup(count: 28, total: 46, data: 16)]],
    [[QrBlockGroup(count: 17, total: 145, data: 115)], [QrBlockGroup(count: 10, total: 74, data: 46), QrBlockGroup(count: 23, total: 75, data: 47)], [QrBlockGroup(count: 10, total: 54, data: 24), QrBlockGroup(count: 35, total: 55, data: 25)], [QrBlockGroup(count: 19, total: 45, data: 15), QrBlockGroup(count: 35, total: 46, data: 16)]],
    [[QrBlockGroup(count: 17, total: 145, data: 115), QrBlockGroup(count: 1, total: 146, data: 116)], [QrBlockGroup(count: 14, total: 74, data: 46), QrBlockGroup(count: 21, total: 75, data: 47)], [QrBlockGroup(count: 29, total: 54, data: 24), QrBlockGroup(count: 19, total: 55, data: 25)], [QrBlockGroup(count: 11, total: 45, data: 15), QrBlockGroup(count: 46, total: 46, data: 16)]],
    [[QrBlockGroup(count: 13, total: 145, data: 115), QrBlockGroup(count: 6, total: 146, data: 116)], [QrBlockGroup(count: 14, total: 74, data: 46), QrBlockGroup(count: 23, total: 75, data: 47)], [QrBlockGroup(count: 44, total: 54, data: 24), QrBlockGroup(count: 7, total: 55, data: 25)], [QrBlockGroup(count: 59, total: 46, data: 16), QrBlockGroup(count: 1, total: 47, data: 17)]],
    [[QrBlockGroup(count: 12, total: 151, data: 121), QrBlockGroup(count: 7, total: 152, data: 122)], [QrBlockGroup(count: 12, total: 75, data: 47), QrBlockGroup(count: 26, total: 76, data: 48)], [QrBlockGroup(count: 39, total: 54, data: 24), QrBlockGroup(count: 14, total: 55, data: 25)], [QrBlockGroup(count: 22, total: 45, data: 15), QrBlockGroup(count: 41, total: 46, data: 16)]],
    [[QrBlockGroup(count: 6, total: 151, data: 121), QrBlockGroup(count: 14, total: 152, data: 122)], [QrBlockGroup(count: 6, total: 75, data: 47), QrBlockGroup(count: 34, total: 76, data: 48)], [QrBlockGroup(count: 46, total: 54, data: 24), QrBlockGroup(count: 10, total: 55, data: 25)], [QrBlockGroup(count: 2, total: 45, data: 15), QrBlockGroup(count: 64, total: 46, data: 16)]],
    [[QrBlockGroup(count: 17, total: 152, data: 122), QrBlockGroup(count: 4, total: 153, data: 123)], [QrBlockGroup(count: 29, total: 74, data: 46), QrBlockGroup(count: 14, total: 75, data: 47)], [QrBlockGroup(count: 49, total: 54, data: 24), QrBlockGroup(count: 10, total: 55, data: 25)], [QrBlockGroup(count: 24, total: 45, data: 15), QrBlockGroup(count: 46, total: 46, data: 16)]],
    [[QrBlockGroup(count: 4, total: 152, data: 122), QrBlockGroup(count: 18, total: 153, data: 123)], [QrBlockGroup(count: 13, total: 74, data: 46), QrBlockGroup(count: 32, total: 75, data: 47)], [QrBlockGroup(count: 48, total: 54, data: 24), QrBlockGroup(count: 14, total: 55, data: 25)], [QrBlockGroup(count: 42, total: 45, data: 15), QrBlockGroup(count: 32, total: 46, data: 16)]],
    [[QrBlockGroup(count: 20, total: 147, data: 117), QrBlockGroup(count: 4, total: 148, data: 118)], [QrBlockGroup(count: 40, total: 75, data: 47), QrBlockGroup(count: 7, total: 76, data: 48)], [QrBlockGroup(count: 43, total: 54, data: 24), QrBlockGroup(count: 22, total: 55, data: 25)], [QrBlockGroup(count: 10, total: 45, data: 15), QrBlockGroup(count: 67, total: 46, data: 16)]],
    [[QrBlockGroup(count: 19, total: 148, data: 118), QrBlockGroup(count: 6, total: 149, data: 119)], [QrBlockGroup(count: 18, total: 75, data: 47), QrBlockGroup(count: 31, total: 76, data: 48)], [QrBlockGroup(count: 34, total: 54, data: 24), QrBlockGroup(count: 34, total: 55, data: 25)], [QrBlockGroup(count: 20, total: 45, data: 15), QrBlockGroup(count: 61, total: 46, data: 16)]],
]

/** Model 2 对齐图案中心坐标（版本 1..40）。 */
let QR_MODEL2_ALIGN: Array<Array<Int64>> = [
    [],
    [6, 18],
    [6, 22],
    [6, 26],
    [6, 30],
    [6, 34],
    [6, 22, 38],
    [6, 24, 42],
    [6, 26, 46],
    [6, 28, 50],
    [6, 30, 54],
    [6, 32, 58],
    [6, 34, 62],
    [6, 26, 46, 66],
    [6, 26, 48, 70],
    [6, 26, 50, 74],
    [6, 30, 54, 78],
    [6, 30, 56, 82],
    [6, 30, 58, 86],
    [6, 34, 62, 90],
    [6, 28, 50, 72, 94],
    [6, 26, 50, 74, 98],
    [6, 30, 54, 78, 102],
    [6, 28, 54, 80, 106],
    [6, 32, 58, 84, 110],
    [6, 30, 58, 86, 114],
    [6, 34, 62, 90, 118],
    [6, 26, 50, 74, 98, 122],
    [6, 30, 54, 78, 102, 126],
    [6, 26, 52, 78, 104, 130],
    [6, 30, 56, 82, 108, 134],
    [6, 34, 60, 86, 112, 138],
    [6, 30, 58, 86, 114, 142],
    [6, 34, 62, 90, 118, 146],
    [6, 30, 54, 78, 102, 126, 150],
    [6, 24, 50, 76, 102, 128, 154],
    [6, 28, 54, 80, 106, 132, 158],
    [6, 32, 58, 84, 110, 136, 162],
    [6, 26, 54, 82, 110, 138, 166],
    [6, 30, 58, 86, 114, 142, 170],
]

/** Model 2 各版本余数位数（版本 1..40）。 */
let QR_MODEL2_REMAINDER: Array<Int64> = [0, 7, 7, 7, 7, 7, 0, 0, 0, 0, 0, 0, 0, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 3, 3, 3, 3, 3, 3, 3, 0, 0, 0, 0, 0, 0]

/** Micro QR 各版本参数（M1..M4）。 */
let QR_MICRO_SPECS: Array<QrMicroSpec> = [
    QrMicroSpec(version: 1, size: 11, levels: [QrMicroLevel(ecc: None, groups: [QrBlockGroup(count: 1, total: 5, data: 3)], dataBits: 20, formatSymbol: 0)]),
    QrMicroSpec(version: 2, size: 13, levels: [QrMicroLevel(ecc: Some(QrEccLevel.L), groups: [QrBlockGroup(count: 1, total: 10, data: 5)], dataBits: 40, formatSymbol: 1), QrMicroLevel(ecc: Some(QrEccLevel.M), groups: [QrBlockGroup(count: 1, total: 10, data: 4)], dataBits: 32, formatSymbol: 2)]),
    QrMicroSpec(version: 3, size: 15, levels: [QrMicroLevel(ecc: Some(QrEccLevel.L), groups: [QrBlockGroup(count: 1, total: 17, data: 11)], dataBits: 84, formatSymbol: 3), QrMicroLevel(ecc: Some(QrEccLevel.M), groups: [QrBlockGroup(count: 1, total: 17, data: 9)], dataBits: 68, formatSymbol: 4)]),
    QrMicroSpec(version: 4, size: 17, levels: [QrMicroLevel(ecc: Some(QrEccLevel.L), groups: [QrBlockGroup(count: 1, total: 24, data: 16)], dataBits: 128, formatSymbol: 5), QrMicroLevel(ecc: Some(QrEccLevel.M), groups: [QrBlockGroup(count: 1, total: 24, data: 14)], dataBits: 112, formatSymbol: 6), QrMicroLevel(ecc: Some(QrEccLevel.Q), groups: [QrBlockGroup(count: 1, total: 24, data: 10)], dataBits: 80, formatSymbol: 7)]),
]

/** rMQR 32 个版本参数（ISO/IEC 23941:2022）。 */
let QR_RMQR_SPECS: Array<QrRmqrSpec> = [
    QrRmqrSpec(indicator: 0, height: 7, width: 43, remainderBits: 0, totalCodewords: 13, dataBitsM: 48, dataBitsH: 24, groupsM: [QrBlockGroup(count: 1, total: 13, data: 6)], groupsH: [QrBlockGroup(count: 1, total: 13, data: 3)], ccNumeric: 4, ccAlnum: 3, ccByte: 3, ccKanji: 2),
    QrRmqrSpec(indicator: 1, height: 7, width: 59, remainderBits: 3, totalCodewords: 21, dataBitsM: 96, dataBitsH: 56, groupsM: [QrBlockGroup(count: 1, total: 21, data: 12)], groupsH: [QrBlockGroup(count: 1, total: 21, data: 7)], ccNumeric: 5, ccAlnum: 5, ccByte: 4, ccKanji: 3),
    QrRmqrSpec(indicator: 2, height: 7, width: 77, remainderBits: 5, totalCodewords: 32, dataBitsM: 160, dataBitsH: 80, groupsM: [QrBlockGroup(count: 1, total: 32, data: 20)], groupsH: [QrBlockGroup(count: 1, total: 32, data: 10)], ccNumeric: 6, ccAlnum: 5, ccByte: 5, ccKanji: 4),
    QrRmqrSpec(indicator: 3, height: 7, width: 99, remainderBits: 6, totalCodewords: 44, dataBitsM: 224, dataBitsH: 112, groupsM: [QrBlockGroup(count: 1, total: 44, data: 28)], groupsH: [QrBlockGroup(count: 1, total: 44, data: 14)], ccNumeric: 7, ccAlnum: 6, ccByte: 5, ccKanji: 5),
    QrRmqrSpec(indicator: 4, height: 7, width: 139, remainderBits: 1, totalCodewords: 68, dataBitsM: 352, dataBitsH: 192, groupsM: [QrBlockGroup(count: 1, total: 68, data: 44)], groupsH: [QrBlockGroup(count: 2, total: 34, data: 12)], ccNumeric: 7, ccAlnum: 6, ccByte: 6, ccKanji: 5),
    QrRmqrSpec(indicator: 5, height: 9, width: 43, remainderBits: 2, totalCodewords: 21, dataBitsM: 96, dataBitsH: 56, groupsM: [QrBlockGroup(count: 1, total: 21, data: 12)], groupsH: [QrBlockGroup(count: 1, total: 21, data: 7)], ccNumeric: 5, ccAlnum: 5, ccByte: 4, ccKanji: 3),
    QrRmqrSpec(indicator: 6, height: 9, width: 59, remainderBits: 3, totalCodewords: 33, dataBitsM: 168, dataBitsH: 88, groupsM: [QrBlockGroup(count: 1, total: 33, data: 21)], groupsH: [QrBlockGroup(count: 1, total: 33, data: 11)], ccNumeric: 6, ccAlnum: 5, ccByte: 5, ccKanji: 4),
    QrRmqrSpec(indicator: 7, height: 9, width: 77, remainderBits: 1, totalCodewords: 49, dataBitsM: 248, dataBitsH: 136, groupsM: [QrBlockGroup(count: 1, total: 49, data: 31)], groupsH: [QrBlockGroup(count: 1, total: 24, data: 8), QrBlockGroup(count: 1, total: 25, data: 9)], ccNumeric: 7, ccAlnum: 6, ccByte: 5, ccKanji: 5),
    QrRmqrSpec(indicator: 8, height: 9, width: 99, remainderBits: 4, totalCodewords: 66, dataBitsM: 336, dataBitsH: 176, groupsM: [QrBlockGroup(count: 1, total: 66, data: 42)], groupsH: [QrBlockGroup(count: 2, total: 33, data: 11)], ccNumeric: 7, ccAlnum: 6, ccByte: 6, ccKanji: 5),
    QrRmqrSpec(indicator: 9, height: 9, width: 139, remainderBits: 5, totalCodewords: 99, dataBitsM: 504, dataBitsH: 264, groupsM: [QrBlockGroup(count: 1, total: 49, data: 31), QrBlockGroup(count: 1, total: 50, data: 32)], groupsH: [QrBlockGroup(count: 3, total: 33, data: 11)], ccNumeric: 8, ccAlnum: 7, ccByte: 6, ccKanji: 6),
    QrRmqrSpec(indicator: 10, height: 11, width: 27, remainderBits: 2, totalCodewords: 15, dataBitsM: 56, dataBitsH: 40, groupsM: [QrBlockGroup(count: 1, total: 15, data: 7)], groupsH: [QrBlockGroup(count: 1, total: 15, data: 5)], ccNumeric: 4, ccAlnum: 4, ccByte: 3, ccKanji: 2),
    QrRmqrSpec(indicator: 11, height: 11, width: 43, remainderBits: 1, totalCodewords: 31, dataBitsM: 152, dataBitsH: 88, groupsM: [QrBlockGroup(count: 1, total: 31, data: 19)], groupsH: [QrBlockGroup(count: 1, total: 31, data: 11)], ccNumeric: 6, ccAlnum: 5, ccByte: 5, ccKanji: 4),
    QrRmqrSpec(indicator: 12, height: 11, width: 59, remainderBits: 0, totalCodewords: 47, dataBitsM: 248, dataBitsH: 120, groupsM: [QrBlockGroup(count: 1, total: 47, data: 31)], groupsH: [QrBlockGroup(count: 1, total: 23, data: 7), QrBlockGroup(count: 1, total: 24, data: 8)], ccNumeric: 7, ccAlnum: 6, ccByte: 5, ccKanji: 5),
    QrRmqrSpec(indicator: 13, height: 11, width: 77, remainderBits: 2, totalCodewords: 67, dataBitsM: 344, dataBitsH: 184, groupsM: [QrBlockGroup(count: 1, total: 67, data: 43)], groupsH: [QrBlockGroup(count: 1, total: 33, data: 11), QrBlockGroup(count: 1, total: 34, data: 12)], ccNumeric: 7, ccAlnum: 6, ccByte: 6, ccKanji: 5),
    QrRmqrSpec(indicator: 14, height: 11, width: 99, remainderBits: 7, totalCodewords: 89, dataBitsM: 456, dataBitsH: 232, groupsM: [QrBlockGroup(count: 1, total: 44, data: 28), QrBlockGroup(count: 1, total: 45, data: 29)], groupsH: [QrBlockGroup(count: 1, total: 44, data: 14), QrBlockGroup(count: 1, total: 45, data: 15)], ccNumeric: 8, ccAlnum: 7, ccByte: 6, ccKanji: 6),
    QrRmqrSpec(indicator: 15, height: 11, width: 139, remainderBits: 6, totalCodewords: 132, dataBitsM: 672, dataBitsH: 336, groupsM: [QrBlockGroup(count: 2, total: 66, data: 42)], groupsH: [QrBlockGroup(count: 3, total: 44, data: 14)], ccNumeric: 8, ccAlnum: 7, ccByte: 7, ccKanji: 6),
    QrRmqrSpec(indicator: 16, height: 13, width: 27, remainderBits: 4, totalCodewords: 21, dataBitsM: 96, dataBitsH: 56, groupsM: [QrBlockGroup(count: 1, total: 21, data: 12)], groupsH: [QrBlockGroup(count: 1, total: 21, data: 7)], ccNumeric: 5, ccAlnum: 5, ccByte: 4, ccKanji: 3),
    QrRmqrSpec(indicator: 17, height: 13, width: 43, remainderBits: 1, totalCodewords: 41, dataBitsM: 216, dataBitsH: 104, groupsM: [QrBlockGroup(count: 1, total: 41, data: 27)], groupsH: [QrBlockGroup(count: 1, total: 41, data: 13)], ccNumeric: 6, ccAlnum: 6, ccByte: 5, ccKanji: 5),
    QrRmqrSpec(indicator: 18, height: 13, width: 59, remainderBits: 6, totalCodewords: 60, dataBitsM: 304, dataBitsH: 160, groupsM: [QrBlockGroup(count: 1, total: 60, data: 38)], groupsH: [QrBlockGroup(count: 2, total: 30, data: 10)], ccNumeric: 7, ccAlnum: 6, ccByte: 6, ccKanji: 5),
    QrRmqrSpec(indicator: 19, height: 13, width: 77, remainderBits: 4, totalCodewords: 85, dataBitsM: 424, dataBitsH: 232, groupsM: [QrBlockGroup(count: 1, total: 42, data: 26), QrBlockGroup(count: 1, total: 43, data: 27)], groupsH: [QrBlockGroup(count: 1, total: 42, data: 14), QrBlockGroup(count: 1, total: 43, data: 15)], ccNumeric: 7, ccAlnum: 7, ccByte: 6, ccKanji: 6),
    QrRmqrSpec(indicator: 20, height: 13, width: 99, remainderBits: 3, totalCodewords: 113, dataBitsM: 584, dataBitsH: 280, groupsM: [QrBlockGroup(count: 1, total: 56, data: 36), QrBlockGroup(count: 1, total: 57, data: 37)], groupsH: [QrBlockGroup(count: 1, total: 37, data: 11), QrBlockGroup(count: 2, total: 38, data: 12)], ccNumeric: 8, ccAlnum: 7, ccByte: 7, ccKanji: 6),
    QrRmqrSpec(indicator: 21, height: 13, width: 139, remainderBits: 0, totalCodewords: 166, dataBitsM: 848, dataBitsH: 432, groupsM: [QrBlockGroup(count: 2, total: 55, data: 35), QrBlockGroup(count: 1, total: 56, data: 36)], groupsH: [QrBlockGroup(count: 2, total: 41, data: 13), QrBlockGroup(count: 2, total: 42, data: 14)], ccNumeric: 8, ccAlnum: 8, ccByte: 7, ccKanji: 7),
    QrRmqrSpec(indicator: 22, height: 15, width: 43, remainderBits: 1, totalCodewords: 51, dataBitsM: 264, dataBitsH: 120, groupsM: [QrBlockGroup(count: 1, total: 51, data: 33)], groupsH: [QrBlockGroup(count: 1, total: 25, data: 7), QrBlockGroup(count: 1, total: 26, data: 8)], ccNumeric: 7, ccAlnum: 6, ccByte: 6, ccKanji: 5),
    QrRmqrSpec(indicator: 23, height: 15, width: 59, remainderBits: 4, totalCodewords: 74, dataBitsM: 384, dataBitsH: 208, groupsM: [QrBlockGroup(count: 1, total: 74, data: 48)], groupsH: [QrBlockGroup(count: 2, total: 37, data: 13)], ccNumeric: 7, ccAlnum: 7, ccByte: 6, ccKanji: 5),
    QrRmqrSpec(indicator: 24, height: 15, width: 77, remainderBits: 6, totalCodewords: 103, dataBitsM: 536, dataBitsH: 248, groupsM: [QrBlockGroup(count: 1, total: 51, data: 33), QrBlockGroup(count: 1, total: 52, data: 34)], groupsH: [QrBlockGroup(count: 2, total: 34, data: 10), QrBlockGroup(count: 1, total: 35, data: 11)], ccNumeric: 8, ccAlnum: 7, ccByte: 7, ccKanji: 6),
    QrRmqrSpec(indicator: 25, height: 15, width: 99, remainderBits: 7, totalCodewords: 136, dataBitsM: 704, dataBitsH: 384, groupsM: [QrBlockGroup(count: 2, total: 68, data: 44)], groupsH: [QrBlockGroup(count: 4, total: 34, data: 12)], ccNumeric: 8, ccAlnum: 7, ccByte: 7, ccKanji: 6),
    QrRmqrSpec(indicator: 26, height: 15, width: 139, remainderBits: 2, totalCodewords: 199, dataBitsM: 1016, dataBitsH: 552, groupsM: [QrBlockGroup(count: 2, total: 66, data: 42), QrBlockGroup(count: 1, total: 67, data: 43)], groupsH: [QrBlockGroup(count: 1, total: 39, data: 13), QrBlockGroup(count: 4, total: 40, data: 14)], ccNumeric: 9, ccAlnum: 8, ccByte: 7, ccKanji: 7),
    QrRmqrSpec(indicator: 27, height: 17, width: 43, remainderBits: 1, totalCodewords: 61, dataBitsM: 312, dataBitsH: 168, groupsM: [QrBlockGroup(count: 1, total: 61, data: 39)], groupsH: [QrBlockGroup(count: 1, total: 30, data: 10), QrBlockGroup(count: 1, total: 31, data: 11)], ccNumeric: 7, ccAlnum: 6, ccByte: 6, ccKanji: 5),
    QrRmqrSpec(indicator: 28, height: 17, width: 59, remainderBits: 2, totalCodewords: 88, dataBitsM: 448, dataBitsH: 224, groupsM: [QrBlockGroup(count: 2, total: 44, data: 28)], groupsH: [QrBlockGroup(count: 2, total: 44, data: 14)], ccNumeric: 8, ccAlnum: 7, ccByte: 6, ccKanji: 6),
    QrRmqrSpec(indicator: 29, height: 17, width: 77, remainderBits: 0, totalCodewords: 122, dataBitsM: 624, dataBitsH: 304, groupsM: [QrBlockGroup(count: 2, total: 61, data: 39)], groupsH: [QrBlockGroup(count: 1, total: 40, data: 12), QrBlockGroup(count: 2, total: 41, data: 13)], ccNumeric: 8, ccAlnum: 7, ccByte: 7, ccKanji: 6),
    QrRmqrSpec(indicator: 30, height: 17, width: 99, remainderBits: 3, totalCodewords: 160, dataBitsM: 800, dataBitsH: 448, groupsM: [QrBlockGroup(count: 2, total: 53, data: 33), QrBlockGroup(count: 1, total: 54, data: 34)], groupsH: [QrBlockGroup(count: 4, total: 40, data: 14)], ccNumeric: 8, ccAlnum: 8, ccByte: 7, ccKanji: 6),
    QrRmqrSpec(indicator: 31, height: 17, width: 139, remainderBits: 4, totalCodewords: 232, dataBitsM: 1216, dataBitsH: 608, groupsM: [QrBlockGroup(count: 4, total: 58, data: 38)], groupsH: [QrBlockGroup(count: 2, total: 38, data: 12), QrBlockGroup(count: 4, total: 39, data: 13)], ccNumeric: 9, ccAlnum: 8, ccByte: 8, ccKanji: 7),
]

/** rMQR 对齐图案列坐标（按宽度）。 */
func qrRmqrAlignColumns(width: Int64): Array<Int64> {
    match (width) {
        case 43 => [21]
        case 59 => [19, 39]
        case 77 => [25, 51]
        case 99 => [23, 49, 75]
        case 139 => [27, 55, 83, 111]
        case _ => []
    }
}

func qrEccIndex(ecc: QrEccLevel): Int64 {
    match (ecc) {
        case QrEccLevel.L => 0
        case QrEccLevel.M => 1
        case QrEccLevel.Q => 2
        case QrEccLevel.H => 3
    }
}

func qrModel2Ecc(version: Int64, ecc: QrEccLevel): Array<QrBlockGroup> {
    QR_MODEL2_ECC[version - 1][qrEccIndex(ecc)]
}

func qrModel2Align(version: Int64): Array<Int64> {
    QR_MODEL2_ALIGN[version - 1]
}

func qrModel2Remainder(version: Int64): Int64 {
    QR_MODEL2_REMAINDER[version - 1]
}

func qrModel2CapacityBits(version: Int64, ecc: QrEccLevel): Int64 {
    var bits = 0
    for (group in qrModel2Ecc(version, ecc)) {
        bits += group.count * group.data * 8
    }
    bits
}

func qrMicroSpec(version: Int64): QrMicroSpec {
    QR_MICRO_SPECS[version - 1]
}

func qrMicroLevel(version: Int64, ecc: ?QrEccLevel): ?QrMicroLevel {
    for (level in qrMicroSpec(version).levels) {
        if (level.ecc == ecc) {
            return Some(level)
        }
    }
    None
}

func qrRmqrFind(height: Int64, width: Int64): ?QrRmqrSpec {
    for (spec in QR_RMQR_SPECS) {
        if (spec.height == height && spec.width == width) {
            return Some(spec)
        }
    }
    None
}
