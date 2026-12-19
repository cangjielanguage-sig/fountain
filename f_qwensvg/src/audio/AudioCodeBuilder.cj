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
import fountain::f_qwensvg.base.*

private let BUILDER_PI: Float64 = 3.14159265358979323846
private let BUILDER_TONE_FADE_SECONDS: Float64 = 0.005
private let BUILDER_GROUP_SIZE: Int64 = 16

private class BuilderTone {
    let frequency: Float64
    let at: Float64
    let duration: Float64
    let gainDb: Float64
    let amplitude: Float64

    init(frequency: Float64, at: Float64, duration: Float64, gainDb: Float64, amplitude: Float64) {
        this.frequency = frequency
        this.at = at
        this.duration = duration
        this.gainDb = gainDb
        this.amplitude = amplitude
    }

    func linearAmplitude(): Float64 {
        this.amplitude * pow(10.0, this.gainDb / 20.0)
    }

    func valueAt(time: Float64): Float64 {
        if (time < this.at || time >= this.at + this.duration) {
            return 0.0
        }
        let local = time - this.at
        let fade = if (this.duration * 0.5 < BUILDER_TONE_FADE_SECONDS) {
            this.duration * 0.5
        } else {
            BUILDER_TONE_FADE_SECONDS
        }
        var envelope = 1.0
        if (fade > 0.0) {
            if (local < fade) {
                envelope = local / fade
            } else if (local > this.duration - fade) {
                envelope = (this.duration - local) / fade
            }
        }
        if (envelope < 0.0) {
            envelope = 0.0
        }
        this.linearAmplitude() * envelope * sin(2.0 * BUILDER_PI * this.frequency * time)
    }
}

private class BuilderBand {
    let index: Int64
    let knots: ArrayList<BandKnot>
    let fromBin: ?Int64
    let toBin: ?Int64

    init(index: Int64, knots: ArrayList<BandKnot>, fromBin: ?Int64, toBin: ?Int64) {
        this.index = index
        this.knots = knots
        this.fromBin = fromBin
        this.toBin = toBin
    }
}

/** 纯计算构造 `<audio>` 代码：按频率 / 时间 / 增益直接写入音调、和弦与频带噪声。 */
public class AudioCodeBuilder {
    private let sampleRateValue: Int64
    private let windowNValue: Int64
    private let samplesValue: Int64
    private let maxBinsValue: Int64
    private let peakLimitValue: Bool
    private let peakThresholdValue: Float64
    private let noiseSeedValue: UInt64
    private let toneList = ArrayList<BuilderTone>()
    private let bandList = ArrayList<BuilderBand>()

    public init(
        sampleRate!: Int64 = 16000,
        windowN!: Int64 = 512,
        samples!: Int64 = 0,
        maxBins!: Int64 = 32,
        peakLimit!: Bool = true,
        peakThreshold!: Float64 = 0.98,
        noiseSeed!: UInt64 = 0
    ) {
        if (sampleRate <= 0 || sampleRate > MAX_AUDIO_SAMPLE_RATE) {
            throw qwenInvalidArgument("采样率超出允许范围", path: "builder.sampleRate")
        }
        if (windowN <= 0 || windowN > MAX_AUDIO_WINDOW_N) {
            throw qwenInvalidArgument("windowN 超出允许范围", path: "builder.windowN")
        }
        if (samples < 0 || samples > MAX_AUDIO_SAMPLES) {
            throw qwenInvalidArgument("samples 超出允许范围", path: "builder.samples")
        }
        if (maxBins < 0) {
            throw qwenInvalidArgument("maxBins 不能为负", path: "builder.maxBins")
        }
        if (peakThreshold.isNaN() || peakThreshold.isInf() || peakThreshold <= 0.0) {
            throw qwenInvalidArgument("peakThreshold 必须为正的有限数", path: "builder.peakThreshold")
        }
        this.sampleRateValue = sampleRate
        this.windowNValue = windowN
        this.samplesValue = samples
        this.maxBinsValue = maxBins
        this.peakLimitValue = peakLimit
        this.peakThresholdValue = peakThreshold
        this.noiseSeedValue = noiseSeed
    }

    /** 在绝对时间 `at` 写入持续 `duration` 的单频正弦音调。 */
    public func addTone(
        frequency!: Float64,
        at!: Float64,
        duration!: Float64,
        gainDb!: Float64 = 0.0,
        amplitude!: Float64 = 1.0
    ): AudioCodeBuilder {
        validateToneArgs(this.sampleRateValue, frequency, at, duration, gainDb, amplitude, "builder.tone")
        validateBuilderEndSample(this.sampleRateValue, at + duration, "builder.tone")
        this.toneList.add(BuilderTone(frequency, at, duration, gainDb, amplitude))
        this
    }

    /** 在绝对时间 `at` 写入由多个频率同时叠加的和弦。 */
    public func addChord(
        frequencies!: Array<Float64>,
        at!: Float64,
        duration!: Float64,
        gainDb!: Float64 = 0.0,
        amplitude!: Float64 = 1.0
    ): AudioCodeBuilder {
        if (frequencies.isEmpty()) {
            throw qwenInvalidArgument("和弦至少需要一个频率", path: "builder.chord")
        }
        for (frequency in frequencies) {
            validateToneArgs(this.sampleRateValue, frequency, at, duration, gainDb, amplitude, "builder.chord")
        }
        validateBuilderEndSample(this.sampleRateValue, at + duration, "builder.chord")
        for (frequency in frequencies) {
            this.toneList.add(BuilderTone(frequency, at, duration, gainDb, amplitude))
        }
        this
    }

    /** 写入频带噪声描述：`index` 为 0..10，`knots` 为 `(时间秒, dB)` 列表。 */
    public func addBandNoise(
        index!: Int64,
        knots!: Array<(Float64, Float64)>,
        fromBin!: ?Int64 = None,
        toBin!: ?Int64 = None
    ): AudioCodeBuilder {
        if (index < 0 || index > 10) {
            throw qwenInvalidArgument("频带 index 必须在 0..10 内", path: "builder.band")
        }
        if (knots.isEmpty()) {
            throw qwenInvalidArgument("频带包络不能为空", path: "builder.band")
        }
        let parsed = ArrayList<BandKnot>()
        for (knot in knots) {
            let time = knot[0]
            let db = knot[1]
            if (time.isNaN() || time.isInf() || time < 0.0) {
                throw qwenInvalidArgument("频带结点时间必须是非负有限数", path: "builder.band")
            }
            if (db.isNaN() || db.isInf()) {
                throw qwenInvalidArgument("频带结点 dB 必须是有限数", path: "builder.band")
            }
            parsed.add(BandKnot(time, db))
        }
        stableSortBuilderKnots(parsed)
        validateBuilderEndSample(this.sampleRateValue, parsed[parsed.size - 1].time, "builder.band")
        match (fromBin) {
            case Some(value) =>
                if (value < 0 || value > this.windowNValue) {
                    throw qwenInvalidArgument("fromBin 越界", path: "builder.band.from")
                }
            case None => ()
        }
        match (toBin) {
            case Some(value) =>
                if (value < 0 || value > this.windowNValue) {
                    throw qwenInvalidArgument("toBin 越界", path: "builder.band.to")
                }
            case None => ()
        }
        match ((fromBin, toBin)) {
            case (Some(left), Some(right)) =>
                if (left > right) {
                    throw qwenInvalidArgument("fromBin 不能大于 toBin", path: "builder.band")
                }
            case _ => ()
        }
        this.bandList.add(BuilderBand(index, parsed, fromBin, toBin))
        this
    }

    /** 计算并返回 `CodeAudio`；不修改 builder 状态，可重复调用。 */
    public func build(): CodeAudio {
        let n = this.windowNValue
        let fs = this.sampleRateValue
        let totalSamples = this.resolvedSamples()
        let frames = ArrayList<CosineFrame>()
        let bands = ArrayList<BandEnvelope>()
        for (band in this.bandList) {
            let knots = ArrayList<BandKnot>()
            for (knot in band.knots) {
                knots.add(knot)
            }
            bands.add(BandEnvelope(band.index, knots, band.fromBin, band.toBin))
        }
        if (totalSamples <= 0) {
            return CodeAudio(
                fs, n, totalSamples, "q9", 0.0, this.peakLimitValue, this.peakThresholdValue,
                this.noiseSeedValue, frames, bands
            )
        }
        let frameCount = (totalSamples + n - 1) / n
        if (this.toneList.isEmpty()) {
            for (mIndex in 0..frameCount) {
                let hop = mIndex + 1
                let at = Float64(hop) * Float64(n) / Float64(fs)
                frames.add(CosineFrame(at, 0.0, 0.0, hop, ArrayList<AudioBin>(), n, fs))
            }
            return CodeAudio(
                fs, n, totalSamples, "q9", 0.0, this.peakLimitValue, this.peakThresholdValue,
                this.noiseSeedValue, frames, bands
            )
        }
        // 预计算 ψ(r,k) 表：2N × N
        let basis = Array<Float64>(2 * n * n, repeat: 0.0)
        for (r in 0..2 * n) {
            for (k in 0..n) {
                basis[r * n + k] = codeAudioBasis(r, k, n)
            }
        }
        let signal = Array<Float64>(2 * n, repeat: 0.0)
        let allCoeffs = ArrayList<Array<Float64>>()
        let frameMaxima = ArrayList<Float64>()
        for (mIndex in 0..frameCount) {
            let frameStart = mIndex * n
            for (r in 0..2 * n) {
                let sampleIndex = frameStart + r
                let time = Float64(sampleIndex) / Float64(fs)
                var value = 0.0
                for (tone in this.toneList) {
                    value += tone.valueAt(time)
                }
                signal[r] = value
            }
            let coeffs = Array<Float64>(n, repeat: 0.0)
            for (r in 0..2 * n) {
                let sampleValue = signal[r]
                if (sampleValue == 0.0) {
                    continue
                }
                let row = r * n
                for (k in 0..n) {
                    coeffs[k] = coeffs[k] + sampleValue * basis[row + k]
                }
            }
            var frameMax: Float64 = 0.0
            let scale = 2.0 / Float64(n)
            for (k in 0..n) {
                let coefficient = coeffs[k] * scale
                coeffs[k] = coefficient
                let magnitude = abs(coefficient)
                if (magnitude > frameMax) {
                    frameMax = magnitude
                }
            }
            allCoeffs.add(coeffs)
            frameMaxima.add(frameMax)
        }
        var frameIndex: Int64 = 0
        while (frameIndex < frameCount) {
            let groupEnd = if (frameIndex + BUILDER_GROUP_SIZE < frameCount) {
                frameIndex + BUILDER_GROUP_SIZE
            } else {
                frameCount
            }
            var groupMax: Float64 = 0.0
            for (i in frameIndex..groupEnd) {
                if (frameMaxima[i] > groupMax) {
                    groupMax = frameMaxima[i]
                }
            }
            let groupGainDb = audioGroupGainDb(groupMax)
            for (mIndex in frameIndex..groupEnd) {
                let frameMax = frameMaxima[mIndex]
                let offsetDb = audioFrameOffsetDb(frameMax, groupGainDb)
                let entries = audioQuantizeFrame(allCoeffs[mIndex], frameMax, this.maxBinsValue)
                let hop = mIndex + 1
                let at = Float64(hop) * Float64(n) / Float64(fs)
                frames.add(CosineFrame(at, offsetDb, groupGainDb, hop, entries, n, fs))
            }
            frameIndex = groupEnd
        }
        CodeAudio(
            fs, n, totalSamples, "q9", 0.0, this.peakLimitValue, this.peakThresholdValue,
            this.noiseSeedValue, frames, bands
        )
    }

    /** 构建并序列化为 `<audio>` 片段。 */
    public func toSvg(): String {
        this.build().toSvg()
    }

    private func resolvedSamples(): Int64 {
        if (this.samplesValue > 0) {
            return this.samplesValue
        }
        var endSeconds = 0.0
        for (tone in this.toneList) {
            let end = tone.at + tone.duration
            if (end > endSeconds) {
                endSeconds = end
            }
        }
        for (band in this.bandList) {
            if (!band.knots.isEmpty()) {
                let end = band.knots[band.knots.size - 1].time
                if (end > endSeconds) {
                    endSeconds = end
                }
            }
        }
        if (endSeconds <= 0.0) {
            return 0
        }
        let raw = endSeconds * Float64(this.sampleRateValue)
        if (raw.isNaN() || raw.isInf() || raw > Float64(MAX_AUDIO_SAMPLES)) {
            throw qwenInvalidArgument("音频时长超出允许范围", path: "builder.samples")
        }
        let samples = Int64(ceil(raw - 1.0e-9))
        if (samples < 0) { 0 } else { samples }
    }
}

private func validateBuilderEndSample(sampleRate: Int64, endSeconds: Float64, path: String): Unit {
    if (endSeconds.isNaN() || endSeconds.isInf() || endSeconds < 0.0) {
        throw qwenInvalidArgument("事件结束时间非法", path: path)
    }
    let raw = endSeconds * Float64(sampleRate)
    if (raw.isNaN() || raw.isInf() || raw > Float64(MAX_AUDIO_SAMPLES)) {
        throw qwenInvalidArgument("音频时长超出允许范围", path: path)
    }
}

private func validateToneArgs(
    sampleRate: Int64,
    frequency: Float64,
    at: Float64,
    duration: Float64,
    gainDb: Float64,
    amplitude: Float64,
    path: String
): Unit {
    if (frequency.isNaN() || frequency.isInf() || frequency <= 0.0 ||
        frequency >= Float64(sampleRate) / 2.0) {
        throw qwenInvalidArgument("frequency 必须在 (0, sampleRate/2) 内", path: path)
    }
    if (at.isNaN() || at.isInf() || at < 0.0) {
        throw qwenInvalidArgument("at 必须是非负有限数", path: path)
    }
    if (duration.isNaN() || duration.isInf() || duration <= 0.0) {
        throw qwenInvalidArgument("duration 必须是正有限数", path: path)
    }
    if (amplitude.isNaN() || amplitude.isInf() || amplitude <= 0.0) {
        throw qwenInvalidArgument("amplitude 必须是正有限数", path: path)
    }
    if (gainDb.isNaN() || gainDb.isInf()) {
        throw qwenInvalidArgument("gainDb 必须是有限数", path: path)
    }
}

private func stableSortBuilderKnots(knots: ArrayList<BandKnot>): Unit {
    var i = 0
    while (i < knots.size) {
        var j = i
        while (j > 0) {
            if (knots[j - 1].time <= knots[j].time) {
                break
            }
            let temp = knots[j - 1]
            knots[j - 1] = knots[j]
            knots[j] = temp
            j--
        }
        i++
    }
}
