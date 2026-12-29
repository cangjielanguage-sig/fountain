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

private func dctAudio(body: String): String {
    "<svg xmlns=\"http://www.w3.org/2000/svg\">${body}</svg>"
}

@Test
public class CodeAudioDct_test {
    /** 单帧合成为基函数本身。 */
    @TestCase
    public func singleFrameMatchesBasis(): Unit {
        let svg = dctAudio(
            "<audio data-sr=\"16000\" data-samples=\"8\" data-n=\"4\">" +
            "<cosine at=\"0.00025s\" gainOffsetDb=\"0\" bins=\"0:9\"/>" +
            "</audio>"
        )
        let audio = CodeAudio.parse(svg).getOrThrow()
        let samples = audio.decode(options: AudioDecodeOptions(peakLimit: false))
        @Assert(samples.size == 8)
        for (r in 0..8) {
            @Assert(qwenTestNear(samples[r], codeAudioBasis(r, 0, 4), tolerance: 1.0e-9))
        }
    }

    /** 两帧重叠相加。 */
    @TestCase
    public func twoFramesOverlapAdd(): Unit {
        let svg = dctAudio(
            "<audio data-sr=\"16000\" data-samples=\"12\" data-n=\"4\">" +
            "<cosine at=\"0.00025s\" bins=\"0:9\"/>" +
            "<cosine at=\"0.0005s\" bins=\"0:9\"/>" +
            "</audio>"
        )
        let audio = CodeAudio.parse(svg).getOrThrow()
        let samples = audio.decode(options: AudioDecodeOptions(peakLimit: false))
        @Assert(samples.size == 12)
        for (i in 0..4) {
            @Assert(qwenTestNear(samples[i], codeAudioBasis(i, 0, 4), tolerance: 1.0e-9))
        }
        for (i in 4..8) {
            let expected = codeAudioBasis(i, 0, 4) + codeAudioBasis(i - 4, 0, 4)
            @Assert(qwenTestNear(samples[i], expected, tolerance: 1.0e-9))
        }
        for (i in 8..12) {
            @Assert(qwenTestNear(samples[i], codeAudioBasis(i - 4, 0, 4), tolerance: 1.0e-9))
        }
    }

    /** q9 权重公式与增益分组。 */
    @TestCase
    public func weightFormulaAndGain(): Unit {
        let svg = dctAudio(
            "<audio data-sr=\"16000\" data-samples=\"8\" data-n=\"4\" gainDb=\"13\">" +
            "<cosine at=\"0.00025s\" gainOffsetDb=\"-1\" bins=\"0:-6 1:0\"/>" +
            "</audio>"
        )
        let frame = CodeAudio.parse(svg).getOrThrow().frames()[0]
        let expected = -pow(10.0, 12.0 / 20.0) * (6.0 / 9.0) * (6.0 / 9.0)
        @Assert(qwenTestNear(frame.weight(0), expected, tolerance: 1.0e-9))
        @Assert(frame.weight(1) == 0.0)
        @Assert(frame.weight(3) == 0.0)
    }

    /** 频点中心频率。 */
    @TestCase
    public func binFrequency(): Unit {
        let svg = dctAudio(
            "<audio data-sr=\"16000\" data-samples=\"1024\" data-n=\"512\">" +
            "<cosine at=\"0.032s\" bins=\"21:1\"/>" +
            "</audio>"
        )
        let frame = CodeAudio.parse(svg).getOrThrow().frames()[0]
        @Assert(qwenTestNear(frame.binFrequency(21), 335.9375, tolerance: 1.0e-9))
        @Assert(qwenTestNear(frame.binFrequency(0), 7.8125, tolerance: 1.0e-9))
    }

    /** 背景包络噪声确定性。 */
    @TestCase
    public func deterministicNoise(): Unit {
        let svg = dctAudio(
            "<audio data-sr=\"16000\" data-samples=\"8\" data-n=\"4\">" +
            "<cosine at=\"0.00025s\" bins=\"\"/>" +
            "<band index=\"0\" from=\"1\" to=\"3\" env=\"0:-20 0.01:-20\"/>" +
            "</audio>"
        )
        let audio = CodeAudio.parse(svg).getOrThrow()
        let first = audio.decode()
        let second = audio.decode()
        @Assert(first == second)
        let different = audio.decode(options: AudioDecodeOptions(noiseSeed: 1u64))
        var changed = false
        for (i in 0..first.size) {
            if (first[i] != different[i]) {
                changed = true
            }
        }
        @Assert(changed)
        // 无 <band> 时不引入噪声，全零
        let clean = CodeAudio.parse(dctAudio(
            "<audio data-sr=\"16000\" data-samples=\"8\" data-n=\"4\">" +
            "<cosine at=\"0.00025s\" bins=\"\"/>" +
            "</audio>"
        )).getOrThrow().decode()
        for (sample in clean) {
            @Assert(sample == 0.0)
        }
    }

    /** 峰值限幅开关。 */
    @TestCase
    public func peakLimiting(): Unit {
        let svg = dctAudio(
            "<audio data-sr=\"16000\" data-samples=\"8\" data-n=\"4\" gainDb=\"6\">" +
            "<cosine at=\"0.00025s\" bins=\"0:9\"/>" +
            "</audio>"
        )
        let audio = CodeAudio.parse(svg).getOrThrow()
        let limited = audio.decode(options: AudioDecodeOptions(peakLimit: true, peakThreshold: 0.98))
        let unlimited = audio.decode(options: AudioDecodeOptions(peakLimit: false))
        var limitedMax = 0.0
        var unlimitedMax = 0.0
        for (sample in limited) {
            let value = abs(sample)
            if (value > limitedMax) { limitedMax = value }
        }
        for (sample in unlimited) {
            let value = abs(sample)
            if (value > unlimitedMax) { unlimitedMax = value }
        }
        @Assert(qwenTestNear(limitedMax, 0.98, tolerance: 1.0e-9))
        @Assert(unlimitedMax > 0.98)
    }

    /** WAV 头与样本编码。 */
    @TestCase
    public func wavHeaderAndLength(): Unit {
        let svg = dctAudio("<audio data-sr=\"8000\" data-samples=\"100\" data-n=\"4\"></audio>")
        let audio = CodeAudio.parse(svg).getOrThrow()
        let wav = audio.toWav()
        @Assert(wav.size == 44 + 100 * 2)
        @Assert(wav[0] == b'R' && wav[1] == b'I' && wav[2] == b'F' && wav[3] == b'F')
        @Assert(wav[8] == b'W' && wav[9] == b'A' && wav[10] == b'V' && wav[11] == b'E')
        @Assert(wav[36] == b'd' && wav[37] == b'a' && wav[38] == b't' && wav[39] == b'a')
        let channels = Int64(wav[22]) + Int64(wav[23]) * 256
        @Assert(channels == 1)
        let sampleRate = Int64(wav[24]) + Int64(wav[25]) * 256 + Int64(wav[26]) * 65536
        @Assert(sampleRate == 8000)
        let dataSize = Int64(wav[40]) + Int64(wav[41]) * 256
        @Assert(dataSize == 200)
        @Assert(qwenTestNear(audio.duration(), 100.0 / 8000.0))
    }

    /** WAV 样本值按 signed 16-bit 写入。 */
    @TestCase
    public func wavSampleEncoding(): Unit {
        let samples: Array<Float64> = [1.0, -1.0, 0.0, 0.5]
        let wav = encodeWavBytes(samples, 16000)
        let first = Int64(wav[44]) + Int64(wav[45]) * 256
        @Assert(first == 32767)
        let second = Int64(wav[46]) + Int64(wav[47]) * 256
        @Assert(second == 65536 - 32767)
        let third = Int64(wav[48]) + Int64(wav[49]) * 256
        @Assert(third == 0)
        let fourth = Int64(wav[50]) + Int64(wav[51]) * 256
        @Assert(fourth > 16000 && fourth < 16500)
    }
}
