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

private func audioSvg(audioBody: String): String {
    "<svg xmlns=\"http://www.w3.org/2000/svg\">${audioBody}</svg>"
}

@Test
public class CodeAudioParser_test {
    /** 规范属性与别名解析。 */
    @TestCase
    public func parsesAliasesAndDefaults(): Unit {
        let svg = audioSvg(
            "<audio data-sr=\"16000\" data-samples=\"1024\" data-n=\"512\" gainDb=\"-3\" peakLimit=\"false\">" +
            "<cosine at=\"32ms\" gain-offset-db=\"6\" bins=\"1:4,-9\"/>" +
            "<band band=\"0\" points=\"0:-60 0.5:-40\"/>" +
            "</audio>"
        )
        let audio = CodeAudio.parse(svg).getOrThrow()
        @Assert(audio.sampleRate() == 16000)
        @Assert(audio.declaredSamples() == 1024)
        @Assert(audio.windowN() == 512)
        @Assert(audio.profile() == "q9")
        @Assert(!audio.peakLimit())
        @Assert(qwenTestNear(audio.baseGainDb(), -3.0))
        @Assert(audio.frameCount() == 1)
        let frame = audio.frames()[0]
        @Assert(qwenTestNear(frame.at, 0.032))
        @Assert(qwenTestNear(frame.gainOffsetDb, 6.0))
        @Assert(qwenTestNear(frame.baseGainDb, -3.0))
        let entries = frame.entries()
        @Assert(entries.size == 2)
        @Assert(entries[0].bin == 1 && entries[0].q == 4)
        @Assert(entries[1].bin == 2 && entries[1].q == -9)
        @Assert(qwenTestNear(frame.weight(1), pow(10.0, 3.0 / 20.0) * (4.0 / 9.0) * (4.0 / 9.0)))
        let bands = audio.bands()
        @Assert(bands.size == 1)
        @Assert(bands[0].index == 0)
        @Assert(qwenTestNear(bands[0].dbAt(0.25), -50.0))
    }

    /** 默认配置与未声明采样点时由帧推断。 */
    @TestCase
    public func defaultsAndInference(): Unit {
        let svg = audioSvg("<audio><cosine at=\"0.032s\" bins=\"0:1\"/></audio>")
        let audio = CodeAudio.parse(svg).getOrThrow()
        @Assert(audio.sampleRate() == 16000)
        @Assert(audio.windowN() == 512)
        @Assert(audio.declaredSamples() == 0)
        @Assert(audio.profile() == "q9")
        @Assert(audio.peakLimit())
        @Assert(qwenTestNear(audio.peakThreshold(), 0.98))
        @Assert(audio.noiseSeed() == 0u64)
        // hopIndex = 1 → 起点 0，覆盖 2N = 1024
        @Assert(audio.decode().size == 1024)
    }

    /** 多段 bins 解析并排序。 */
    @TestCase
    public func parsesMultipleBinRuns(): Unit {
        let bins = parseBinsText("5:9,-3 0:1 6:-4,5", 512, "test")
        @Assert(bins.size == 4)
        @Assert(bins[0].bin == 0 && bins[0].q == 1)
        @Assert(bins[1].bin == 5 && bins[1].q == 9)
        @Assert(bins[2].bin == 6 && bins[2].q == -4)
        @Assert(bins[3].bin == 7 && bins[3].q == 5)
        let mixed = parseBinsText("5:9,-3;0:1", 512, "test")
        @Assert(mixed.size == 3)
    }

    /** bins 校验：系数越界 / 频点越界 / 超过 16 个系数。 */
    @TestCase
    public func rejectsInvalidBins(): Unit {
        @Assert(qwenTestExpectKind({=> parseBinsText("0:10", 512, "t")}, QwenSvgErrorKind.InvalidAudio))
        @Assert(qwenTestExpectKind({=> parseBinsText("-1:1", 512, "t")}, QwenSvgErrorKind.InvalidAudio))
        @Assert(qwenTestExpectKind({=> parseBinsText("512:1", 512, "t")}, QwenSvgErrorKind.InvalidAudio))
        let tooMany = "0:" + "1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1"
        @Assert(qwenTestExpectKind({=> parseBinsText(tooMany, 512, "t")}, QwenSvgErrorKind.InvalidAudio))
        @Assert(qwenTestExpectKind({=> parseBinsText("0:abc", 512, "t")}, QwenSvgErrorKind.InvalidAudio))
    }

    /** 非法音频配置抛 InvalidAudio。 */
    @TestCase
    public func rejectsInvalidConfigs(): Unit {
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(audioSvg("<audio data-n=\"0\"></audio>"))},
            QwenSvgErrorKind.InvalidAudio
        ))
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(audioSvg("<audio data-profile=\"q12\"></audio>"))},
            QwenSvgErrorKind.InvalidAudio
        ))
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(audioSvg("<audio><cosine at=\"x\" bins=\"0:1\"/></audio>"))},
            QwenSvgErrorKind.InvalidAudio
        ))
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(audioSvg("<audio data-sr=\"0\"></audio>"))},
            QwenSvgErrorKind.InvalidAudio
        ))
        @Assert(qwenTestExpectKind(
            {=> CodeAudio.parse(audioSvg("<audio><band index=\"0\" env=\"abc\"/></audio>"))},
            QwenSvgErrorKind.InvalidAudio
        ))
    }

    /** 帧所在分组的 gainDb 覆盖音频基础增益。 */
    @TestCase
    public func groupGainInheritance(): Unit {
        let svg = audioSvg(
            "<audio gainDb=\"2\">" +
            "<cosine at=\"0.032s\" bins=\"0:1\"/>" +
            "<g gainDb=\"-13\"><cosine at=\"0.032s\" bins=\"0:1\"/></g>" +
            "</audio>"
        )
        let audio = CodeAudio.parse(svg).getOrThrow()
        @Assert(qwenTestNear(audio.frames()[0].baseGainDb, 2.0))
        @Assert(qwenTestNear(audio.frames()[1].baseGainDb, -13.0))
    }

    /** 包络插值与端点外推。 */
    @TestCase
    public func bandEnvelopeInterpolation(): Unit {
        let svg = audioSvg("<audio><band index=\"2\" env=\"0.5:-40 1.5:-20\"/></audio>")
        let band = CodeAudio.parse(svg).getOrThrow().bands()[0]
        @Assert(band.index == 2)
        @Assert(qwenTestNear(band.dbAt(0.0), -40.0))
        @Assert(qwenTestNear(band.dbAt(0.5), -40.0))
        @Assert(qwenTestNear(band.dbAt(1.0), -30.0))
        @Assert(qwenTestNear(band.dbAt(1.5), -20.0))
        @Assert(qwenTestNear(band.dbAt(2.0), -20.0))
    }

    /** 序列化可重新解析。 */
    @TestCase
    public func serializationRoundTrip(): Unit {
        let svg = audioSvg(
            "<audio data-sr=\"8000\" data-samples=\"16\" data-n=\"4\">" +
            "<g gainDb=\"-3\"><cosine at=\"0.0005s\" gainOffsetDb=\"2\" bins=\"0:9,-2\"/></g>" +
            "<band index=\"1\" env=\"0:-60 0.01:-30\"/>" +
            "</audio>"
        )
        let audio = CodeAudio.parse(svg).getOrThrow()
        let again = CodeAudio.parse(audioSvg(audio.toSvg())).getOrThrow()
        @Assert(again.sampleRate() == 8000)
        @Assert(again.windowN() == 4)
        @Assert(again.declaredSamples() == 16)
        @Assert(again.frameCount() == 1)
        @Assert(again.bands().size == 1)
        @Assert(qwenTestNear(again.frames()[0].gainOffsetDb, 2.0))
        @Assert(qwenTestNear(again.frames()[0].baseGainDb, -3.0))
        @Assert(again.frames()[0].entries().size == 2)
        @Assert(qwenTestNear(again.bands()[0].dbAt(0.005), -45.0))
    }
}

