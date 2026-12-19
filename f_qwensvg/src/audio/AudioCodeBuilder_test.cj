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

import std.unittest.*
import std.unittest.testmacro.*
import std.math.*
import fountain::f_qwensvg.base.*

private let BUILDER_FS: Int64 = 16000
private let BUILDER_N: Int64 = 16

private func builderTone(
    frequency!: Float64,
    amplitude!: Float64 = 1.0,
    gainDb!: Float64 = 0.0
): AudioCodeBuilder {
    AudioCodeBuilder(sampleRate: BUILDER_FS, windowN: BUILDER_N, maxBins: 0)
        .addTone(frequency: frequency, at: 0.0, duration: 0.08, gainDb: gainDb, amplitude: amplitude)
}

private func sineCorrelation(
    samples: Array<Float64>,
    frequency: Float64,
    startIndex: Int64,
    endIndex: Int64
): Float64 {
    var dot = 0.0
    var normSignal = 0.0
    var normSine = 0.0
    for (i in startIndex..endIndex) {
        let t = Float64(i) / Float64(BUILDER_FS)
        let reference = sin(2.0 * 3.14159265358979323846 * frequency * t)
        dot += samples[i] * reference
        normSignal += samples[i] * samples[i]
        normSine += reference * reference
    }
    if (normSignal <= 0.0 || normSine <= 0.0) {
        return 0.0
    }
    dot / sqrt(normSignal * normSine)
}

private func rmsOf(samples: Array<Float64>): Float64 {
    if (samples.isEmpty()) {
        return 0.0
    }
    var sum = 0.0
    for (value in samples) {
        sum += value * value
    }
    sqrt(sum / Float64(samples.size))
}

@Test
public class AudioCodeBuilder_test {
    /** 默认参数与空构建。 */
    @TestCase
    public func defaultEmptyBuild(): Unit {
        let audio = AudioCodeBuilder().build()
        @Assert(audio.sampleRate() == 16000)
        @Assert(audio.windowN() == 512)
        @Assert(audio.declaredSamples() == 0)
        @Assert(audio.frameCount() == 0)
        @Assert(audio.bandCount() == 0)
    }

    /** 非法构造与 add 参数被拒绝。 */
    @TestCase
    public func rejectsInvalidArguments(): Unit {
        @Assert(qwenTestExpectKind(
            {=> AudioCodeBuilder(windowN: 0)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> AudioCodeBuilder(sampleRate: 0)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> AudioCodeBuilder(maxBins: -1)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> AudioCodeBuilder(peakThreshold: 0.0)},
            QwenSvgErrorKind.InvalidArgument
        ))
        let builder = AudioCodeBuilder(sampleRate: BUILDER_FS, windowN: BUILDER_N)
        @Assert(qwenTestExpectKind(
            {=> builder.addTone(frequency: 9000.0, at: 0.0, duration: 0.1)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> builder.addTone(frequency: 440.0, at: -1.0, duration: 0.1)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> builder.addTone(frequency: 440.0, at: 0.0, duration: 0.0)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> builder.addTone(frequency: 440.0, at: 0.0, duration: 0.1, amplitude: 0.0)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> builder.addChord(frequencies: Array<Float64>(), at: 0.0, duration: 0.1)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> builder.addBandNoise(index: 11, knots: [(0.0, -20.0)])},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> builder.addBandNoise(index: 0, knots: Array<(Float64, Float64)>())},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> builder.addBandNoise(index: 0, knots: [(0.0, -20.0)], fromBin: 5, toBin: 2)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> builder.addBandNoise(index: 0, knots: [(-1.0, -20.0)])},
            QwenSvgErrorKind.InvalidArgument
        ))
    }

    /** 单音调落在目标频点且可解码为对应正弦。 */
    @TestCase
    public func singleToneProjectsToTargetBin(): Unit {
        let audio = builderTone(frequency: 750.0).build()
        @Assert(audio.declaredSamples() == 1280)
        @Assert(audio.frameCount() > 0)
        var foundTarget = false
        for (frame in audio.frames()) {
            for (entry in frame.entries()) {
                if (entry.bin == 1 && entry.q != 0) {
                    foundTarget = true
                }
            }
        }
        @Assert(foundTarget)
        let samples = audio.decode(options: AudioDecodeOptions(peakLimit: false))
        @Assert(samples.size == 1280)
        let correlation = sineCorrelation(samples, 750.0, 160, 1120)
        @Assert(abs(correlation) > 0.85)
        @Assert(rmsOf(samples) > 0.05)
    }

    /** 和弦包含多个频率成分。 */
    @TestCase
    public func chordContainsAllComponents(): Unit {
        let audio = AudioCodeBuilder(sampleRate: BUILDER_FS, windowN: BUILDER_N, maxBins: 0)
            .addChord(frequencies: [250.0, 2750.0], at: 0.0, duration: 0.1)
            .build()
        @Assert(audio.declaredSamples() == 1600)
        var jointFrame = false
        for (frame in audio.frames()) {
            var hasLow = false
            var hasHigh = false
            for (entry in frame.entries()) {
                if (entry.bin == 0 && entry.q != 0) {
                    hasLow = true
                }
                if (entry.bin == 5 && entry.q != 0) {
                    hasHigh = true
                }
            }
            if (hasLow && hasHigh) {
                jointFrame = true
            }
        }
        @Assert(jointFrame)
        let samples = audio.decode(options: AudioDecodeOptions(peakLimit: false))
        let lowCorrelation = sineCorrelation(samples, 250.0, 160, 1440)
        let highCorrelation = sineCorrelation(samples, 2750.0, 160, 1440)
        @Assert(abs(lowCorrelation) > 0.5)
        @Assert(abs(highCorrelation) > 0.5)
    }

    /** 增益与幅度显著改变解码电平。 */
    @TestCase
    public func amplitudeAndGainAffectLevel(): Unit {
        let loud = builderTone(frequency: 750.0, amplitude: 1.0, gainDb: 0.0).build()
            .decode(options: AudioDecodeOptions(peakLimit: false))
        let quiet = builderTone(frequency: 750.0, amplitude: 0.5, gainDb: -6.0).build()
            .decode(options: AudioDecodeOptions(peakLimit: false))
        let loudRms = rmsOf(loud)
        let quietRms = rmsOf(quiet)
        @Assert(loudRms > 0.1)
        let ratio = quietRms / loudRms
        @Assert(ratio < 0.35)
        @Assert(ratio > 0.15)
    }

    /** 重复构建与序列化确定。 */
    @TestCase
    public func repeatedBuildIsDeterministic(): Unit {
        let builder = builderTone(frequency: 750.0)
        let first = builder.build()
        let second = builder.build()
        let firstSamples = first.decode(options: AudioDecodeOptions(peakLimit: false))
        let secondSamples = second.decode(options: AudioDecodeOptions(peakLimit: false))
        @Assert(firstSamples == secondSamples)
        @Assert(builder.toSvg() == first.toSvg())
        @Assert(second.toSvg() == first.toSvg())
    }

    /** 仅频带噪声：推断时长、生成帧并确定性解码。 */
    @TestCase
    public func bandNoiseOnly(): Unit {
        let builder = AudioCodeBuilder(sampleRate: BUILDER_FS, windowN: BUILDER_N)
            .addBandNoise(index: 0, knots: [(0.0, -20.0), (0.04, -20.0)])
        let first = builder.build()
        @Assert(first.declaredSamples() == 640)
        @Assert(first.frameCount() > 0)
        @Assert(first.bandCount() == 1)
        let samples = first.decode()
        @Assert(samples.size == 640)
        var nonZero = false
        for (value in samples) {
            if (value != 0.0) {
                nonZero = true
            }
        }
        @Assert(nonZero)
        let second = builder.build()
        @Assert(first.decode() == second.decode())
    }

    /** 频带 from / to 边界保留并往返解析。 */
    @TestCase
    public func bandBoundsRoundTrip(): Unit {
        let builder = AudioCodeBuilder(sampleRate: BUILDER_FS, windowN: BUILDER_N)
            .addBandNoise(index: 3, knots: [(0.0, -30.0), (0.02, -30.0)], fromBin: 2, toBin: 5)
        let audio = builder.build()
        let fragment = builder.toSvg()
        @Assert(fragment.contains("from=\"2\""))
        @Assert(fragment.contains("to=\"5\""))
        let wrapped = "<svg xmlns=\"http://www.w3.org/2000/svg\">${fragment}</svg>"
        let parsed = CodeAudio.parse(wrapped).getOrThrow()
        @Assert(parsed.bandCount() == 1)
        @Assert(parsed.bands()[0].knots().size == 2)
        @Assert(parsed.declaredSamples() == audio.declaredSamples())
    }

    /** 音调 + 频带噪声一起序列化往返，显式 samples 优先。 */
    @TestCase
    public func combinedSerializationRoundTrip(): Unit {
        let builder = AudioCodeBuilder(sampleRate: BUILDER_FS, windowN: BUILDER_N)
            .addTone(frequency: 750.0, at: 0.0, duration: 0.05)
            .addBandNoise(index: 0, knots: [(0.0, -30.0), (0.08, -30.0)])
        let audio = builder.build()
        @Assert(audio.declaredSamples() == 1280)
        let fragment = builder.toSvg()
        @Assert(fragment == audio.toSvg())
        let wrapped = "<svg xmlns=\"http://www.w3.org/2000/svg\">${fragment}</svg>"
        let parsed = CodeAudio.parse(wrapped).getOrThrow()
        @Assert(parsed.sampleRate() == audio.sampleRate())
        @Assert(parsed.windowN() == audio.windowN())
        @Assert(parsed.declaredSamples() == audio.declaredSamples())
        @Assert(parsed.frameCount() == audio.frameCount())
        @Assert(parsed.bandCount() == audio.bandCount())
        let explicit = AudioCodeBuilder(samples: 1000).build()
        @Assert(explicit.declaredSamples() == 1000)
    }

    /** maxBins 截断每帧保留的频点数，且截断确实改变多频点输入。 */
    @TestCase
    public func maxBinsTruncatesEntries(): Unit {
        let truncated = AudioCodeBuilder(sampleRate: BUILDER_FS, windowN: BUILDER_N, maxBins: 1)
            .addChord(frequencies: [250.0, 2750.0], at: 0.0, duration: 0.1)
            .build()
        @Assert(truncated.frameCount() > 0)
        for (frame in truncated.frames()) {
            @Assert(frame.entries().size <= 1)
        }
        let full = AudioCodeBuilder(sampleRate: BUILDER_FS, windowN: BUILDER_N, maxBins: 0)
            .addChord(frequencies: [250.0, 2750.0], at: 0.0, duration: 0.1)
            .build()
        var hasMultiple = false
        for (frame in full.frames()) {
            if (frame.entries().size > 1) {
                hasMultiple = true
            }
        }
        @Assert(hasMultiple)
    }

    /** 16 帧分组增益：baseGainDb 为整数上取整，帧偏移不大于 0，同组共享。 */
    @TestCase
    public func groupGainOffsetNonPositive(): Unit {
        let audio = AudioCodeBuilder(sampleRate: BUILDER_FS, windowN: BUILDER_N, maxBins: 0)
            .addTone(frequency: 750.0, at: 0.0, duration: 0.4)
            .build()
        @Assert(audio.frameCount() == 400)
        let frames = audio.frames()
        for (frame in frames) {
            @Assert(qwenTestNear(frame.baseGainDb, ceil(frame.baseGainDb), tolerance: 1.0e-9))
            @Assert(frame.gainOffsetDb <= 0.0)
        }
        let firstGroupGain = frames[0].baseGainDb
        for (i in 0..16) {
            @Assert(frames[i].baseGainDb == firstGroupGain)
        }
    }
}
