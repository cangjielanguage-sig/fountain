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

public class QrCode {
    private let fam: QrFamily
    private let ver: QrVersion
    private let eccLevel: ?QrEccLevel
    private let maskValue: Int64
    private let mat: QrMatrix
    private let quiet: Int64
    private let segs: Array<QrSegment>
    private let eciValue: ?Int64
    private let saVal: ?QrStructuredAppendInfo
    private let fnFlags: Array<Bool>
    private let warnValues: Array<QrStyleWarning>

    init(
        family!: QrFamily,
        version!: QrVersion,
        ecc!: ?QrEccLevel,
        mask!: Int64,
        matrix!: QrMatrix,
        quietZone!: Int64,
        segments!: Array<QrSegment>,
        eci!: ?Int64,
        structuredAppend!: ?QrStructuredAppendInfo,
        functionFlags!: Array<Bool>,
        warnings!: Array<QrStyleWarning> = Array<QrStyleWarning>()
    ) {
        this.fam = family
        this.ver = version
        this.eccLevel = ecc
        this.maskValue = mask
        this.mat = matrix
        this.quiet = quietZone
        this.segs = segments
        this.eciValue = eci
        this.saVal = structuredAppend
        this.fnFlags = functionFlags
        this.warnValues = warnings
    }

    public func family(): QrFamily {
        this.fam
    }

    public func version(): QrVersion {
        this.ver
    }

    public func ecc(): ?QrEccLevel {
        this.eccLevel
    }

    public func mask(): Int64 {
        this.maskValue
    }

    public func width(): Int64 {
        this.mat.width()
    }

    public func height(): Int64 {
        this.mat.height()
    }

    public func quietZone(): Int64 {
        this.quiet
    }

    public func moduleAt(x: Int64, y: Int64): Bool {
        this.mat.get(x, y)
    }

    public func isFunctionModule(x: Int64, y: Int64): Bool {
        if (x < 0 || x >= this.mat.width() || y < 0 || y >= this.mat.height()) {
            return false
        }
        this.fnFlags[y * this.mat.width() + x]
    }

    public func matrix(): QrMatrix {
        this.mat.withQuietZone(0)
    }

    public func segments(): Array<QrSegment> {
        this.segs
    }

    public func eci(): ?Int64 {
        this.eciValue
    }

    public func structuredAppend(): ?QrStructuredAppendInfo {
        this.saVal
    }

    public func warnings(): Array<QrStyleWarning> {
        this.warnValues
    }

    public func toSvg(options!: QrRenderOptions = QrRenderOptions()): String {
        qrRenderSvgString(this, options)
    }

    public func saveSvg(path: String, options!: QrRenderOptions = QrRenderOptions()): Unit {
        qrSaveSvg(this, path, options)
    }

    public func toPng(options!: QrRenderOptions = QrRenderOptions()): Array<Byte> {
        qrRenderPng(this, options)
    }

    public func savePng(path: String, options!: QrRenderOptions = QrRenderOptions()): Unit {
        qrSavePng(this, path, options)
    }

    func rawMatrix(): QrMatrix {
        this.mat
    }

    func rawFunctionFlags(): Array<Bool> {
        this.fnFlags
    }

    func withWarnings(warnings: Array<QrStyleWarning>): QrCode {
        QrCode(
            family: this.fam, version: this.ver, ecc: this.eccLevel, mask: this.maskValue,
            matrix: this.mat, quietZone: this.quiet, segments: this.segs, eci: this.eciValue,
            structuredAppend: this.saVal, functionFlags: this.fnFlags, warnings: warnings
        )
    }
}
