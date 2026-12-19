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


class QrGoldenCase {
    let family: String
    let versionNum: Int64
    let height: Int64
    let width: Int64
    let ecc: String
    let mode: String
    let content: String
    let expectedMask: Int64
    let expectedFingerprint: Int64
    let maskForced: Bool

    init(
        family!: String, versionNum!: Int64, height!: Int64, width!: Int64,
        ecc!: String, mode!: String, content!: String,
        expectedMask!: Int64, expectedFingerprint!: Int64, maskForced!: Bool = false
    ) {
        this.family = family
        this.versionNum = versionNum
        this.height = height
        this.width = width
        this.ecc = ecc
        this.mode = mode
        this.content = content
        this.expectedMask = expectedMask
        this.expectedFingerprint = expectedFingerprint
        this.maskForced = maskForced
    }
}

func qrFingerprint(lines: Array<String>): Int64 {
    var text = ""
    for (i in 0..lines.size) {
        if (i > 0) {
            text += "\n"
        }
        text += lines[i]
    }
    var hash: Int64 = 0x811C9DC5
    for (b in text.toArray()) {
        hash = (hash ^ Int64(b)) & 0xFFFFFFFF
        hash = (hash * 0x01000193) & 0xFFFFFFFF
    }
    hash
}

let QR_GOLDEN_CASES: Array<QrGoldenCase> = [
    QrGoldenCase(family: "qr", versionNum: 1, height: 0, width: 0, ecc: "L", mode: "", content: "100010", expectedMask: 0, expectedFingerprint: 1895668649),
    QrGoldenCase(family: "qr", versionNum: 1, height: 0, width: 0, ecc: "M", mode: "", content: "100011", expectedMask: 4, expectedFingerprint: 986335263),
    QrGoldenCase(family: "qr", versionNum: 1, height: 0, width: 0, ecc: "Q", mode: "", content: "100012", expectedMask: 5, expectedFingerprint: 638911931),
    QrGoldenCase(family: "qr", versionNum: 1, height: 0, width: 0, ecc: "H", mode: "", content: "100013", expectedMask: 5, expectedFingerprint: 1490445189),
    QrGoldenCase(family: "qr", versionNum: 2, height: 0, width: 0, ecc: "L", mode: "", content: "100020", expectedMask: 1, expectedFingerprint: 1747835457),
    QrGoldenCase(family: "qr", versionNum: 2, height: 0, width: 0, ecc: "M", mode: "", content: "100021", expectedMask: 1, expectedFingerprint: 2547454529),
    QrGoldenCase(family: "qr", versionNum: 2, height: 0, width: 0, ecc: "Q", mode: "", content: "100022", expectedMask: 0, expectedFingerprint: 2000127361),
    QrGoldenCase(family: "qr", versionNum: 2, height: 0, width: 0, ecc: "H", mode: "", content: "100023", expectedMask: 0, expectedFingerprint: 1707989471),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "L", mode: "", content: "100030", expectedMask: 1, expectedFingerprint: 2097283173),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "", content: "100031", expectedMask: 1, expectedFingerprint: 3736650629),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "Q", mode: "", content: "100032", expectedMask: 5, expectedFingerprint: 2183928412),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "H", mode: "", content: "100033", expectedMask: 1, expectedFingerprint: 501027057),
    QrGoldenCase(family: "qr", versionNum: 4, height: 0, width: 0, ecc: "L", mode: "", content: "100040", expectedMask: 4, expectedFingerprint: 123755415),
    QrGoldenCase(family: "qr", versionNum: 4, height: 0, width: 0, ecc: "M", mode: "", content: "100041", expectedMask: 6, expectedFingerprint: 3613358088),
    QrGoldenCase(family: "qr", versionNum: 4, height: 0, width: 0, ecc: "Q", mode: "", content: "100042", expectedMask: 6, expectedFingerprint: 3177508780),
    QrGoldenCase(family: "qr", versionNum: 4, height: 0, width: 0, ecc: "H", mode: "", content: "100043", expectedMask: 7, expectedFingerprint: 3275196802),
    QrGoldenCase(family: "qr", versionNum: 5, height: 0, width: 0, ecc: "L", mode: "", content: "100050", expectedMask: 1, expectedFingerprint: 2695168811),
    QrGoldenCase(family: "qr", versionNum: 5, height: 0, width: 0, ecc: "M", mode: "", content: "100051", expectedMask: 4, expectedFingerprint: 3817736145),
    QrGoldenCase(family: "qr", versionNum: 5, height: 0, width: 0, ecc: "Q", mode: "", content: "100052", expectedMask: 6, expectedFingerprint: 2130620301),
    QrGoldenCase(family: "qr", versionNum: 5, height: 0, width: 0, ecc: "H", mode: "", content: "100053", expectedMask: 4, expectedFingerprint: 2087873985),
    QrGoldenCase(family: "qr", versionNum: 6, height: 0, width: 0, ecc: "L", mode: "", content: "100060", expectedMask: 4, expectedFingerprint: 3792202114),
    QrGoldenCase(family: "qr", versionNum: 6, height: 0, width: 0, ecc: "M", mode: "", content: "100061", expectedMask: 4, expectedFingerprint: 3054392054),
    QrGoldenCase(family: "qr", versionNum: 6, height: 0, width: 0, ecc: "Q", mode: "", content: "100062", expectedMask: 4, expectedFingerprint: 3256440836),
    QrGoldenCase(family: "qr", versionNum: 6, height: 0, width: 0, ecc: "H", mode: "", content: "100063", expectedMask: 3, expectedFingerprint: 3258989445),
    QrGoldenCase(family: "qr", versionNum: 7, height: 0, width: 0, ecc: "L", mode: "", content: "100070", expectedMask: 2, expectedFingerprint: 551379231),
    QrGoldenCase(family: "qr", versionNum: 7, height: 0, width: 0, ecc: "M", mode: "", content: "100071", expectedMask: 0, expectedFingerprint: 2283644697),
    QrGoldenCase(family: "qr", versionNum: 7, height: 0, width: 0, ecc: "Q", mode: "", content: "100072", expectedMask: 6, expectedFingerprint: 1877750969),
    QrGoldenCase(family: "qr", versionNum: 7, height: 0, width: 0, ecc: "H", mode: "", content: "100073", expectedMask: 0, expectedFingerprint: 3509295923),
    QrGoldenCase(family: "qr", versionNum: 8, height: 0, width: 0, ecc: "L", mode: "", content: "100080", expectedMask: 2, expectedFingerprint: 1843637253),
    QrGoldenCase(family: "qr", versionNum: 8, height: 0, width: 0, ecc: "M", mode: "", content: "100081", expectedMask: 2, expectedFingerprint: 1225825247),
    QrGoldenCase(family: "qr", versionNum: 8, height: 0, width: 0, ecc: "Q", mode: "", content: "100082", expectedMask: 4, expectedFingerprint: 1373551051),
    QrGoldenCase(family: "qr", versionNum: 8, height: 0, width: 0, ecc: "H", mode: "", content: "100083", expectedMask: 4, expectedFingerprint: 1186174791),
    QrGoldenCase(family: "qr", versionNum: 9, height: 0, width: 0, ecc: "L", mode: "", content: "100090", expectedMask: 2, expectedFingerprint: 2096724075),
    QrGoldenCase(family: "qr", versionNum: 9, height: 0, width: 0, ecc: "M", mode: "", content: "100091", expectedMask: 2, expectedFingerprint: 512987225),
    QrGoldenCase(family: "qr", versionNum: 9, height: 0, width: 0, ecc: "Q", mode: "", content: "100092", expectedMask: 3, expectedFingerprint: 3438503752),
    QrGoldenCase(family: "qr", versionNum: 9, height: 0, width: 0, ecc: "H", mode: "", content: "100093", expectedMask: 2, expectedFingerprint: 1061404109),
    QrGoldenCase(family: "qr", versionNum: 10, height: 0, width: 0, ecc: "L", mode: "", content: "100100", expectedMask: 2, expectedFingerprint: 3090574579),
    QrGoldenCase(family: "qr", versionNum: 10, height: 0, width: 0, ecc: "M", mode: "", content: "100101", expectedMask: 0, expectedFingerprint: 1654345253),
    QrGoldenCase(family: "qr", versionNum: 10, height: 0, width: 0, ecc: "Q", mode: "", content: "100102", expectedMask: 6, expectedFingerprint: 1401242989),
    QrGoldenCase(family: "qr", versionNum: 10, height: 0, width: 0, ecc: "H", mode: "", content: "100103", expectedMask: 0, expectedFingerprint: 1775465905),
    QrGoldenCase(family: "qr", versionNum: 11, height: 0, width: 0, ecc: "L", mode: "", content: "100110", expectedMask: 4, expectedFingerprint: 3292303133),
    QrGoldenCase(family: "qr", versionNum: 11, height: 0, width: 0, ecc: "M", mode: "", content: "100111", expectedMask: 2, expectedFingerprint: 3313744225),
    QrGoldenCase(family: "qr", versionNum: 11, height: 0, width: 0, ecc: "Q", mode: "", content: "100112", expectedMask: 2, expectedFingerprint: 478788929),
    QrGoldenCase(family: "qr", versionNum: 11, height: 0, width: 0, ecc: "H", mode: "", content: "100113", expectedMask: 4, expectedFingerprint: 2610608843),
    QrGoldenCase(family: "qr", versionNum: 12, height: 0, width: 0, ecc: "L", mode: "", content: "100120", expectedMask: 4, expectedFingerprint: 456407191),
    QrGoldenCase(family: "qr", versionNum: 12, height: 0, width: 0, ecc: "M", mode: "", content: "100121", expectedMask: 4, expectedFingerprint: 1099691991),
    QrGoldenCase(family: "qr", versionNum: 12, height: 0, width: 0, ecc: "Q", mode: "", content: "100122", expectedMask: 4, expectedFingerprint: 2930071353),
    QrGoldenCase(family: "qr", versionNum: 12, height: 0, width: 0, ecc: "H", mode: "", content: "100123", expectedMask: 2, expectedFingerprint: 3814500839),
    QrGoldenCase(family: "qr", versionNum: 13, height: 0, width: 0, ecc: "L", mode: "", content: "100130", expectedMask: 2, expectedFingerprint: 2890121375),
    QrGoldenCase(family: "qr", versionNum: 13, height: 0, width: 0, ecc: "M", mode: "", content: "100131", expectedMask: 0, expectedFingerprint: 402957267),
    QrGoldenCase(family: "qr", versionNum: 13, height: 0, width: 0, ecc: "Q", mode: "", content: "100132", expectedMask: 2, expectedFingerprint: 1074509549),
    QrGoldenCase(family: "qr", versionNum: 13, height: 0, width: 0, ecc: "H", mode: "", content: "100133", expectedMask: 2, expectedFingerprint: 1132157355),
    QrGoldenCase(family: "qr", versionNum: 14, height: 0, width: 0, ecc: "L", mode: "", content: "100140", expectedMask: 4, expectedFingerprint: 1892362321),
    QrGoldenCase(family: "qr", versionNum: 14, height: 0, width: 0, ecc: "M", mode: "", content: "100141", expectedMask: 4, expectedFingerprint: 2103767973),
    QrGoldenCase(family: "qr", versionNum: 14, height: 0, width: 0, ecc: "Q", mode: "", content: "100142", expectedMask: 4, expectedFingerprint: 3908516061),
    QrGoldenCase(family: "qr", versionNum: 14, height: 0, width: 0, ecc: "H", mode: "", content: "100143", expectedMask: 4, expectedFingerprint: 3641300955),
    QrGoldenCase(family: "qr", versionNum: 15, height: 0, width: 0, ecc: "L", mode: "", content: "100150", expectedMask: 0, expectedFingerprint: 1342238035),
    QrGoldenCase(family: "qr", versionNum: 15, height: 0, width: 0, ecc: "M", mode: "", content: "100151", expectedMask: 4, expectedFingerprint: 868562372),
    QrGoldenCase(family: "qr", versionNum: 15, height: 0, width: 0, ecc: "Q", mode: "", content: "100152", expectedMask: 4, expectedFingerprint: 1361423272),
    QrGoldenCase(family: "qr", versionNum: 15, height: 0, width: 0, ecc: "H", mode: "", content: "100153", expectedMask: 4, expectedFingerprint: 3668807554),
    QrGoldenCase(family: "qr", versionNum: 16, height: 0, width: 0, ecc: "L", mode: "", content: "100160", expectedMask: 4, expectedFingerprint: 234861772),
    QrGoldenCase(family: "qr", versionNum: 16, height: 0, width: 0, ecc: "M", mode: "", content: "100161", expectedMask: 2, expectedFingerprint: 657701850),
    QrGoldenCase(family: "qr", versionNum: 16, height: 0, width: 0, ecc: "Q", mode: "", content: "100162", expectedMask: 4, expectedFingerprint: 2576146246),
    QrGoldenCase(family: "qr", versionNum: 16, height: 0, width: 0, ecc: "H", mode: "", content: "100163", expectedMask: 6, expectedFingerprint: 716115426),
    QrGoldenCase(family: "qr", versionNum: 17, height: 0, width: 0, ecc: "L", mode: "", content: "100170", expectedMask: 4, expectedFingerprint: 3409014426),
    QrGoldenCase(family: "qr", versionNum: 17, height: 0, width: 0, ecc: "M", mode: "", content: "100171", expectedMask: 4, expectedFingerprint: 4152104878),
    QrGoldenCase(family: "qr", versionNum: 17, height: 0, width: 0, ecc: "Q", mode: "", content: "100172", expectedMask: 4, expectedFingerprint: 978226900),
    QrGoldenCase(family: "qr", versionNum: 17, height: 0, width: 0, ecc: "H", mode: "", content: "100173", expectedMask: 0, expectedFingerprint: 1306781043),
    QrGoldenCase(family: "qr", versionNum: 18, height: 0, width: 0, ecc: "L", mode: "", content: "100180", expectedMask: 4, expectedFingerprint: 533565396),
    QrGoldenCase(family: "qr", versionNum: 18, height: 0, width: 0, ecc: "M", mode: "", content: "100181", expectedMask: 4, expectedFingerprint: 2057422644),
    QrGoldenCase(family: "qr", versionNum: 18, height: 0, width: 0, ecc: "Q", mode: "", content: "100182", expectedMask: 4, expectedFingerprint: 3839871198),
    QrGoldenCase(family: "qr", versionNum: 18, height: 0, width: 0, ecc: "H", mode: "", content: "100183", expectedMask: 4, expectedFingerprint: 4212690220),
    QrGoldenCase(family: "qr", versionNum: 19, height: 0, width: 0, ecc: "L", mode: "", content: "100190", expectedMask: 4, expectedFingerprint: 2797279497),
    QrGoldenCase(family: "qr", versionNum: 19, height: 0, width: 0, ecc: "M", mode: "", content: "100191", expectedMask: 0, expectedFingerprint: 522299843),
    QrGoldenCase(family: "qr", versionNum: 19, height: 0, width: 0, ecc: "Q", mode: "", content: "100192", expectedMask: 4, expectedFingerprint: 3050706875),
    QrGoldenCase(family: "qr", versionNum: 19, height: 0, width: 0, ecc: "H", mode: "", content: "100193", expectedMask: 4, expectedFingerprint: 2285176953),
    QrGoldenCase(family: "qr", versionNum: 20, height: 0, width: 0, ecc: "L", mode: "", content: "100200", expectedMask: 2, expectedFingerprint: 218050675),
    QrGoldenCase(family: "qr", versionNum: 20, height: 0, width: 0, ecc: "M", mode: "", content: "100201", expectedMask: 2, expectedFingerprint: 1454748845),
    QrGoldenCase(family: "qr", versionNum: 20, height: 0, width: 0, ecc: "Q", mode: "", content: "100202", expectedMask: 4, expectedFingerprint: 122866957),
    QrGoldenCase(family: "qr", versionNum: 20, height: 0, width: 0, ecc: "H", mode: "", content: "100203", expectedMask: 4, expectedFingerprint: 3530661585),
    QrGoldenCase(family: "qr", versionNum: 21, height: 0, width: 0, ecc: "L", mode: "", content: "100210", expectedMask: 4, expectedFingerprint: 3485205417),
    QrGoldenCase(family: "qr", versionNum: 21, height: 0, width: 0, ecc: "M", mode: "", content: "100211", expectedMask: 2, expectedFingerprint: 3722290061),
    QrGoldenCase(family: "qr", versionNum: 21, height: 0, width: 0, ecc: "Q", mode: "", content: "100212", expectedMask: 4, expectedFingerprint: 456089337),
    QrGoldenCase(family: "qr", versionNum: 21, height: 0, width: 0, ecc: "H", mode: "", content: "100213", expectedMask: 4, expectedFingerprint: 226853661),
    QrGoldenCase(family: "qr", versionNum: 22, height: 0, width: 0, ecc: "L", mode: "", content: "100220", expectedMask: 4, expectedFingerprint: 846544489),
    QrGoldenCase(family: "qr", versionNum: 22, height: 0, width: 0, ecc: "M", mode: "", content: "100221", expectedMask: 2, expectedFingerprint: 2392927221),
    QrGoldenCase(family: "qr", versionNum: 22, height: 0, width: 0, ecc: "Q", mode: "", content: "100222", expectedMask: 4, expectedFingerprint: 4057388345),
    QrGoldenCase(family: "qr", versionNum: 22, height: 0, width: 0, ecc: "H", mode: "", content: "100223", expectedMask: 0, expectedFingerprint: 41618643),
    QrGoldenCase(family: "qr", versionNum: 23, height: 0, width: 0, ecc: "L", mode: "", content: "100230", expectedMask: 4, expectedFingerprint: 4195400135),
    QrGoldenCase(family: "qr", versionNum: 23, height: 0, width: 0, ecc: "M", mode: "", content: "100231", expectedMask: 2, expectedFingerprint: 1107668305),
    QrGoldenCase(family: "qr", versionNum: 23, height: 0, width: 0, ecc: "Q", mode: "", content: "100232", expectedMask: 4, expectedFingerprint: 2954499431),
    QrGoldenCase(family: "qr", versionNum: 23, height: 0, width: 0, ecc: "H", mode: "", content: "100233", expectedMask: 4, expectedFingerprint: 2851777587),
    QrGoldenCase(family: "qr", versionNum: 24, height: 0, width: 0, ecc: "L", mode: "", content: "100240", expectedMask: 4, expectedFingerprint: 2334350355),
    QrGoldenCase(family: "qr", versionNum: 24, height: 0, width: 0, ecc: "M", mode: "", content: "100241", expectedMask: 4, expectedFingerprint: 2126951457),
    QrGoldenCase(family: "qr", versionNum: 24, height: 0, width: 0, ecc: "Q", mode: "", content: "100242", expectedMask: 4, expectedFingerprint: 1649157789),
    QrGoldenCase(family: "qr", versionNum: 24, height: 0, width: 0, ecc: "H", mode: "", content: "100243", expectedMask: 4, expectedFingerprint: 3532148055),
    QrGoldenCase(family: "qr", versionNum: 25, height: 0, width: 0, ecc: "L", mode: "", content: "100250", expectedMask: 4, expectedFingerprint: 2075600061),
    QrGoldenCase(family: "qr", versionNum: 25, height: 0, width: 0, ecc: "M", mode: "", content: "100251", expectedMask: 2, expectedFingerprint: 2497524875),
    QrGoldenCase(family: "qr", versionNum: 25, height: 0, width: 0, ecc: "Q", mode: "", content: "100252", expectedMask: 4, expectedFingerprint: 3845543991),
    QrGoldenCase(family: "qr", versionNum: 25, height: 0, width: 0, ecc: "H", mode: "", content: "100253", expectedMask: 4, expectedFingerprint: 808055399),
    QrGoldenCase(family: "qr", versionNum: 26, height: 0, width: 0, ecc: "L", mode: "", content: "100260", expectedMask: 2, expectedFingerprint: 696567025),
    QrGoldenCase(family: "qr", versionNum: 26, height: 0, width: 0, ecc: "M", mode: "", content: "100261", expectedMask: 2, expectedFingerprint: 1003326135),
    QrGoldenCase(family: "qr", versionNum: 26, height: 0, width: 0, ecc: "Q", mode: "", content: "100262", expectedMask: 2, expectedFingerprint: 3603543639),
    QrGoldenCase(family: "qr", versionNum: 26, height: 0, width: 0, ecc: "H", mode: "", content: "100263", expectedMask: 4, expectedFingerprint: 1973872023),
    QrGoldenCase(family: "qr", versionNum: 27, height: 0, width: 0, ecc: "L", mode: "", content: "100270", expectedMask: 4, expectedFingerprint: 2576937297),
    QrGoldenCase(family: "qr", versionNum: 27, height: 0, width: 0, ecc: "M", mode: "", content: "100271", expectedMask: 0, expectedFingerprint: 2501159747),
    QrGoldenCase(family: "qr", versionNum: 27, height: 0, width: 0, ecc: "Q", mode: "", content: "100272", expectedMask: 4, expectedFingerprint: 2049003261),
    QrGoldenCase(family: "qr", versionNum: 27, height: 0, width: 0, ecc: "H", mode: "", content: "100273", expectedMask: 4, expectedFingerprint: 1025759639),
    QrGoldenCase(family: "qr", versionNum: 28, height: 0, width: 0, ecc: "L", mode: "", content: "100280", expectedMask: 2, expectedFingerprint: 2026969732),
    QrGoldenCase(family: "qr", versionNum: 28, height: 0, width: 0, ecc: "M", mode: "", content: "100281", expectedMask: 4, expectedFingerprint: 2869239518),
    QrGoldenCase(family: "qr", versionNum: 28, height: 0, width: 0, ecc: "Q", mode: "", content: "100282", expectedMask: 0, expectedFingerprint: 3807252677),
    QrGoldenCase(family: "qr", versionNum: 28, height: 0, width: 0, ecc: "H", mode: "", content: "100283", expectedMask: 1, expectedFingerprint: 993713618),
    QrGoldenCase(family: "qr", versionNum: 29, height: 0, width: 0, ecc: "L", mode: "", content: "100290", expectedMask: 2, expectedFingerprint: 3261401729),
    QrGoldenCase(family: "qr", versionNum: 29, height: 0, width: 0, ecc: "M", mode: "", content: "100291", expectedMask: 4, expectedFingerprint: 2658410816),
    QrGoldenCase(family: "qr", versionNum: 29, height: 0, width: 0, ecc: "Q", mode: "", content: "100292", expectedMask: 4, expectedFingerprint: 81598894),
    QrGoldenCase(family: "qr", versionNum: 29, height: 0, width: 0, ecc: "H", mode: "", content: "100293", expectedMask: 1, expectedFingerprint: 4162672890),
    QrGoldenCase(family: "qr", versionNum: 30, height: 0, width: 0, ecc: "L", mode: "", content: "100300", expectedMask: 4, expectedFingerprint: 4238679498),
    QrGoldenCase(family: "qr", versionNum: 30, height: 0, width: 0, ecc: "M", mode: "", content: "100301", expectedMask: 4, expectedFingerprint: 1259587040),
    QrGoldenCase(family: "qr", versionNum: 30, height: 0, width: 0, ecc: "Q", mode: "", content: "100302", expectedMask: 0, expectedFingerprint: 3923618897),
    QrGoldenCase(family: "qr", versionNum: 30, height: 0, width: 0, ecc: "H", mode: "", content: "100303", expectedMask: 1, expectedFingerprint: 3245676934),
    QrGoldenCase(family: "qr", versionNum: 31, height: 0, width: 0, ecc: "L", mode: "", content: "100310", expectedMask: 0, expectedFingerprint: 2587789911),
    QrGoldenCase(family: "qr", versionNum: 31, height: 0, width: 0, ecc: "M", mode: "", content: "100311", expectedMask: 0, expectedFingerprint: 788884139),
    QrGoldenCase(family: "qr", versionNum: 31, height: 0, width: 0, ecc: "Q", mode: "", content: "100312", expectedMask: 4, expectedFingerprint: 379389357),
    QrGoldenCase(family: "qr", versionNum: 31, height: 0, width: 0, ecc: "H", mode: "", content: "100313", expectedMask: 4, expectedFingerprint: 1337098853),
    QrGoldenCase(family: "qr", versionNum: 32, height: 0, width: 0, ecc: "L", mode: "", content: "100320", expectedMask: 0, expectedFingerprint: 771373677),
    QrGoldenCase(family: "qr", versionNum: 32, height: 0, width: 0, ecc: "M", mode: "", content: "100321", expectedMask: 0, expectedFingerprint: 1606021741),
    QrGoldenCase(family: "qr", versionNum: 32, height: 0, width: 0, ecc: "Q", mode: "", content: "100322", expectedMask: 0, expectedFingerprint: 3161078177),
    QrGoldenCase(family: "qr", versionNum: 32, height: 0, width: 0, ecc: "H", mode: "", content: "100323", expectedMask: 4, expectedFingerprint: 2267581284),
    QrGoldenCase(family: "qr", versionNum: 33, height: 0, width: 0, ecc: "L", mode: "", content: "100330", expectedMask: 0, expectedFingerprint: 3481096325),
    QrGoldenCase(family: "qr", versionNum: 33, height: 0, width: 0, ecc: "M", mode: "", content: "100331", expectedMask: 4, expectedFingerprint: 2240060472),
    QrGoldenCase(family: "qr", versionNum: 33, height: 0, width: 0, ecc: "Q", mode: "", content: "100332", expectedMask: 2, expectedFingerprint: 1296717188),
    QrGoldenCase(family: "qr", versionNum: 33, height: 0, width: 0, ecc: "H", mode: "", content: "100333", expectedMask: 1, expectedFingerprint: 915984252),
    QrGoldenCase(family: "qr", versionNum: 34, height: 0, width: 0, ecc: "L", mode: "", content: "100340", expectedMask: 4, expectedFingerprint: 1359987146),
    QrGoldenCase(family: "qr", versionNum: 34, height: 0, width: 0, ecc: "M", mode: "", content: "100341", expectedMask: 4, expectedFingerprint: 748670632),
    QrGoldenCase(family: "qr", versionNum: 34, height: 0, width: 0, ecc: "Q", mode: "", content: "100342", expectedMask: 4, expectedFingerprint: 2502803534),
    QrGoldenCase(family: "qr", versionNum: 34, height: 0, width: 0, ecc: "H", mode: "", content: "100343", expectedMask: 2, expectedFingerprint: 2879340479),
    QrGoldenCase(family: "qr", versionNum: 35, height: 0, width: 0, ecc: "L", mode: "", content: "100350", expectedMask: 0, expectedFingerprint: 3272820965),
    QrGoldenCase(family: "qr", versionNum: 35, height: 0, width: 0, ecc: "M", mode: "", content: "100351", expectedMask: 2, expectedFingerprint: 2392297331),
    QrGoldenCase(family: "qr", versionNum: 35, height: 0, width: 0, ecc: "Q", mode: "", content: "100352", expectedMask: 4, expectedFingerprint: 321703657),
    QrGoldenCase(family: "qr", versionNum: 35, height: 0, width: 0, ecc: "H", mode: "", content: "100353", expectedMask: 4, expectedFingerprint: 1743318543),
    QrGoldenCase(family: "qr", versionNum: 36, height: 0, width: 0, ecc: "L", mode: "", content: "100360", expectedMask: 4, expectedFingerprint: 2741075179),
    QrGoldenCase(family: "qr", versionNum: 36, height: 0, width: 0, ecc: "M", mode: "", content: "100361", expectedMask: 4, expectedFingerprint: 2400994391),
    QrGoldenCase(family: "qr", versionNum: 36, height: 0, width: 0, ecc: "Q", mode: "", content: "100362", expectedMask: 2, expectedFingerprint: 3836509689),
    QrGoldenCase(family: "qr", versionNum: 36, height: 0, width: 0, ecc: "H", mode: "", content: "100363", expectedMask: 4, expectedFingerprint: 3309697987),
    QrGoldenCase(family: "qr", versionNum: 37, height: 0, width: 0, ecc: "L", mode: "", content: "100370", expectedMask: 2, expectedFingerprint: 247264497),
    QrGoldenCase(family: "qr", versionNum: 37, height: 0, width: 0, ecc: "M", mode: "", content: "100371", expectedMask: 4, expectedFingerprint: 1113461465),
    QrGoldenCase(family: "qr", versionNum: 37, height: 0, width: 0, ecc: "Q", mode: "", content: "100372", expectedMask: 4, expectedFingerprint: 3311177085),
    QrGoldenCase(family: "qr", versionNum: 37, height: 0, width: 0, ecc: "H", mode: "", content: "100373", expectedMask: 4, expectedFingerprint: 1154320073),
    QrGoldenCase(family: "qr", versionNum: 38, height: 0, width: 0, ecc: "L", mode: "", content: "100380", expectedMask: 0, expectedFingerprint: 3659046551),
    QrGoldenCase(family: "qr", versionNum: 38, height: 0, width: 0, ecc: "M", mode: "", content: "100381", expectedMask: 0, expectedFingerprint: 581779215),
    QrGoldenCase(family: "qr", versionNum: 38, height: 0, width: 0, ecc: "Q", mode: "", content: "100382", expectedMask: 0, expectedFingerprint: 1551426383),
    QrGoldenCase(family: "qr", versionNum: 38, height: 0, width: 0, ecc: "H", mode: "", content: "100383", expectedMask: 0, expectedFingerprint: 4182922443),
    QrGoldenCase(family: "qr", versionNum: 39, height: 0, width: 0, ecc: "L", mode: "", content: "100390", expectedMask: 0, expectedFingerprint: 1272326265),
    QrGoldenCase(family: "qr", versionNum: 39, height: 0, width: 0, ecc: "M", mode: "", content: "100391", expectedMask: 0, expectedFingerprint: 3374840349),
    QrGoldenCase(family: "qr", versionNum: 39, height: 0, width: 0, ecc: "Q", mode: "", content: "100392", expectedMask: 4, expectedFingerprint: 2659316675),
    QrGoldenCase(family: "qr", versionNum: 39, height: 0, width: 0, ecc: "H", mode: "", content: "100393", expectedMask: 4, expectedFingerprint: 334186299),
    QrGoldenCase(family: "qr", versionNum: 40, height: 0, width: 0, ecc: "L", mode: "", content: "100400", expectedMask: 2, expectedFingerprint: 2438542335),
    QrGoldenCase(family: "qr", versionNum: 40, height: 0, width: 0, ecc: "M", mode: "", content: "100401", expectedMask: 2, expectedFingerprint: 3499473615),
    QrGoldenCase(family: "qr", versionNum: 40, height: 0, width: 0, ecc: "Q", mode: "", content: "100402", expectedMask: 0, expectedFingerprint: 4085185877),
    QrGoldenCase(family: "qr", versionNum: 40, height: 0, width: 0, ecc: "H", mode: "", content: "100403", expectedMask: 4, expectedFingerprint: 4283937801),
    QrGoldenCase(family: "qr", versionNum: 2, height: 0, width: 0, ecc: "M", mode: "alphanumeric", content: "HELLO WORLD", expectedMask: 3, expectedFingerprint: 2328561561),
    QrGoldenCase(family: "qr", versionNum: 2, height: 0, width: 0, ecc: "M", mode: "byte", content: "fountain-qrcode", expectedMask: 4, expectedFingerprint: 582404893),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "byte", content: "fountain ünïcode", expectedMask: 3, expectedFingerprint: 3896540599),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "eci", content: "fountain 二维码", expectedMask: 7, expectedFingerprint: 744419837),
    QrGoldenCase(family: "qr", versionNum: 1, height: 0, width: 0, ecc: "M", mode: "kanji", content: "点茗", expectedMask: 0, expectedFingerprint: 149866283),
    QrGoldenCase(family: "qr", versionNum: 1, height: 0, width: 0, ecc: "M", mode: "hanzi", content: "书读百遍", expectedMask: 6, expectedFingerprint: 3119354445),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "byte", content: "mask-test-0123456789", expectedMask: 0, expectedFingerprint: 2917824217, maskForced: true),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "byte", content: "mask-test-0123456789", expectedMask: 1, expectedFingerprint: 1825430495, maskForced: true),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "byte", content: "mask-test-0123456789", expectedMask: 2, expectedFingerprint: 1740040446, maskForced: true),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "byte", content: "mask-test-0123456789", expectedMask: 3, expectedFingerprint: 890960333, maskForced: true),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "byte", content: "mask-test-0123456789", expectedMask: 4, expectedFingerprint: 1474746956, maskForced: true),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "byte", content: "mask-test-0123456789", expectedMask: 5, expectedFingerprint: 1704344214, maskForced: true),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "byte", content: "mask-test-0123456789", expectedMask: 6, expectedFingerprint: 1973435315, maskForced: true),
    QrGoldenCase(family: "qr", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "byte", content: "mask-test-0123456789", expectedMask: 7, expectedFingerprint: 559608153, maskForced: true),
    QrGoldenCase(family: "micro", versionNum: 1, height: 0, width: 0, ecc: "", mode: "numeric", content: "12345", expectedMask: 2, expectedFingerprint: 4073036210),
    QrGoldenCase(family: "micro", versionNum: 2, height: 0, width: 0, ecc: "L", mode: "numeric", content: "12345", expectedMask: 0, expectedFingerprint: 173413067),
    QrGoldenCase(family: "micro", versionNum: 2, height: 0, width: 0, ecc: "M", mode: "numeric", content: "12345", expectedMask: 0, expectedFingerprint: 2397730761),
    QrGoldenCase(family: "micro", versionNum: 2, height: 0, width: 0, ecc: "L", mode: "alphanumeric", content: "AB12", expectedMask: 3, expectedFingerprint: 2424615937),
    QrGoldenCase(family: "micro", versionNum: 2, height: 0, width: 0, ecc: "M", mode: "alphanumeric", content: "AB12", expectedMask: 0, expectedFingerprint: 782435085),
    QrGoldenCase(family: "micro", versionNum: 3, height: 0, width: 0, ecc: "L", mode: "numeric", content: "12345678", expectedMask: 2, expectedFingerprint: 969754463),
    QrGoldenCase(family: "micro", versionNum: 3, height: 0, width: 0, ecc: "M", mode: "alphanumeric", content: "HELLO", expectedMask: 0, expectedFingerprint: 1026533236),
    QrGoldenCase(family: "micro", versionNum: 3, height: 0, width: 0, ecc: "L", mode: "byte", content: "abc", expectedMask: 1, expectedFingerprint: 2802987884),
    QrGoldenCase(family: "micro", versionNum: 3, height: 0, width: 0, ecc: "L", mode: "kanji", content: "点", expectedMask: 1, expectedFingerprint: 60674096),
    QrGoldenCase(family: "micro", versionNum: 4, height: 0, width: 0, ecc: "L", mode: "numeric", content: "12345678", expectedMask: 2, expectedFingerprint: 3043083796),
    QrGoldenCase(family: "micro", versionNum: 4, height: 0, width: 0, ecc: "M", mode: "alphanumeric", content: "HELLO WORLD", expectedMask: 0, expectedFingerprint: 1358586168),
    QrGoldenCase(family: "micro", versionNum: 4, height: 0, width: 0, ecc: "Q", mode: "byte", content: "fountain", expectedMask: 0, expectedFingerprint: 662027912),
    QrGoldenCase(family: "micro", versionNum: 4, height: 0, width: 0, ecc: "L", mode: "kanji", content: "点茗", expectedMask: 2, expectedFingerprint: 2432211832),
    QrGoldenCase(family: "micro", versionNum: 2, height: 0, width: 0, ecc: "L", mode: "numeric", content: "12", expectedMask: 0, expectedFingerprint: 2037036315, maskForced: true),
    QrGoldenCase(family: "micro", versionNum: 2, height: 0, width: 0, ecc: "L", mode: "numeric", content: "12", expectedMask: 1, expectedFingerprint: 612761624, maskForced: true),
    QrGoldenCase(family: "micro", versionNum: 2, height: 0, width: 0, ecc: "L", mode: "numeric", content: "12", expectedMask: 2, expectedFingerprint: 451424766, maskForced: true),
    QrGoldenCase(family: "micro", versionNum: 2, height: 0, width: 0, ecc: "L", mode: "numeric", content: "12", expectedMask: 3, expectedFingerprint: 793324313, maskForced: true),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 7, width: 43, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1066861714),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 7, width: 43, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 4212488504),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 7, width: 59, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 4009344098),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 7, width: 59, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 2789407510),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 7, width: 77, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 883213549),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 7, width: 77, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3599320715),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 7, width: 99, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 971109975),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 7, width: 99, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1628321487),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 7, width: 139, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1303902545),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 7, width: 139, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1303033441),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 9, width: 43, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3328710811),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 9, width: 43, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 2949800863),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 9, width: 59, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3547250740),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 9, width: 59, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3423331330),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 9, width: 77, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1294930343),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 9, width: 77, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3781836967),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 9, width: 99, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1752733074),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 9, width: 99, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 2407592986),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 9, width: 139, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 931973787),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 9, width: 139, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 2892407881),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 27, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 2668328950),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 27, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1556392134),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 43, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 638831712),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 43, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 2057923752),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 59, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 202892828),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 59, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 4078310850),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 77, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3333179427),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 77, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3063025587),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 99, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 894575561),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 99, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1065569657),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 139, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1344926095),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 11, width: 139, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 91856157),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 27, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 477246553),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 27, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1418944311),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 43, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3855244584),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 43, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 2082910320),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 59, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1476617817),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 59, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1149160087),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 77, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3256462696),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 77, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 471945454),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 99, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1873414423),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 99, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1330044909),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 139, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 2502324016),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 13, width: 139, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 2795867460),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 15, width: 43, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 664703292),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 15, width: 43, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 796169054),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 15, width: 59, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 347287520),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 15, width: 59, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 757764190),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 15, width: 77, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1840011329),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 15, width: 77, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1156551227),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 15, width: 99, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 2352598557),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 15, width: 99, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3452547681),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 15, width: 139, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3336316691),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 15, width: 139, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3823689577),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 43, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3588813096),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 43, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 569534660),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 59, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3833697605),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 59, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 131777237),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 77, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3033960052),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 77, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 3431175374),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 99, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1002607573),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 99, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 2619681001),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 139, ecc: "M", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1777876450),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 139, ecc: "H", mode: "byte", content: "12", expectedMask: 0, expectedFingerprint: 1642206686),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 139, ecc: "M", mode: "numeric", content: "1234567890", expectedMask: 0, expectedFingerprint: 3241579926),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 139, ecc: "M", mode: "alphanumeric", content: "HELLO WORLD", expectedMask: 0, expectedFingerprint: 2401971952),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 139, ecc: "M", mode: "byte", content: "fountain", expectedMask: 0, expectedFingerprint: 1483469072),
    QrGoldenCase(family: "rmqr", versionNum: 0, height: 17, width: 139, ecc: "M", mode: "kanji", content: "点茗", expectedMask: 0, expectedFingerprint: 1113490180),
]

let QR_GOLDEN_SEQUENCE_CONTENT: String = "STRUCTURED-APPEND-TEST-0123456789-ABCDEFGHIJK"
let QR_GOLDEN_SEQUENCE_MASKS: Array<Int64> = [3, 4, 4]
let QR_GOLDEN_SEQUENCE_FPS: Array<Int64> = [2505061647, 1960383067, 1036667067]
