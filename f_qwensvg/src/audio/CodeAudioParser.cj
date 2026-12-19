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

internal func parseAudioElements(document: SvgDocument): ArrayList<CodeAudio> {
    let result = ArrayList<CodeAudio>()
    for (element in document.elementsByTag("audio")) {
        result.add(parseSingleAudio(element))
    }
    result
}

private func parseAudioInt(element: SvgElement, names: Array<String>, fallback: Int64, path: String): Int64 {
    match (qwenAttrAny(element, names)) {
        case Some(text) =>
            match (qwenParseFloat(text)) {
                case Some(value) =>
                    if (value.isNaN() || value.isInf() || value < 0.0 || value > 9007199254740992.0 ||
                        floor(value) != value) {
                        throw qwenInvalidAudio("${names[0]} 必须是非负整数", path: path)
                    }
                    Int64(value)
                case None => throw qwenInvalidAudio("${names[0]} 不是数字：${text}", path: path)
            }
        case None => fallback
    }
}

private func parseAudioFloat(element: SvgElement, names: Array<String>, fallback: Float64, path: String): Float64 {
    match (qwenAttrAny(element, names)) {
        case Some(text) =>
            match (qwenParseFloat(text)) {
                case Some(value) => value
                case None => throw qwenInvalidAudio("${names[0]} 不是数字：${text}", path: path)
            }
        case None => fallback
    }
}

private func parseAudioBool(element: SvgElement, names: Array<String>, fallback: Bool, path: String): Bool {
    match (qwenAttrAny(element, names)) {
        case Some(text) =>
            let lower = text.trimAscii().toAsciiLower()
            if (lower == "true" || lower == "1" || lower == "yes") {
                true
            } else if (lower == "false" || lower == "0" || lower == "no") {
                false
            } else {
                throw qwenInvalidAudio("${names[0]} 不是布尔值：${text}", path: path)
            }
        case None => fallback
    }
}

private func parseAudioSeed(element: SvgElement, path: String): UInt64 {
    match (qwenAttrAny(element, ["data-noise-seed", "noiseSeed"])) {
        case Some(text) =>
            match (qwenParseUInt64(text)) {
                case Some(value) => value
                case None => throw qwenInvalidAudio("noiseSeed 不是合法无符号整数", path: path)
            }
        case None => 0u64
    }
}

private func findGroupGainDb(element: SvgElement, audio: SvgElement, fallback: Float64, path: String): Float64 {
    var current = element.parent
    while (true) {
        match (current) {
            case Some(node) =>
                if (node == audio) {
                    return fallback
                }
                if (node.tag == "g") {
                    match (qwenAttrAny(node, ["gainDb", "gain-db"])) {
                        case Some(text) =>
                            match (qwenParseFloat(text)) {
                                case Some(value) => return value
                                case None => throw qwenInvalidAudio("gainDb 不是数字", path: path)
                            }
                        case None => ()
                    }
                }
                current = node.parent
            case None => return fallback
        }
    }
    fallback
}

internal func parseBinsText(text: String, windowN: Int64, path: String): ArrayList<AudioBin> {
    let result = ArrayList<AudioBin>()
    let trimmed = text.trimAscii()
    if (trimmed.isEmpty()) {
        return result
    }
    let runs = ArrayList<String>()
    var start = -1
    var index = 0
    while (index <= trimmed.size) {
        let atEnd = index == trimmed.size
        let ch: Byte = if (atEnd) { 0 } else { trimmed[index] }
        let isSep = atEnd || ch == b' ' || ch == b'\t' || ch == b'\n' || ch == b'\r' || ch == b';'
        if (isSep) {
            if (start >= 0) {
                runs.add(trimmed[start..index])
                start = -1
            }
        } else if (start < 0) {
            start = index
        }
        index++
    }
    let map = HashMap<Int64, Int64>()
    for (run in runs) {
        let colon = match (run.indexOf(":")) {
            case Some(value) => value
            case None => throw qwenInvalidAudio("bins 段缺少冒号：${run}", path: path)
        }
        if (colon <= 0) {
            throw qwenInvalidAudio("bins 段缺少冒号：${run}", path: path)
        }
        let left = run[0..colon].trimAscii()
        let right = run[colon + 1..].trimAscii()
        let leftParts = left.split(",")
        let binIndex = match (qwenParseInt(leftParts[0].trimAscii())) {
            case Some(value) => value
            case None => throw qwenInvalidAudio("bins 频点不是整数：${run}", path: path)
        }
        let coeffTokens = ArrayList<String>()
        if (leftParts.size > 1) {
            for (i in 1..leftParts.size) {
                let token = leftParts[i].trimAscii()
                if (!token.isEmpty()) {
                    coeffTokens.add(token)
                }
            }
        }
        if (!right.isEmpty()) {
            for (part in right.split(",")) {
                let token = part.trimAscii()
                if (!token.isEmpty()) {
                    coeffTokens.add(token)
                }
            }
        }
        if (coeffTokens.size > 16) {
            throw qwenInvalidAudio("bins 单段系数不能超过 16 个", path: path)
        }
        if (binIndex < 0 || binIndex >= windowN) {
            throw qwenInvalidAudio("bins 起始频点越界：${binIndex}", path: path)
        }
        for (i in 0..coeffTokens.size) {
            let q = match (qwenParseInt(coeffTokens[i])) {
                case Some(value) => value
                case None => throw qwenInvalidAudio("bins 系数不是整数：${coeffTokens[i]}", path: path)
            }
            if (q < -9 || q > 9) {
                throw qwenInvalidAudio("bins 系数超出 q9 范围：${q}", path: path)
            }
            let bin = binIndex + i
            if (bin < 0 || bin >= windowN) {
                throw qwenInvalidAudio("bins 频点越界：${bin}", path: path)
            }
            map.add(bin, q)
        }
    }
    for ((bin, q) in map) {
        result.add(AudioBin(bin, q))
    }
    sortAudioBins(result)
    result
}

internal func sortAudioBins(bins: ArrayList<AudioBin>): Unit {
    var i = 0
    while (i < bins.size) {
        var j = i
        while (j > 0) {
            if (bins[j - 1].bin <= bins[j].bin) {
                break
            }
            let temp = bins[j - 1]
            bins[j - 1] = bins[j]
            bins[j] = temp
            j--
        }
        i++
    }
}

private func parseSingleAudio(audio: SvgElement): CodeAudio {
    let path = "audio"
    let sampleRate = parseAudioInt(audio, ["data-sr", "sample-rate", "sr"], 16000, path)
    if (sampleRate <= 0 || sampleRate > MAX_AUDIO_SAMPLE_RATE) {
        throw qwenInvalidAudio("采样率超出允许范围", path: path)
    }
    let windowN = parseAudioInt(audio, ["data-n", "n", "window-n"], 512, path)
    if (windowN <= 0 || windowN > MAX_AUDIO_WINDOW_N) {
        throw qwenInvalidAudio("窗长 N 超出允许范围", path: path)
    }
    let declaredSamples = parseAudioInt(audio, ["data-samples", "samples"], 0, path)
    if (declaredSamples > MAX_AUDIO_SAMPLES) {
        throw qwenInvalidAudio("采样点数超出允许范围", path: path)
    }
    let profile = (qwenAttrAny(audio, ["data-profile", "profile"]) ?? "q9").trimAscii().toAsciiLower()
    if (profile != "q9") {
        throw qwenInvalidAudio("不支持的量化配置：${profile}", path: path)
    }
    let baseGainDb = parseAudioFloat(audio, ["gainDb", "gain-db"], 0.0, path)
    let peakLimit = parseAudioBool(audio, ["data-peak-limit", "peakLimit"], true, path)
    let peakThreshold = parseAudioFloat(audio, ["data-peak-threshold", "peakThreshold"], 0.98, path)
    if (peakThreshold <= 0.0) {
        throw qwenInvalidAudio("peakThreshold 必须为正", path: path)
    }
    let noiseSeed = parseAudioSeed(audio, path)

    let frames = ArrayList<CosineFrame>()
    let cosines = qwenCollectDescendants(audio, {element => element.tag == "cosine"})
    for (cosine in cosines) {
        let framePath = "audio.cosine[${frames.size}]"
        let atText = cosine.attr("at") ?? ""
        let at = match (qwenParseTimeSeconds(atText, allowNegative: false)) {
            case Some(value) => value
            case None => throw qwenInvalidAudio("cosine 的 at 非法：${atText}", path: framePath)
        }
        let maxHop = MAX_AUDIO_SAMPLES / windowN + 1
        let maxAt = Float64(MAX_AUDIO_SAMPLES) / Float64(sampleRate) + Float64(windowN) / Float64(sampleRate)
        if (at.isNaN() || at.isInf() || at > maxAt) {
            throw qwenInvalidAudio("cosine 的 at 超出允许范围：${atText}", path: framePath)
        }
        let hopFloat = round(at * Float64(sampleRate) / Float64(windowN))
        if (hopFloat.isNaN() || hopFloat.isInf() || hopFloat < 1.0 || hopFloat > Float64(maxHop)) {
            throw qwenInvalidAudio("cosine 的 at 对应帧地址非法：${atText}", path: framePath)
        }
        let hopIndex = Int64(hopFloat)
        let gainOffsetDb = parseAudioFloat(cosine, ["gainOffsetDb", "gain-offset-db"], 0.0, framePath)
        let groupGain = findGroupGainDb(cosine, audio, baseGainDb, framePath)
        let binsText = cosine.attr("bins") ?? ""
        let entries = parseBinsText(binsText, windowN, framePath)
        frames.add(
            CosineFrame(at, gainOffsetDb, groupGain, hopIndex, entries, windowN, sampleRate)
        )
    }
    let bands = ArrayList<BandEnvelope>()
    let bandEls = qwenCollectDescendants(audio, {element => element.tag == "band"})
    var autoIndex: Int64 = 0
    for (band in bandEls) {
        let bandPath = "audio.band[${autoIndex}]"
        let index = match (qwenAttrAny(band, ["index", "band"])) {
            case Some(text) =>
                match (qwenParseInt(text)) {
                    case Some(value) =>
                        if (value < 0 || value > 10) {
                            throw qwenInvalidAudio("band index 必须在 0..10 内", path: bandPath)
                        }
                        value
                    case None => throw qwenInvalidAudio("band index 不是整数", path: bandPath)
                }
            case None =>
                if (autoIndex > 10) {
                    throw qwenInvalidAudio("band 自增序号超出 0..10", path: bandPath)
                }
                autoIndex
        }
        let envText = qwenAttrAny(band, ["env", "points"]) ?? ""
        let knots = parseBandKnots(envText, bandPath)
        let fromBin: Option<Int64> = match (qwenAttrAny(band, ["from"])) {
            case Some(text) => parseOptionalBinBound(text, windowN, bandPath)
            case None => None
        }
        let toBin: Option<Int64> = match (qwenAttrAny(band, ["to"])) {
            case Some(text) => parseOptionalBinBound(text, windowN, bandPath)
            case None => None
        }
        if (fromBin.isSome() && toBin.isSome() && fromBin.getOrThrow() > toBin.getOrThrow()) {
            throw qwenInvalidAudio("band 的 from 不能大于 to", path: bandPath)
        }
        bands.add(BandEnvelope(index, knots, fromBin, toBin))
        autoIndex++
    }
    CodeAudio(
        sampleRate,
        windowN,
        declaredSamples,
        profile,
        baseGainDb,
        peakLimit,
        peakThreshold,
        noiseSeed,
        frames,
        bands
    )
}

private func parseBandKnots(text: String, path: String): ArrayList<BandKnot> {
    let knots = ArrayList<BandKnot>()
    let trimmed = text.trimAscii()
    if (trimmed.isEmpty()) {
        throw qwenInvalidAudio("band 包络为空", path: path)
    }
    var start = -1
    var index = 0
    while (index <= trimmed.size) {
        let atEnd = index == trimmed.size
        let ch: Byte = if (atEnd) { 0 } else { trimmed[index] }
        let isSep = atEnd || ch == b' ' || ch == b'\t' || ch == b'\n' || ch == b'\r' || ch == b';'
        if (isSep) {
            if (start >= 0) {
                addBandKnot(knots, trimmed[start..index], path)
                start = -1
            }
        } else if (start < 0) {
            start = index
        }
        index++
    }
    if (knots.isEmpty()) {
        throw qwenInvalidAudio("band 包络为空", path: path)
    }
    // 按时间稳定升序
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
    knots
}

private func addBandKnot(knots: ArrayList<BandKnot>, token: String, path: String): Unit {
    let colon = match (token.indexOf(":")) {
        case Some(value) => value
        case None => throw qwenInvalidAudio("band 结点缺少冒号：${token}", path: path)
    }
    if (colon <= 0) {
        throw qwenInvalidAudio("band 结点缺少冒号：${token}", path: path)
    }
    let time = match (qwenParseTimeSeconds(token[0..colon], allowNegative: false)) {
        case Some(value) => value
        case None => throw qwenInvalidAudio("band 结点时间非法：${token}", path: path)
    }
    let db = match (qwenParseFloat(token[colon + 1..])) {
        case Some(value) => value
        case None => throw qwenInvalidAudio("band 结点 dB 非法：${token}", path: path)
    }
    knots.add(BandKnot(time, db))
}

private func parseOptionalBinBound(text: String, windowN: Int64, path: String): ?Int64 {
    match (qwenParseInt(text)) {
        case Some(value) =>
            if (value < 0 || value > windowN) {
                throw qwenInvalidAudio("band 频点边界越界：${value}", path: path)
            }
            Some(value)
        case None => throw qwenInvalidAudio("band 频点边界不是整数：${text}", path: path)
    }
}

internal func packBinsText(entries: ArrayList<AudioBin>): String {
    if (entries.isEmpty()) {
        return ""
    }
    let sorted = ArrayList<AudioBin>(entries)
    sortAudioBins(sorted)
    let builder = StringBuilder()
    var firstRun = true
    var i = 0
    while (i < sorted.size) {
        if (!firstRun) {
            builder.append(" ")
        }
        firstRun = false
        let startBin = sorted[i].bin
        builder.append("${startBin}:")
        builder.append("${sorted[i].q}")
        var count = 1
        i++
        while (i < sorted.size && sorted[i].bin == startBin + count && count < 16) {
            builder.append(",")
            builder.append("${sorted[i].q}")
            count++
            i++
        }
    }
    builder.toString()
}

internal func audioToSvg(audio: CodeAudio): String {
    let builder = StringBuilder()
    builder.append("<audio xmlns=\"http://www.w3.org/2000/svg\" data-sr=\"${audio.sampleRate()}\"")
    builder.append(" data-samples=\"${audio.declaredSamples()}\" data-n=\"${audio.windowN()}\"")
    builder.append(" data-profile=\"${audio.profile()}\" gainDb=\"${qwenFormatPreciseNumber(audio.baseGainDb())}\"")
    if (!audio.peakLimit()) {
        builder.append(" data-peak-limit=\"false\"")
    }
    if (audio.peakThreshold() != 0.98) {
        builder.append(" data-peak-threshold=\"${qwenFormatPreciseNumber(audio.peakThreshold())}\"")
    }
    if (audio.noiseSeed() != 0u64) {
        builder.append(" data-noise-seed=\"${audio.noiseSeed()}\"")
    }
    builder.append(">")
    let frames = audio.frames()
    var openGroup = false
    var currentGain = 0.0
    for (frame in frames) {
        if (!openGroup || frame.baseGainDb != currentGain) {
            if (openGroup) {
                builder.append("</g>")
            }
            currentGain = frame.baseGainDb
            openGroup = true
            builder.append("<g gainDb=\"${qwenFormatPreciseNumber(currentGain)}\">")
        }
        builder.append("<cosine at=\"${qwenFormatTime(frame.at)}\"")
        if (frame.gainOffsetDb != 0.0) {
            builder.append(" gainOffsetDb=\"${qwenFormatPreciseNumber(frame.gainOffsetDb)}\"")
        }
        builder.append(" bins=\"${packBinsText(frame.entries())}\"/>")
    }
    if (openGroup) {
        builder.append("</g>")
    }
    for (band in audio.bands()) {
        builder.append("<band index=\"${band.index}\"")
        match (band.fromBin) {
            case Some(value) => builder.append(" from=\"${value}\"")
            case None => ()
        }
        match (band.toBin) {
            case Some(value) => builder.append(" to=\"${value}\"")
            case None => ()
        }
        builder.append(" env=\"")
        let knots = band.knots()
        for (i in 0..knots.size) {
            if (i > 0) {
                builder.append(" ")
            }
            builder.append("${qwenFormatPreciseNumber(knots[i].time)}:${qwenFormatPreciseNumber(knots[i].db)}")
        }
        builder.append("\"/>")
    }
    builder.append("</audio>")
    builder.toString()
}
