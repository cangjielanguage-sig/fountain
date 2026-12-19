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
import std.unittest.*
import std.unittest.testmacro.*
import std.math.*
import fountain::f_qwensvg.base.*

@Test
public class CodeAudioEncode_test {
    /** MDCT 编码与解码往返。 */
    @TestCase
    public func encodeDecodeRoundTrip(): Unit {
        let n: Int64 = 16
        let k: Int64 = 3
        let samples = Array<Float64>(2 * n, repeat: 0.0)
        for (r in 0..2 * n) {
            samples[r] = codeAudioBasis(r, k, n) * 0.8
        }
        let code = CodeAudio.encode(
            samples,
            sampleRate: 16000,
            options: CodeAudioEncodeOptions(windowN: n, maxBins: 0)
        )
        @Assert(code.sampleRate() == 16000)
        @Assert(code.windowN() == n)
        @Assert(code.declaredSamples() == samples.size)
        @Assert(code.frameCount() == 2)
        let firstFrame = code.frames()[0]
        let entries = firstFrame.entries()
        @Assert(entries.size >= 1)
        var foundBin = false
        for (entry in entries) {
            if (entry.bin == k) {
                foundBin = true
                @Assert(entry.q == 9 || entry.q == -9)
            }
        }
        @Assert(foundBin)
        @Assert(qwenTestNear(firstFrame.baseGainDb, ceil(firstFrame.baseGainDb)))
        @Assert(firstFrame.gainOffsetDb <= 1.0e-9)
        let decoded = code.decode(options: AudioDecodeOptions(peakLimit: false))
        @Assert(decoded.size == samples.size)
        var maxError = 0.0
        for (i in 0..samples.size) {
            let error = abs(decoded[i] - samples[i])
            if (error > maxError) {
                maxError = error
            }
        }
        @Assert(maxError < 0.12)
    }

    /** maxBins 限制每帧频点数。 */
    @TestCase
    public func maxBinsLimitsEntries(): Unit {
        let n: Int64 = 16
        let samples = Array<Float64>(2 * n, {i => if (i % 2 == 0) { 0.3 } else { -0.2 }})
        let code = CodeAudio.encode(
            samples,
            sampleRate: 16000,
            options: CodeAudioEncodeOptions(windowN: n, maxBins: 2)
        )
        for (frame in code.frames()) {
            @Assert(frame.entries().size <= 2)
        }
    }

    /** 连续频点打包为每段最多 16 个系数。 */
    @TestCase
    public func packsContiguousBins(): Unit {
        let entries = ArrayList<AudioBin>()
        entries.add(AudioBin(20, 4))
        entries.add(AudioBin(7, 3))
        entries.add(AudioBin(5, 1))
        entries.add(AudioBin(6, 2))
        @Assert(packBinsText(entries) == "5:1,2,3 20:4")
        let longEntries = ArrayList<AudioBin>()
        for (i in 0..20) {
            longEntries.add(AudioBin(i, 1))
        }
        let packed = packBinsText(longEntries)
        let runs = packed.split(" ")
        @Assert(runs.size == 2)
        let firstParts = runs[0].split(":")
        @Assert(firstParts[0] == "0")
        @Assert(firstParts[1].split(",").size == 16)
        let secondParts = runs[1].split(":")
        @Assert(secondParts[0] == "16")
        @Assert(secondParts[1].split(",").size == 4)
    }

    /** 编码结果序列化为 <audio> 并可重新解析与解码。 */
    @TestCase
    public func serializedRoundTrip(): Unit {
        let n: Int64 = 16
        let samples = Array<Float64>(2 * n, repeat: 0.0)
        for (r in 0..2 * n) {
            samples[r] = codeAudioBasis(r, 3, n) * 0.8
        }
        let code = CodeAudio.encode(
            samples,
            sampleRate: 16000,
            options: CodeAudioEncodeOptions(windowN: n)
        )
        let fragment = code.toSvg()
        @Assert(fragment.startsWith("<audio"))
        @Assert(fragment.contains("data-sr=\"16000\""))
        @Assert(fragment.contains("data-samples=\"32\""))
        @Assert(fragment.contains("data-n=\"16\""))
        @Assert(fragment.contains("data-profile=\"q9\""))
        @Assert(fragment.contains("<cosine"))
        let wrapped = "<svg xmlns=\"http://www.w3.org/2000/svg\">${fragment}</svg>"
        let parsed = CodeAudio.parse(wrapped).getOrThrow()
        @Assert(parsed.sampleRate() == 16000)
        @Assert(parsed.windowN() == n)
        @Assert(parsed.declaredSamples() == samples.size)
        @Assert(parsed.frameCount() == code.frameCount())
        let decoded = parsed.decode(options: AudioDecodeOptions(peakLimit: false))
        var maxError = 0.0
        for (i in 0..samples.size) {
            let error = abs(decoded[i] - samples[i])
            if (error > maxError) {
                maxError = error
            }
        }
        @Assert(maxError < 0.12)
    }

    /** 空输入与非法输入。 */
    @TestCase
    public func handlesEmptyAndInvalid(): Unit {
        let empty = CodeAudio.encode(Array<Float64>())
        @Assert(empty.frameCount() == 0)
        @Assert(empty.declaredSamples() == 0)
        let bad = Array<Float64>(4, {i => if (i == 0) { Float64.NaN } else { 0.0 }})
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.encode(bad)},
            QwenSvgErrorKind.InvalidArgument
        ))
    }
}
