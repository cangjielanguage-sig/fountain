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
package fountain::f_qwensvg

import std.collection.*
import std.math.*
import std.unittest.*
import std.unittest.testmacro.*

private func reviewAudioSvg(body: String): String {
    "<svg xmlns=\"http://www.w3.org/2000/svg\">${body}</svg>"
}

@Test
public class CodeAudioHardening_test {
    /** #1 解析/构造/编码的音频尺寸上限。 */
    @TestCase
    public func audioSizeLimits(): Unit {
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(reviewAudioSvg("<audio data-samples=\"8000001\"></audio>"))},
            QwenSvgErrorKind.InvalidAudio
        ))
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(reviewAudioSvg("<audio data-n=\"2049\"></audio>"))},
            QwenSvgErrorKind.InvalidAudio
        ))
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(reviewAudioSvg("<audio data-sr=\"192001\"></audio>"))},
            QwenSvgErrorKind.InvalidAudio
        ))
        @Assert(qwenTestExpectKind(
            {=> AudioCodeBuilder(windowN: 2049)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> AudioCodeBuilder(samples: 8000001)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> AudioCodeBuilder(sampleRate: 192001)},
            QwenSvgErrorKind.InvalidArgument
        ))
        let builder = AudioCodeBuilder(sampleRate: 16000, windowN: 16)
        @Assert(qwenTestExpectKind(
            {=> builder.addTone(frequency: 750.0, at: 0.0, duration: 501.0)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.encode(Array<Float64>(), options: CodeAudioEncodeOptions(windowN: 2049))},
            QwenSvgErrorKind.InvalidArgument
        ))
    }

    /** #2 <band index> 0..10 校验与安全解码。 */
    @TestCase
    public func bandIndexValidation(): Unit {
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(reviewAudioSvg(
                "<audio data-samples=\"8\" data-n=\"4\"><band index=\"11\" env=\"0:-20\"/></audio>"
            ))},
            QwenSvgErrorKind.InvalidAudio
        ))
        let bands = StringBuilder()
        for (_ in 0..12) {
            bands.append("<band env=\"0:-20\"/>")
        }
        let autoTwelve = "<audio data-samples=\"8\" data-n=\"4\">${bands.toString()}</audio>"
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(reviewAudioSvg(autoTwelve))},
            QwenSvgErrorKind.InvalidAudio
        ))
        let validBands = StringBuilder()
        for (i in 0..11) {
            validBands.append("<band index=\"${i}\" env=\"0:-20\"/>")
        }
        let validSvg = reviewAudioSvg(
            "<audio data-samples=\"8\" data-n=\"4\">" +
            "<cosine at=\"0.00025s\" bins=\"\"/>${validBands.toString()}</audio>"
        )
        let samples = CodeAudio.parse(validSvg).getOrThrow().decode()
        @Assert(samples.size == 8)
    }

    /** #4 超长整数/极值属性走 InvalidAudio，不泄漏算术异常。 */
    @TestCase
    public func malformedNumbersClassification(): Unit {
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(reviewAudioSvg(
                "<audio data-samples=\"8\" data-n=\"4\"><cosine at=\"0.00025s\" bins=\"99999999999999999999:1\"/></audio>"
            ))},
            QwenSvgErrorKind.InvalidAudio
        ))
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(reviewAudioSvg(
                "<audio data-samples=\"8\" data-n=\"4\"><band index=\"99999999999999999999\" env=\"0:-20\"/></audio>"
            ))},
            QwenSvgErrorKind.InvalidAudio
        ))
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(reviewAudioSvg(
                "<audio data-samples=\"8\" data-n=\"4\"><band index=\"-9223372036854775808\" env=\"0:-20\"/></audio>"
            ))},
            QwenSvgErrorKind.InvalidAudio
        ))
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(reviewAudioSvg(
                "<audio data-samples=\"8\" data-n=\"4\" data-noise-seed=\"18446744073709551616\"></audio>"
            ))},
            QwenSvgErrorKind.InvalidAudio
        ))
    }

    /** #5 帧地址 hopIndex >= 1 与 at 上界。 */
    @TestCase
    public func frameAddressBounds(): Unit {
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(reviewAudioSvg(
                "<audio data-samples=\"32\" data-n=\"16\" data-sr=\"16000\"><cosine at=\"0s\" bins=\"0:1\"/></audio>"
            ))},
            QwenSvgErrorKind.InvalidAudio
        ))
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(reviewAudioSvg(
                "<audio data-samples=\"32\" data-n=\"16\" data-sr=\"16000\"><cosine at=\"1e300s\" bins=\"0:1\"/></audio>"
            ))},
            QwenSvgErrorKind.InvalidAudio
        ))
        let valid = CodeAudio.parse(reviewAudioSvg(
            "<audio data-samples=\"32\" data-n=\"16\" data-sr=\"16000\"><cosine at=\"0.001s\" bins=\"0:1\"/></audio>"
        )).getOrThrow()
        @Assert(valid.frameCount() == 1)
        @Assert(qwenTestNear(valid.frames()[0].at, 0.001))
    }

    /** #3 无损序列化往返：大 seed、极小 peakThreshold、极小负偏移与包络时间。 */
    @TestCase
    public func preciseSerializationRoundTrip(): Unit {
        let builder = AudioCodeBuilder(
            sampleRate: 16000,
            windowN: 16,
            peakThreshold: 1.0e-7,
            noiseSeed: UInt64.Max
        )
            .addTone(frequency: 750.0, at: 0.0, duration: 0.08)
            .addBandNoise(index: 0, knots: [(0.0, -20.0), (1.0e-7, -20.0)])
        let audio = builder.build()
        let parsed = QwenSvgDocument.parse(
            reviewAudioSvg(builder.toSvg())
        ).audio().getOrThrow()
        @Assert(qwenTestNear(parsed.peakThreshold(), 1.0e-7, tolerance: 1.0e-12))
        @Assert(parsed.noiseSeed() == UInt64.Max)
        @Assert(parsed.frameCount() == audio.frameCount())
        @Assert(parsed.bandCount() == 1)
        @Assert(qwenTestNear(parsed.bands()[0].knots()[1].time, 1.0e-7, tolerance: 1.0e-12))

        let entries = ArrayList<AudioBin>()
        entries.add(AudioBin(0, 9))
        let frames = ArrayList<CosineFrame>()
        frames.add(CosineFrame(0.001, -1.0e-7, 0.0, 1, entries, 16, 16000))
        let bands = ArrayList<BandEnvelope>()
        let direct = CodeAudio(16000, 16, 32, "q9", 0.0, true, 0.98, 0u64, frames, bands)
        let parsedDirect = QwenSvgDocument.parse(
            reviewAudioSvg(direct.toSvg())
        ).audio().getOrThrow()
        @Assert(qwenTestNear(parsedDirect.frames()[0].gainOffsetDb, -1.0e-7, tolerance: 1.0e-12))
        @Assert(parsedDirect.frames()[0].gainOffsetDb < 0.0)
        @Assert(qwenTestNear(parsedDirect.frames()[0].at, 0.001, tolerance: 1.0e-12))
    }

    /** #6 构造器与编码器共用的 q9 分组增益/偏移/量化实现。 */
    @TestCase
    public func sharedQuantizationRules(): Unit {
        let coeffs: Array<Float64> = [1.0, -0.36, 0.16, 0.0]
        let entries = audioQuantizeFrame(coeffs, 1.0, 0)
        @Assert(entries.size == 3)
        @Assert(entries[0].bin == 0 && entries[0].q == 9)
        @Assert(entries[1].bin == 1 && entries[1].q == -5)
        @Assert(entries[2].bin == 2 && entries[2].q == 4)
        let top = audioQuantizeFrame(coeffs, 1.0, 2)
        @Assert(top.size == 2)
        @Assert(top[0].bin == 0 && top[1].bin == 1)
        @Assert(qwenTestNear(audioGroupGainDb(0.8), ceil(20.0 * log(0.8) / log(10.0)), tolerance: 1.0e-12))
        @Assert(audioFrameOffsetDb(0.8, audioGroupGainDb(0.8)) <= 0.0)
        @Assert(audioFrameOffsetDb(0.8, -10.0) <= 0.0)
    }
}
