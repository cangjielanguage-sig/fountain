/*
Copyright (c) 2027 WuJingrun（吴京润）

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
package fountain::f_font.font

import std.collection.{ArrayList, HashMap}
import fountain::f_font.ttf.*

public enum FontSlant {
    | Upright
    | Italic

    public func toString(): String {
        match (this) {
            case Upright => "Upright"
            case Italic => "Italic"
        }
    }
}

/** 已登记字体的元数据与解析结果；`id` 由注册表分配且稳定。 */
public class FontFace {
    public let id: Int64
    public let family: String
    public let weight: Int64
    public let slant: FontSlant
    public let font: TrueTypeFont

    public init(id: Int64, family: String, weight: Int64, slant: FontSlant, font: TrueTypeFont) {
        this.id = id
        this.family = family
        this.weight = weight
        this.slant = slant
        this.font = font
    }

    public func metrics(): FontMetrics {
        this.font.metrics()
    }
}

/** 字体注册表：按族名/字重/斜体选择、族级与全局回退链。 */
public class FontRegistry {
    let faceList = ArrayList<FontFace>()
    let idMap = HashMap<Int64, FontFace>()
    let byFamily = HashMap<String, ArrayList<FontFace>>()
    let familyFallback = HashMap<String, Array<String>>()
    var defaultFallbackList: Array<String> = Array<String>()
    var nextId: Int64 = 1

    public init() {}

    public func register(font: TrueTypeFont, family: String, weight!: Int64 = 400,
        slant!: FontSlant = FontSlant.Upright): FontFace {
        if (family.isEmpty()) {
            throw FontException(InvalidArgument, "字体族名不能为空")
        }
        if (weight < 1) {
            throw FontException(InvalidArgument, "字重必须 >= 1：${weight}")
        }
        let face = FontFace(this.nextId, family, weight, slant, font)
        this.nextId += 1
        this.faceList.add(face)
        this.idMap.add(face.id, face)
        match (this.byFamily.get(family)) {
            case Some(list) => list.add(face)
            case None =>
                let list = ArrayList<FontFace>()
                list.add(face)
                this.byFamily.add(family, list)
        }
        face
    }

    public func registerBytes(bytes: Array<Byte>, family: String, weight!: Int64 = 400,
        slant!: FontSlant = FontSlant.Upright, limits!: FontLimits = FONT_DEFAULT_LIMITS): FontFace {
        let parsed = TrueTypeFont.parse(bytes, limits: limits)
        this.register(parsed, family, weight: weight, slant: slant)
    }

    public func face(id: Int64): Option<FontFace> {
        this.idMap.get(id)
    }

    public func faces(): Array<FontFace> {
        this.faceList.toArray()
    }

    public func setDefaultFallback(families: Array<String>): Unit {
        this.defaultFallbackList = families
    }

    public func setFamilyFallback(family: String, families: Array<String>): Unit {
        this.familyFallback.add(family, families)
    }

    public func resolve(family: String, weight!: Int64 = 400,
        slant!: FontSlant = FontSlant.Upright): Option<FontFace> {
        match (this.byFamily.get(family)) {
            case Some(list) =>
                let bySlant = selectBySlant(list.toArray(), slant)
                selectByWeight(bySlant, weight)
            case None => None
        }
    }

    /** 返回主字体 + 回退链解析结果（族级回退优先，其次全局回退；按字体 id 去重）。 */
    public func resolveChain(family: String, weight!: Int64 = 400,
        slant!: FontSlant = FontSlant.Upright): Array<FontFace> {
        let result = ArrayList<FontFace>()
        let seen = HashMap<Int64, Bool>()
        let addFace = {
            f: FontFace => if (seen.get(f.id).isNone()) {
                seen.add(f.id, true)
                result.add(f)
            }
        }
        match (this.resolve(family, weight: weight, slant: slant)) {
            case Some(f) => addFace(f)
            case None => ()
        }
        match (this.familyFallback.get(family)) {
            case Some(names) =>
                for (name in names) {
                    match (this.resolve(name, weight: weight, slant: slant)) {
                        case Some(f) => addFace(f)
                        case None => ()
                    }
                }
            case None => ()
        }
        for (name in this.defaultFallbackList) {
            match (this.resolve(name, weight: weight, slant: slant)) {
                case Some(f) => addFace(f)
                case None => ()
            }
        }
        result.toArray()
    }
}

func slantEquals(a: FontSlant, b: FontSlant): Bool {
    match ((a, b)) {
        case (Upright, Upright) => true
        case (Italic, Italic) => true
        case _ => false
    }
}

func selectBySlant(list: Array<FontFace>, slant: FontSlant): Array<FontFace> {
    let exact = ArrayList<FontFace>()
    let other = ArrayList<FontFace>()
    for (f in list) {
        if (slantEquals(f.slant, slant)) {
            exact.add(f)
        } else {
            other.add(f)
        }
    }
    if (exact.size > 0) { return exact.toArray() }
    // 斜体缺失回退同族正体；正体缺失回退斜体
    other.toArray()
}

func selectByWeight(candidates: Array<FontFace>, weight: Int64): Option<FontFace> {
    if (candidates.size == 0) {
        return None
    }
    var best = candidates[0]
    var bestDiff = absInt(best.weight - weight)
    for (i in 1..candidates.size) {
        let f = candidates[i]
        let diff = absInt(f.weight - weight)
        if (diff < bestDiff || (diff == bestDiff && f.weight > best.weight)) {
            best = f
            bestDiff = diff
        }
    }
    Some(best)
}

func absInt(v: Int64): Int64 {
    if (v < 0) { -v } else { v }
}
