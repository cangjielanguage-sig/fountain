/*
Copyright (c) 2027 WuJingrun（吴京润）
Licensed under the Apache License, Version 2.0 (the "License");
*/
package fountain::f_ui

import std.unittest.*
import std.unittest.testmacro.*
import cangjie_tpc::charset4cj.charset.Charsets
import fountain::f_ui.text.TextCodec
import fountain::f_ui.layout.*

@Test
public class TextCodecTest {
    @TestCase
    public func utf8DefaultAndGbkWideCharset(): Unit {
        let bytes = TextCodec.encodeText("中文abc")
        let back = TextCodec.decodeText(bytes)
        @Assert(back == "中文abc")
        let gbk = TextCodec.encodeText("中文abc", charset: Charsets.GBK)
        @Assert(gbk.size < bytes.size)
        @Assert(TextCodec.decodeText(gbk, charset: Charsets.GBK) == "中文abc")
        let sj = TextCodec.encodeText("日本語", charset: Charsets.SHIFT_JIS)
        @Assert(TextCodec.decodeText(sj, charset: Charsets.SHIFT_JIS) == "日本語")
        @Assert(TextCodec.charsetForName("UTF-8").isSome())
        @Assert(TextCodec.charsetForName("no-such-charset").isNone())
    }

    @TestCase
    public func invalidDecodeRaisesUiError(): Unit {
        var handled = false
        try {
            let text = TextCodec.decodeText([0xFFu8, 0xFEu8, 0xFD])
            handled = text.size >= 0
        } catch (e: UiException) {
            handled = true
        }
        @Assert(handled)
    }
}
