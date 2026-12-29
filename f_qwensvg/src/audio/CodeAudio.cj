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
package fountain::f_qwensvg.audio

import std.collection.*
import std.math.*
import fountain::f_svg.*
import fountain::f_qwensvg.base.*

/** 一个 `(频点, 量化系数)` 对。 */
public class AudioBin {
    public let bin: Int64
    public let q: Int64

    internal init(bin: Int64, q: Int64) {
        this.bin = bin
        this.q = q
    }
}

/** 背景包络的一个结点（时间秒，能量 dB）。 */
public class BandKnot {
    public let time: Float64
    public let db: Float64

    internal init(time: Float64, db: Float64) {
        this.time = time
        this.db = db
    }
}

/** 一个频带的背景能量包络。 */
public class BandEnvelope {
    public let index: Int64
    private let knotList: ArrayList<BandKnot>
    internal let fromBin: ?Int64
    internal let toBin: ?Int64

    internal init(index: Int64, knotList: ArrayList<BandKnot>, fromBin: ?Int64, toBin: ?Int64) {
        this.index = index
        this.knotList = knotList
        this.fromBin = fromBin
        this.toBin = toBin
    }

    /** 包络结点（按时间升序）。 */
    public func knots(): ArrayList<BandKnot> {
        ArrayList<BandKnot>(this.knotList)
    }

    /** dB 域线性插值；超出端点取端点值。 */
    public func dbAt(time: Float64): Float64 {
        if (this.knotList.isEmpty()) {
            return -200.0
        }
        if (time <= this.knotList[0].time) {
            return this.knotList[0].db
        }
        let lastIndex = this.knotList.size - 1
        if (time >= this.knotList[lastIndex].time) {
            return this.knotList[lastIndex].db
        }
        for (i in 0..lastIndex) {
            let left = this.knotList[i]
            let right = this.knotList[i + 1]
            if (time >= left.time && time <= right.time) {
                let span = right.time - left.time
                if (span <= 0.0) {
                    return right.db
                }
                let ratio = (time - left.time) / span
                return left.db + (right.db - left.db) * ratio
            }
        }
        this.knotList[lastIndex].db
    }
}

/** 一个 `<cosine>` 帧：帧地址、增益与量化频点系数。 */
public class CosineFrame {
    public let at: Float64
    public let gainOffsetDb: Float64
    public let baseGainDb: Float64
    internal let hopIndex: Int64
    private let entryList: ArrayList<AudioBin>
    private let coefficientMap: HashMap<Int64, Int64>
    internal let windowN: Int64
    internal let sampleRate: Int64

    internal init(
        at: Float64,
        gainOffsetDb: Float64,
        baseGainDb: Float64,
        hopIndex: Int64,
        entryList: ArrayList<AudioBin>,
        windowN: Int64,
        sampleRate: Int64
    ) {
        this.at = at
        this.gainOffsetDb = gainOffsetDb
        this.baseGainDb = baseGainDb
        this.hopIndex = hopIndex
        this.entryList = entryList
        this.windowN = windowN
        this.sampleRate = sampleRate
        let map = HashMap<Int64, Int64>()
        for (entry in entryList) {
            map.add(entry.bin, entry.q)
        }
        this.coefficientMap = map
    }

    /** 解析出的 `(bin, q)` 项，按频点升序。 */
    public func entries(): ArrayList<AudioBin> {
        ArrayList<AudioBin>(this.entryList)
    }

    internal func qOf(bin: Int64): Int64 {
        match (this.coefficientMap.get(bin)) {
            case Some(value) => value
            case None => 0
        }
    }

    internal func gainDb(): Float64 {
        this.baseGainDb + this.gainOffsetDb
    }

    /** 按 q9 公式计算频点权重；缺失或零系数返回 0。 */
    public func weight(bin: Int64): Float64 {
        let q = this.qOf(bin)
        if (q == 0) {
            return 0.0
        }
        let magnitude = Float64(if (q < 0) { -q } else { q })
        let sign = if (q < 0) { -1.0 } else { 1.0 }
        let gain = pow(10.0, this.gainDb() / 20.0)
        sign * gain * (magnitude / 9.0) * (magnitude / 9.0)
    }

    /** 频点中心频率 `(k + 1/2) · f_s / (2N)`。 */
    public func binFrequency(bin: Int64): Float64 {
        (Float64(bin) + 0.5) * Float64(this.sampleRate) / (2.0 * Float64(this.windowN))
    }
}

/** 解码选项。 */
public struct AudioDecodeOptions {
    public let peakLimit: Bool
    public let peakThreshold: Float64
    public let noiseSeed: UInt64

    public init(peakLimit!: Bool = true, peakThreshold!: Float64 = 0.98, noiseSeed!: UInt64 = 0) {
        if (peakThreshold.isNaN() || peakThreshold.isInf() || peakThreshold <= 0.0) {
            throw qwenInvalidArgument("peakThreshold 必须为正的有限数", path: "audio.decode.threshold")
        }
        this.peakLimit = peakLimit
        this.peakThreshold = peakThreshold
        this.noiseSeed = noiseSeed
    }
}

/** 编码选项。 */
public struct CodeAudioEncodeOptions {
    public let maxBins: Int64
    public let windowN: Int64
    public let groupSize: Int64

    public init(maxBins!: Int64 = 0, windowN!: Int64 = 512, groupSize!: Int64 = 16) {
        if (maxBins < 0) {
            throw qwenInvalidArgument("maxBins 不能为负", path: "audio.encode.maxBins")
        }
        if (windowN <= 0) {
            throw qwenInvalidArgument("windowN 必须为正", path: "audio.encode.windowN")
        }
        if (groupSize <= 0) {
            throw qwenInvalidArgument("groupSize 必须为正", path: "audio.encode.groupSize")
        }
        this.maxBins = maxBins
        this.windowN = windowN
        this.groupSize = groupSize
    }
}

/** CodeAudio 语义视图：C-DCT 解码、WAV 输出、MDCT 编码与 `<audio>` 序列化。 */
public class CodeAudio {
    private let sampleRateValue: Int64
    private let windowNValue: Int64
    private let declaredSamplesValue: Int64
    private let profileValue: String
    private let baseGainDbValue: Float64
    private let peakLimitValue: Bool
    private let peakThresholdValue: Float64
    private let noiseSeedValue: UInt64
    internal let frameList: ArrayList<CosineFrame>
    internal let bandList: ArrayList<BandEnvelope>

    internal init(
        sampleRate: Int64,
        windowN: Int64,
        declaredSamples: Int64,
        profile: String,
        baseGainDb: Float64,
        peakLimit: Bool,
        peakThreshold: Float64,
        noiseSeed: UInt64,
        frameList: ArrayList<CosineFrame>,
        bandList: ArrayList<BandEnvelope>
    ) {
        this.sampleRateValue = sampleRate
        this.windowNValue = windowN
        this.declaredSamplesValue = declaredSamples
        this.profileValue = profile
        this.baseGainDbValue = baseGainDb
        this.peakLimitValue = peakLimit
        this.peakThresholdValue = peakThreshold
        this.noiseSeedValue = noiseSeed
        this.frameList = frameList
        this.bandList = bandList
    }

    /** 从 SVG 文本解析首个 `<audio>`。 */
    public static func parse(svgText: String): ?CodeAudio {
        let audios = parseAudioElements(qwenParseSvgText(svgText))
        if (audios.isEmpty()) {
            None
        } else {
            Some(audios[0])
        }
    }

    /** 从已解析文档提取全部 `<audio>`。 */
    public static func fromDocument(document: SvgDocument): ArrayList<CodeAudio> {
        parseAudioElements(document)
    }

    /** 从 PCM 采样编码为 CodeAudio。 */
    public static func encode(
        samples: Array<Float64>,
        sampleRate!: Int64 = 16000,
        options!: CodeAudioEncodeOptions = CodeAudioEncodeOptions()
    ): CodeAudio {
        encodeCodeAudio(samples, sampleRate, options)
    }

    public func sampleRate(): Int64 {
        this.sampleRateValue
    }

    public func windowN(): Int64 {
        this.windowNValue
    }

    public func declaredSamples(): Int64 {
        this.declaredSamplesValue
    }

    public func profile(): String {
        this.profileValue
    }

    public func baseGainDb(): Float64 {
        this.baseGainDbValue
    }

    public func peakLimit(): Bool {
        this.peakLimitValue
    }

    public func peakThreshold(): Float64 {
        this.peakThresholdValue
    }

    public func noiseSeed(): UInt64 {
        this.noiseSeedValue
    }

    public func frameCount(): Int64 {
        this.frameList.size
    }

    public func bandCount(): Int64 {
        this.bandList.size
    }

    public func frames(): ArrayList<CosineFrame> {
        ArrayList<CosineFrame>(this.frameList)
    }

    public func bands(): ArrayList<BandEnvelope> {
        ArrayList<BandEnvelope>(this.bandList)
    }

    /** 未显式声明采样点数时，由帧覆盖范围推断的输出长度。 */
    internal func inferredSamples(): Int64 {
        var result: Int64 = 0
        let n = this.windowNValue
        if (n <= 0) {
            return 0
        }
        let maxHop = MAX_AUDIO_SAMPLES / n + 2
        let maxEnd = MAX_AUDIO_SAMPLES + 2 * MAX_AUDIO_WINDOW_N
        for (frame in this.frameList) {
            if (frame.hopIndex < 1) {
                continue
            }
            var hop = frame.hopIndex
            if (hop > maxHop) {
                hop = maxHop
            }
            let end = (hop - 1) * n + 2 * n
            if (end > maxEnd) {
                return maxEnd
            }
            if (end > result) {
                result = end
            }
        }
        if (result < 0) {
            0
        } else {
            result
        }
    }

    internal func effectiveSamples(): Int64 {
        if (this.declaredSamplesValue > 0) {
            this.declaredSamplesValue
        } else {
            this.inferredSamples()
        }
    }

    /** 解码为 `[-1, 1]` 附近的 PCM 采样。 */
    public func decode(options!: ?AudioDecodeOptions = None): Array<Float64> {
        let opts = match (options) {
            case Some(value) => value
            case None => AudioDecodeOptions(
                peakLimit: this.peakLimitValue,
                peakThreshold: this.peakThresholdValue,
                noiseSeed: this.noiseSeedValue
            )
        }
        decodeCodeAudio(this, opts)
    }

    /** 解码为 16-bit 单声道 PCM WAV 字节。 */
    public func toWav(options!: ?AudioDecodeOptions = None): Array<Byte> {
        let samples = this.decode(options: options)
        encodeWavBytes(samples, this.sampleRateValue)
    }

    /** 序列化为 `<audio>` SVG 片段。 */
    public func toSvg(): String {
        audioToSvg(this)
    }

    /** 音频总时长（秒）。 */
    public func duration(): Float64 {
        Float64(this.effectiveSamples()) / Float64(this.sampleRateValue)
    }
}
