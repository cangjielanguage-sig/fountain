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

import fountain::f_base.BaseException

/** `f_qwensvg` 的失败类别。 */
public enum QwenSvgErrorKind <: Equatable<QwenSvgErrorKind> & ToString {
    /** XML / SVG 语法错误。 */
    | ParseError
    /** 元素属性缺失或取值非法。 */
    | InvalidAttribute
    /** 音频代码配置或数据非法。 */
    | InvalidAudio
    /** CSS 动画代码非法。 */
    | InvalidAnimation
    /** 语言字形代码非法。 */
    | InvalidLanguage
    /** 调用参数非法。 */
    | InvalidArgument

    public operator func ==(that: QwenSvgErrorKind): Bool {
        match ((this, that)) {
            case (ParseError, ParseError) => true
            case (InvalidAttribute, InvalidAttribute) => true
            case (InvalidAudio, InvalidAudio) => true
            case (InvalidAnimation, InvalidAnimation) => true
            case (InvalidLanguage, InvalidLanguage) => true
            case (InvalidArgument, InvalidArgument) => true
            case _ => false
        }
    }

    public func toString(): String {
        match (this) {
            case ParseError => "ParseError"
            case InvalidAttribute => "InvalidAttribute"
            case InvalidAudio => "InvalidAudio"
            case InvalidAnimation => "InvalidAnimation"
            case InvalidLanguage => "InvalidLanguage"
            case InvalidArgument => "InvalidArgument"
        }
    }
}

/** f_qwensvg 的统一异常；`path` 非空时拼入消息。 */
public class QwenSvgException <: BaseException {
    public let kind: QwenSvgErrorKind
    public let path: String

    public init(
        message: String,
        kind!: QwenSvgErrorKind = QwenSvgErrorKind.InvalidArgument,
        path!: String = ""
    ) {
        super(if (path.isEmpty()) { message } else { "${path}: ${message}" })
        this.kind = kind
        this.path = path
    }
}

protected func qwenInvalidArgument(message: String, path!: String = ""): QwenSvgException {
    QwenSvgException(message, kind: QwenSvgErrorKind.InvalidArgument, path: path)
}

protected func qwenInvalidAttribute(message: String, path!: String = ""): QwenSvgException {
    QwenSvgException(message, kind: QwenSvgErrorKind.InvalidAttribute, path: path)
}

protected func qwenInvalidAudio(message: String, path!: String = ""): QwenSvgException {
    QwenSvgException(message, kind: QwenSvgErrorKind.InvalidAudio, path: path)
}

protected func qwenInvalidAnimation(message: String, path!: String = ""): QwenSvgException {
    QwenSvgException(message, kind: QwenSvgErrorKind.InvalidAnimation, path: path)
}

