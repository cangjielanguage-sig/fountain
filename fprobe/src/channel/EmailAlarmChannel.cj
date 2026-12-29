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
package fountain::fprobe.channel

import std.collection.ArrayList
import fountain::f_data.*
import fountain::f_probe.{AlarmMessageChannel, ProbeErrorCode, ProbeException}

/**
 * 邮件告警渠道（设计 D11）。
 *
 * 只依赖 [MailTransport]，SMTP / IMAP 细节由生产实现负责；用例注入假传输即可
 * 验证 HTML、附件与收件映射，不打开任何网络连接。
 */
protected class EmailAlarmChannel <: AlarmMessageChannel {
    private let transport: MailTransport
    private let sender: String
    private let subjectPrefix: String
    private let defaultReceivers: Array<String>
    private let receiveLimit: Int64

    protected init(transport: MailTransport, sender: String, subjectPrefix!: String = "[fprobe]",
        defaultReceivers!: Array<String> = [], receiveLimit!: Int64 = 20) {
        this.transport = transport
        this.sender = sender
        this.subjectPrefix = subjectPrefix
        this.defaultReceivers = defaultReceivers
        this.receiveLimit = receiveLimit
    }

    /** 外部 `AlarmMessageChannel` 接口实现；堆签名边界，进入本地链前统一复制。 */
    public func send(message: String, receiver: Array<String>): Unit {
        let localMessage: String @ local! = String(message) @ local!
        let localReceiver: Array<String> @ local! = copyToLocal(receiver)
        send(localMessage, localReceiver)
    }

    /** 本地链发送：消息、HTML 与收件人全部在 local region 内准备。 */
    protected exclave func send(message: String @ local!, receiver: Array<String> @ local!): Unit {
        sendRich(message, renderHtml(message), [], receiver)
    }

    /** 外部 `AlarmMessageChannel` 接口实现；堆签名边界，进入本地链前统一复制。 */
    public func sendRich(message: String, html: String, attachments: Array<String>,
        receiver: Array<String>): Unit {
        let localMessage: String @ local! = String(message) @ local!
        let localHtml: String @ local! = String(html) @ local!
        let localAttachments: Array<String> @ local! = copyToLocal(attachments)
        let localReceiver: Array<String> @ local! = copyToLocal(receiver)
        sendRich(localMessage, localHtml, localAttachments, localReceiver)
    }

    /** 本地链富消息发送：HTML、主题、附件名都在 local region 构造，最后在传输边界复制。 */
    protected exclave func sendRich(message: String @ local!, html: String @ local!,
        attachments: Array<String> @ local!, receiver: Array<String> @ local!): Unit {
        let actualLocal: Array<String> @ local! = if (receiver.isEmpty()) {
            copyToLocal(defaultReceivers)
        } else {
            copyToLocal(receiver)
        }
        if (actualLocal.isEmpty()) {
            throw ProbeException(ProbeErrorCode.CONFIG, "email 渠道没有收件人")
        }
        let specs: ArrayList<MailAttachmentSpec> = ArrayList<MailAttachmentSpec>()
        for (path in attachments) {
            let pathLocal: String @ local! = String(path) @ local!
            specs.add(MailAttachmentSpec(String(fileName(pathLocal)),
                String(mediaType(pathLocal)), String(pathLocal)))
        }
        let subjectHeap: String = String(subjectOf(message))
        let messageHeap: String = String(message)
        let htmlHeap: String = String(html)
        let receiverHeap: Array<String> = copyToHeap(actualLocal)
        transport.send(OutgoingMail(sender, receiverHeap, subjectHeap, messageHeap, htmlHeap,
            specs.toArray()))
    }

    /** 外部 `AlarmMessageChannel` 接口实现；返回 JSON 文本。 */
    public func receive(): String {
        for (mail in transport.list(receiveLimit)) {
            if (mail.unread) {
                let body = if (!mail.text.isEmpty()) {
                    mail.text
                } else {
                    mail.html
                }
                let message = ChannelMessage(mail.id, mail.from, mail.subject, body)
                return JsonValue.from(message.toData()).toString()
            }
        }
        ""
    }

    /** 外部 `AlarmMessageChannel` 接口实现。 */
    public func replyConf(): String {
        "probe_channel_email_replyAccount"
    }

    private exclave func subjectOf(message: String @ local!): String @ local! {
        var title: String @ local! = ""
        var node: String @ local! = ""
        for (line in message.split("\n")) {
            let lineLocal: String @ local! = String(line) @ local!
            let trimmed: String @ local! = lineLocal.trimAscii()
            if (trimmed.isEmpty()) {
                continue
            }
            if (title.isEmpty()) {
                title = trimmed
            }
            let parts: Array<String> @ local! = trimmed.split("节点:")
            if (parts.size == 2) {
                let part: String @ local! = String(parts[1]) @ local!
                node = part.trimAscii()
            }
        }
        let core: String @ local! = if (node.isEmpty()) {
            title
        } else {
            "${node} ${title}"
        }
        let prefix: String @ local! = String(subjectPrefix) @ local!
        let trimmedPrefix: String @ local! = prefix.trimAscii()
        if (trimmedPrefix.isEmpty()) {
            core
        } else {
            let combined: String @ local! = "${trimmedPrefix} ${core}"
            combined.trimAscii()
        }
    }

    /**
     * 把渠道消息渲染成 HTML。
     *
     * 第一行是横幅标题；之后的 `key: value` 行变成表格。恢复事件用绿色横幅，
     * 其它事件用红色，保证邮件客户端不渲染样式时纯文本仍然可读。
     */
    private exclave func renderHtml(message: String @ local!): String @ local! {
        let lines: Array<String> @ local! = message.split("\n")
        var title: String @ local! = ""
        var banner: String @ local! = "#c0392b"
        let rows: ArrayList<(String, String)> @ local! = ArrayList<(String, String)>() @ local!
        var index: Int64 = 0
        while (index < lines.size) {
            let rawLine: String @ local! = String(lines[index]) @ local!
            let line: String @ local! = rawLine.trimAscii()
            if (!line.isEmpty()) {
                if (title.isEmpty()) {
                    title = line
                    if (title.startsWith("【已恢复】")) {
                        banner = "#27ae60"
                    }
                } else {
                    let colon = match (line.indexOf(':')) {
                        case Some(value) => value
                        case None => -1
                    }
                    if (colon > 0) {
                        let key: String @ local! = line[0..colon].trimAscii()
                        let value: String @ local! = line[colon + 1..].trimAscii()
                        rows.add((key, value))
                    }
                }
            }
            index += 1
        }

        let html = StringBuilder() @ local!
        html.append("<html><body style=\"font-family:Arial,sans-serif;color:#222\">")
        html.append("<div style=\"background:")
        html.append(banner)
        html.append(";color:#ffffff;padding:16px;font-size:18px;font-weight:bold\">")
        html.append(escapeHtml(title))
        html.append("</div>")
        if (rows.isEmpty()) {
            html.append("<pre>")
            html.append(escapeHtml(message))
            html.append("</pre>")
        } else {
            html.append("<table border=\"0\" cellpadding=\"6\" cellspacing=\"0\" ")
            html.append("style=\"border-collapse:collapse;margin-top:12px\">")
            for ((key, value) in rows) {
                let keyLocal: String @ local! = String(key) @ local!
                let valueLocal: String @ local! = String(value) @ local!
                html.append("<tr><td style=\"border:1px solid #dddddd;background:#f5f5f5;")
                html.append("font-weight:bold\">")
                html.append(escapeHtml(keyLocal))
                html.append("</td>")
                html.append("<td style=\"border:1px solid #dddddd\">")
                html.append(escapeHtml(valueLocal))
                html.append("</td></tr>")
            }
            html.append("</table>")
        }
        html.append("</body></html>")
        html.toString()
    }

    private exclave func fileName(path: String @ local!): String @ local! {
        let bytes: Array<Byte> @ local! = path.toArray()
        var slash: Int64 = -1
        var i: Int64 = 0
        while (i < bytes.size) {
            if (bytes[i] == 47u8) {
                slash = i
            }
            i += 1
        }
        if (slash >= 0) {
            let rest: String @ local! = path[slash + 1..]
            rest
        } else {
            path
        }
    }

    private exclave func mediaType(path: String @ local!): String @ local! {
        if (path.toAsciiLower().endsWith(".svg")) {
            "image/svg+xml"
        } else {
            "application/octet-stream"
        }
    }

    private static exclave func escapeHtml(value: String @ local!): String @ local! {
        let out: StringBuilder @ local! = StringBuilder() @ local!
        for (rune in value.runes()) {
            if (rune == r'&') {
                out.append("&amp;")
            } else if (rune == r'<') {
                out.append("&lt;")
            } else if (rune == r'>') {
                out.append("&gt;")
            } else if (rune == r'"') {
                out.append("&quot;")
            } else {
                out.append(rune)
            }
        }
        out.toString()
    }

    /** 堆字符串数组 → local 字符串数组，元素逐个复制到当前 local region。 */
    private exclave func copyToLocal(values: Array<String> @ local?): Array<String> @ local! {
        let out: ArrayList<String> @ local! = ArrayList<String>() @ local!
        for (value in values) {
            out.add(String(value) @ local!)
        }
        out.toArray()
    }

    /** local 字符串数组 → 堆字符串数组，在外部接口边界做单点复制。 */
    private exclave func copyToHeap(values: Array<String> @ local!): Array<String> {
        let out: ArrayList<String> = ArrayList<String>()
        for (value in values) {
            out.add(String(value))
        }
        out.toArray()
    }
}
