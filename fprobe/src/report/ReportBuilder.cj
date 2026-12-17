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
package fountain::fprobe.report

import std.collection.ArrayList
import fountain::f_base.*
import fountain::fprobe.alarm.{AlarmEvent, AlarmEventType}
import fountain::fprobe.collect.Clock
import fountain::fprobe.collect.topology.TopologySample
import fountain::fprobe.supervisor.{NodeState, NodeStatus}
import fountain::fprobe.tui.{HistorySource, ProjectionCatalog}

/** 一次报告的完整内容；图表已内联进 `html`。 */
protected class ReportDraft {
    protected let subject: String
    protected let text: String
    protected let html: String

    protected exclave init(this @ local!, subject: String @ local!, text: String @ local!,
        html: String @ local!) {
        this.subject = subject
        this.text = text
        this.html = html
    }
}

/**
 * 报告内容生成器（spec「报告内容与内联图表」）。
 *
 * 摘要永远包含每个节点的在线状态与关键指标；从未成功拉取的节点写「无数据」，
 * 拓扑缺失写「拓扑不可用」。图表按指标历史生成并内联到正文，单图失败只记录
 * WARN，退化为纯文本行，不阻断其余图表。
 */
protected class ReportBuilder {
    private let selector: ChartSelector
    private let renderer: ChartRenderer
    private let clock: Clock
    private let logInfo: (String) -> Unit
    private let logWarning: (String) -> Unit
    private let topologyRender: (TopologySample) -> ?String

    protected init(selector: ChartSelector, renderer: ChartRenderer, clock: Clock,
        logInfo!: (String) -> Unit = {message => println(message)},
        logWarning!: (String) -> Unit = {message => eprintln(message)},
        topologyRender!: (TopologySample) -> ?String = {sample => TopologyRenderer.render(sample)}) {
        this.selector = selector
        this.renderer = renderer
        this.clock = clock
        this.logInfo = logInfo
        this.logWarning = logWarning
        this.topologyRender = topologyRender
    }

    protected exclave func build(states: Array<NodeState>, history: HistorySource,
        alarms: Array<AlarmEvent>, topology: ?TopologySample): ReportDraft @ local! {
        let now = clock.nowMs()
        let html: ArrayList<String> @ local! = ArrayList<String>() @ local!
        let text: ArrayList<String> @ local! = ArrayList<String>() @ local!
        var chartCount: Int64 = 0

        html.add("<!DOCTYPE html><html><head><meta charset=\"utf-8\"/><title>fprobe 周期报告</title></head><body>")
        html.add("<h1>fprobe 周期报告</h1>")
        html.add("<p>生成时间: ${now}</p>")
        text.add("fprobe 周期报告")
        text.add("生成时间: ${now}")

        html.add("<h2>节点状态</h2>")
        for (state in states) {
            let online = state.status == NodeStatus.ONLINE
            let statusText = if (online) {
                "在线"
            } else {
                "离线"
            }
            let nodeName: String @ local! = "${state.node}"
            let nodeEsc: String @ local! = escape(nodeName)
            html.add("<h3>${nodeEsc}</h3>")
            html.add("<p>状态: ${statusText}</p>")
            text.add('节点 ${state.node}: ${statusText}')

            if (state.snapshot.isNone()) {
                html.add("<p>无数据</p>")
                text.add("  无数据")
                continue
            }

            var hasMetric: Bool = false
            for (spec in ProjectionCatalog.all()) {
                let key: String = String(spec.projection.key())
                let values = history.values(state.node, key)
                if (values.isEmpty()) {
                    logInfo('跳过 ${state.node} ${key}: 无历史数据')
                    continue
                }
                hasMetric = true
                let current = values[values.size - 1]
                let unit = spec.projection.unit
                let valueText = if (unit.isEmpty()) {
                    current.toString()
                } else {
                    '${current} ${unit}'
                }
                let label = '${spec.label} (${key})'
                text.add('  ${label}: ${valueText}')
                let labelEsc: String @ local! = escape("${label}")
                let valueEsc: String @ local! = escape("${valueText}")

                try {
                    let chartSpec = ChartSpec.fromValues(selector.select(key), '${state.node} ${spec.label}', values)
                    let svg = renderer.render(chartSpec)
                    let svgInline: String @ local! = inlineSvg("${svg}")
                    html.add('<div class="fprobe-chart"><h4>${nodeEsc} ${labelEsc}：${valueEsc}</h4>${svgInline}</div>')
                    chartCount += 1
                } catch (e: Exception) {
                    logWarning('图表生成失败 ${state.node} ${key}: ${e.message}')
                    html.add("<p>${labelEsc}: ${valueEsc}</p>")
                } catch (e: Error) {
                    logWarning('图表生成失败 ${state.node} ${key}: ${e.message}')
                    html.add("<p>${labelEsc}: ${valueEsc}</p>")
                }
            }
            if (!hasMetric) {
                html.add("<p>无数据</p>")
                text.add("  无数据")
            }
        }

        let stats: Array<Int64> @ local! = countAlarms(alarms)
        html.add("<h2>告警统计</h2>")
        html.add("<p>告警 ${stats[0]} 条，恢复 ${stats[1]} 条，节点不可达 ${stats[2]} 条，其它 ${stats[3]} 条</p>")
        text.add('告警统计: 告警 ${stats[0]} 条，恢复 ${stats[1]} 条，节点不可达 ${stats[2]} 条，其它 ${stats[3]} 条')
        for (event in alarms) {
            let messageEsc: String @ local! = escape("${event.message}")
            html.add("<p>${messageEsc}</p>")
            text.add('  ${event.message}')
        }

        html.add("<h2>拓扑</h2>")
        let topologySvg: ?String = match (topology) {
            case Some(sample) =>
                try {
                    topologyRender(sample)
                } catch (e: Exception) {
                    logWarning('拓扑渲染失败: ${e.message}')
                    None<String>
                } catch (e: Error) {
                    logWarning('拓扑渲染失败: ${e.message}')
                    None<String>
                }
            case None => None<String>
        }
        match (topologySvg) {
            case Some(svg) =>
                let inlineTopology: String @ local! = inlineSvg("${svg}")
                html.add('<div class="fprobe-topology">${inlineTopology}</div>')
                match (topology) {
                    case Some(sample) =>
                        text.add('拓扑: 已内联（${sample.devices.size} 个设备 / ${sample.links.size} 条链路）')
                    case None => text.add("拓扑不可用")
                }
            case None =>
                html.add("<p>拓扑不可用</p>")
                text.add("拓扑不可用")
        }

        html.add("</body></html>")
        let htmlLocal: String @ local! = joinLines(html, "")
        let htmlText: String = "${htmlLocal}"
        logInfo('报告生成 ${chartCount} 张图表，HTML ${htmlText.unsafeBytes().size} 字节')
        ReportDraft("fprobe 周期报告", joinLines(text, "\n"), htmlLocal)
    }

    /** 去掉 SVG 的 XML 前导声明；只处理开头，不碰正文。 */
    private static exclave func inlineSvg(svg: String @ local!): String @ local! {
        let text: String @ local! = svg.trimAscii()
        if (!text.startsWith("<?xml")) {
            return text
        }
        match (text.indexOf("?>")) {
            case Some(end) =>
                let rest: String @ local! = text[end + 2..]
                rest.trimAscii()
            case None => text
        }
    }

    private static exclave func countAlarms(alarms: Array<AlarmEvent> @ local?): Array<Int64> @ local! {
        var firing: Int64 = 0
        var recovery: Int64 = 0
        var unreachable: Int64 = 0
        var other: Int64 = 0
        for (event in alarms) {
            match (event.eventType) {
                case AlarmEventType.FIRING => firing += 1
                case AlarmEventType.RECOVERY => recovery += 1
                case AlarmEventType.NODE_UNREACHABLE => unreachable += 1
                case _ => other += 1
            }
        }
        let counts: Array<Int64> @ local! = [firing, recovery, unreachable, other]
        counts
    }

    private static exclave func joinLines(lines: ArrayList<String> @ local!,
        separator: String @ local!): String @ local! {
        let builder: StringBuilder @ local! = StringBuilder() @ local!
        var first = true
        for (line in lines) {
            if (!first) {
                builder.append(separator)
            }
            builder.append(line)
            first = false
        }
        builder.toString()
    }

    private static exclave func escape(value: String @ local!): String @ local! {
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
}
