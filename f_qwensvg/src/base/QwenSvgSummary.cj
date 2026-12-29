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
package fountain::f_qwensvg.base

/** 一份 Qwen-SVG 文档中各代码成分的数量摘要。 */
public class QwenSvgSummary {
    public let shapes: Int64
    public let groups: Int64
    public let gradients: Int64
    public let animations: Int64
    public let keyframeRules: Int64
    public let texts: Int64
    public let glyphs: Int64
    public let audioElements: Int64
    public let cosineFrames: Int64
    public let bands: Int64

    protected init(
        shapes!: Int64,
        groups!: Int64,
        gradients!: Int64,
        animations!: Int64,
        keyframeRules!: Int64,
        texts!: Int64,
        glyphs!: Int64,
        audioElements!: Int64,
        cosineFrames!: Int64,
        bands!: Int64
    ) {
        this.shapes = shapes
        this.groups = groups
        this.gradients = gradients
        this.animations = animations
        this.keyframeRules = keyframeRules
        this.texts = texts
        this.glyphs = glyphs
        this.audioElements = audioElements
        this.cosineFrames = cosineFrames
        this.bands = bands
    }
}
