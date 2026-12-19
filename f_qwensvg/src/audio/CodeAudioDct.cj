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

private let QWEN_PI: Float64 = 3.14159265358979323846

/** C-DCT / MDCT 加窗余弦基函数 `ψ(r,k)`（窗内偏移 r ∈ [0,2N)）。 */
internal func codeAudioBasis(r: Int64, k: Int64, n: Int64): Float64 {
    let rf = Float64(r)
    let kf = Float64(k)
    let nf = Float64(n)
    let window = sin(QWEN_PI * (rf + 0.5) / (2.0 * nf))
    let phase = QWEN_PI / nf * (rf + 0.5 + nf / 2.0) * (kf + 0.5)
    window * cos(phase)
}

private let AUDIO_QUANT_EPSILON: Float64 = 1.0e-12

/** 分组基础增益（整数 dB）。 */
internal func audioGroupGainDb(groupMax: Float64): Float64 {
    if (groupMax <= AUDIO_QUANT_EPSILON) {
        0.0
    } else {
        ceil(20.0 * log(groupMax) / log(10.0))
    }
}

/** 帧增益（dB）。 */
internal func audioFrameGainDb(frameMax: Float64): Float64 {
    if (frameMax <= AUDIO_QUANT_EPSILON) {
        0.0
    } else {
        20.0 * log(frameMax) / log(10.0)
    }
}

/** 帧相对分组基础增益的偏移，保证 <= 0。 */
internal func audioFrameOffsetDb(frameMax: Float64, groupGainDb: Float64): Float64 {
    if (frameMax <= AUDIO_QUANT_EPSILON) {
        0.0
    } else {
        let offset = audioFrameGainDb(frameMax) - groupGainDb
        if (offset > 0.0) { 0.0 } else { offset }
    }
}

/** 以帧最大系数为基准的 q9 量化与 maxBins 选峰。 */
internal func audioQuantizeFrame(
    coefficients: Array<Float64>,
    frameMax: Float64,
    maxBins: Int64
): ArrayList<AudioBin> {
    let entries = ArrayList<AudioBin>()
    let n = coefficients.size
    if (frameMax <= AUDIO_QUANT_EPSILON) {
        return entries
    }
    let qArray = Array<Int64>(n, repeat: 0)
    let candidates = ArrayList<Int64>()
    for (k in 0..n) {
        let magnitude = abs(coefficients[k])
        if (magnitude <= 0.0) {
            continue
        }
        let ratio = magnitude / frameMax
        var qMagnitude = Int64(round(9.0 * sqrt(ratio)))
        if (qMagnitude > 9) { qMagnitude = 9 }
        if (qMagnitude <= 0) {
            continue
        }
        let signedQ = if (coefficients[k] < 0.0) { -qMagnitude } else { qMagnitude }
        qArray[k] = signedQ
        candidates.add(k)
    }
    if (maxBins > 0 && candidates.size > maxBins) {
        for (i in 0..maxBins) {
            var bestIndex = i
            var bestMagnitude = abs(coefficients[candidates[i]])
            for (j in i + 1..candidates.size) {
                let magnitude = abs(coefficients[candidates[j]])
                if (magnitude > bestMagnitude) {
                    bestMagnitude = magnitude
                    bestIndex = j
                }
            }
            if (bestIndex != i) {
                let temp = candidates[i]
                candidates[i] = candidates[bestIndex]
                candidates[bestIndex] = temp
            }
        }
        for (i in maxBins..candidates.size) {
            qArray[candidates[i]] = 0
        }
    }
    for (k in 0..n) {
        if (qArray[k] != 0) {
            entries.add(AudioBin(k, qArray[k]))
        }
    }
    entries
}

private class NoiseRng {
    private var state: UInt64

    init(seed: UInt64) {
        this.state = seed & 0xFFFFFFFFu64
    }

    func nextSigned(): Float64 {
        this.state = (this.state * 1664525u64 + 1013904223u64) & 0xFFFFFFFFu64
        let masked = (this.state >> 8) & 0xFFFFFFu64
        Float64(Int64(masked)) / 8388607.5 - 1.0
    }
}

private func addFrameBasis(
    buffer: Array<Float64>,
    start: Int64,
    n: Int64,
    bin: Int64,
    weight: Float64
): Unit {
    if (weight == 0.0) {
        return
    }
    for (r in 0..2 * n) {
        let index = start + r
        if (index < 0 || index >= buffer.size) {
            continue
        }
        buffer[index] = buffer[index] + codeAudioBasis(r, bin, n) * weight
    }
}

private func bandRange(band: BandEnvelope, n: Int64): Array<Int64> {
    var low: Int64 = 0
    var high: Int64 = 0
    match ((band.fromBin, band.toBin)) {
        case (Some(from), Some(to)) =>
            low = from
            high = to
        case (Some(from), None) =>
            low = from
            high = n
        case (None, Some(to)) =>
            low = 0
            high = to
        case (None, None) =>
            var idx = band.index
            if (idx < 0) { idx = 0 }
            if (idx > 10) { idx = 10 }
            low = Int64(floor(Float64(idx) * Float64(n) / 11.0))
            high = Int64(floor(Float64(idx + 1) * Float64(n) / 11.0))
    }
    if (low < 0) { low = 0 }
    if (low > n) { low = n }
    if (high < 0) { high = 0 }
    if (high > n) { high = n }
    if (high < low) { high = low }
    [low, high]
}

internal func decodeCodeAudio(audio: CodeAudio, options: AudioDecodeOptions): Array<Float64> {
    let n = audio.windowN()
    if (n <= 0 || n > MAX_AUDIO_WINDOW_N) {
        throw qwenInvalidArgument("windowN 超出允许范围", path: "audio.decode.windowN")
    }
    let length = audio.effectiveSamples()
    if (length < 0 || length > MAX_AUDIO_SAMPLES) {
        throw qwenInvalidArgument("采样点数超出允许范围", path: "audio.decode.samples")
    }
    let inferred = audio.inferredSamples()
    let bufferLength = if (inferred > length) { inferred } else { length }
    if (bufferLength > MAX_AUDIO_SAMPLES + 2 * MAX_AUDIO_WINDOW_N) {
        throw qwenInvalidArgument("解码缓冲超出允许范围", path: "audio.decode.samples")
    }
    let buffer = Array<Float64>(bufferLength, repeat: 0.0)
    let rng = NoiseRng(options.noiseSeed)
    for (frame in audio.frameList) {
        let start = (frame.hopIndex - 1) * n
        for (entry in frame.entries()) {
            if (entry.q == 0) {
                continue
            }
            let weight = frame.weight(entry.bin)
            addFrameBasis(buffer, start, n, entry.bin, weight)
        }
        for (band in audio.bandList) {
            let range = bandRange(band, n)
            let low = range[0]
            let high = range[1]
            if (low >= high) {
                continue
            }
            let amplitude = pow(10.0, band.dbAt(frame.at) / 20.0)
            for (bin in low..high) {
                if (frame.qOf(bin) != 0) {
                    continue
                }
                let random = rng.nextSigned()
                addFrameBasis(buffer, start, n, bin, random * amplitude)
            }
        }
    }
    let output = Array<Float64>(length, repeat: 0.0)
    var maxAbs = 0.0
    for (i in 0..length) {
        let value = if (i < buffer.size) { buffer[i] } else { 0.0 }
        output[i] = value
        let magnitude = abs(value)
        if (magnitude > maxAbs) {
            maxAbs = magnitude
        }
    }
    if (options.peakLimit && maxAbs > options.peakThreshold && maxAbs > 0.0) {
        let scale = options.peakThreshold / maxAbs
        for (i in 0..length) {
            output[i] = output[i] * scale
        }
    }
    output
}

private func writeU16LE(buffer: Array<Byte>, offset: Int64, value: UInt16): Unit {
    let raw = Int64(value)
    buffer[offset] = UInt8(raw & 0xFF)
    buffer[offset + 1] = UInt8((raw >> 8) & 0xFF)
}

private func writeU32LE(buffer: Array<Byte>, offset: Int64, value: UInt32): Unit {
    let raw = Int64(value)
    buffer[offset] = UInt8(raw & 0xFF)
    buffer[offset + 1] = UInt8((raw >> 8) & 0xFF)
    buffer[offset + 2] = UInt8((raw >> 16) & 0xFF)
    buffer[offset + 3] = UInt8((raw >> 24) & 0xFF)
}

private func writeAsciiBytes(buffer: Array<Byte>, offset: Int64, text: String): Unit {
    for (i in 0..text.size) {
        buffer[offset + i] = text[i]
    }
}

internal func encodeWavBytes(samples: Array<Float64>, sampleRate: Int64): Array<Byte> {
    if (samples.size > MAX_AUDIO_SAMPLES) {
        throw qwenInvalidArgument("WAV 采样数超出允许范围", path: "audio.wav.samples")
    }
    let dataSize = samples.size * 2
    let total = 44 + dataSize
    let buffer = Array<Byte>(total, repeat: 0)
    writeAsciiBytes(buffer, 0, "RIFF")
    writeU32LE(buffer, 4, UInt32(36 + dataSize))
    writeAsciiBytes(buffer, 8, "WAVE")
    writeAsciiBytes(buffer, 12, "fmt ")
    writeU32LE(buffer, 16, 16u32)
    writeU16LE(buffer, 20, 1u16)
    writeU16LE(buffer, 22, 1u16)
    writeU32LE(buffer, 24, UInt32(sampleRate))
    writeU32LE(buffer, 28, UInt32(sampleRate * 2))
    writeU16LE(buffer, 32, 2u16)
    writeU16LE(buffer, 34, 16u16)
    writeAsciiBytes(buffer, 36, "data")
    writeU32LE(buffer, 40, UInt32(dataSize))
    for (i in 0..samples.size) {
        let clamped = qwenClampFloat(samples[i], -1.0, 1.0)
        var value = Int64(round(clamped * 32767.0))
        if (value < -32768) {
            value = -32768
        }
        if (value > 32767) {
            value = 32767
        }
        let raw = if (value < 0) { value + 65536 } else { value }
        buffer[44 + i * 2] = UInt8(raw & 0xFF)
        buffer[44 + i * 2 + 1] = UInt8((raw >> 8) & 0xFF)
    }
    buffer
}

internal func encodeCodeAudio(
    samples: Array<Float64>,
    sampleRate: Int64,
    options: CodeAudioEncodeOptions
): CodeAudio {
    if (sampleRate <= 0 || sampleRate > MAX_AUDIO_SAMPLE_RATE) {
        throw qwenInvalidArgument("采样率超出允许范围", path: "audio.encode.sampleRate")
    }
    if (options.windowN <= 0 || options.windowN > MAX_AUDIO_WINDOW_N) {
        throw qwenInvalidArgument("windowN 超出允许范围", path: "audio.encode.windowN")
    }
    if (samples.size > MAX_AUDIO_SAMPLES) {
        throw qwenInvalidArgument("采样数超出允许范围", path: "audio.encode.samples")
    }
    for (index in 0..samples.size) {
        let value = samples[index]
        if (value.isNaN() || value.isInf()) {
            throw qwenInvalidArgument("采样包含非有限值", path: "audio.encode.samples[${index}]")
        }
    }
    let n = options.windowN
    let frames = ArrayList<CosineFrame>()
    let bands = ArrayList<BandEnvelope>()
    if (samples.isEmpty()) {
        return CodeAudio(sampleRate, n, 0, "q9", 0.0, true, 0.98, 0u64, frames, bands)
    }
    let numFrames = (samples.size + n - 1) / n
    let windows = Array<Float64>(2 * n, repeat: 0.0)
    for (r in 0..2 * n) {
        windows[r] = sin(QWEN_PI * (Float64(r) + 0.5) / (2.0 * Float64(n)))
    }
    let allCoeffs = ArrayList<Array<Float64>>()
    let frameMaxSamples = ArrayList<Float64>()
    for (m in 1..numFrames + 1) {
        let start = (m - 1) * n
        let coeffs = Array<Float64>(n, repeat: 0.0)
        var frameMax: Float64 = 0.0
        for (k in 0..n) {
            var sum = 0.0
            for (r in 0..2 * n) {
                let sampleIndex = start + r
                if (sampleIndex >= samples.size) {
                    break
                }
                let phase = QWEN_PI / Float64(n) * (Float64(r) + 0.5 + Float64(n) / 2.0) * (Float64(k) + 0.5)
                sum += samples[sampleIndex] * windows[r] * cos(phase)
            }
            let coefficient = (2.0 / Float64(n)) * sum
            coeffs[k] = coefficient
            let magnitude = abs(coefficient)
            if (magnitude > frameMax) {
                frameMax = magnitude
            }
        }
        allCoeffs.add(coeffs)
        frameMaxSamples.add(frameMax)
    }
    let groupSize = options.groupSize
    var frameIndex: Int64 = 0
    while (frameIndex < numFrames) {
        let groupEnd = if (frameIndex + groupSize < numFrames) { frameIndex + groupSize } else { numFrames }
        var groupMax: Float64 = 0.0
        for (i in frameIndex..groupEnd) {
            if (frameMaxSamples[i] > groupMax) {
                groupMax = frameMaxSamples[i]
            }
        }
        let groupGainDb = audioGroupGainDb(groupMax)
        for (mIndex in frameIndex..groupEnd) {
            let coeffs = allCoeffs[mIndex]
            let frameMax = frameMaxSamples[mIndex]
            let offsetDb = audioFrameOffsetDb(frameMax, groupGainDb)
            let entries = audioQuantizeFrame(coeffs, frameMax, options.maxBins)
            let hop = mIndex + 1
            let at = Float64(hop) * Float64(n) / Float64(sampleRate)
            frames.add(CosineFrame(at, offsetDb, groupGainDb, hop, entries, n, sampleRate))
        }
        frameIndex = groupEnd
    }
    CodeAudio(sampleRate, n, samples.size, "q9", 0.0, true, 0.98, 0u64, frames, bands)
}
