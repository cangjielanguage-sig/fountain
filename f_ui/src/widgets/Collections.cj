/*
Copyright (c) 2027 WuJingrun（吴京润）
Licensed under the Apache License, Version 2.0 (the "License");
*/
package fountain::f_ui.widgets

import fountain::f_ui.style.Modifier

public class ScrollController {
    private var value: Float64 = 0.0
    private var valueX: Float64 = 0.0

    public init() {}

    public func offset(): Float64 { this.value }

    public func scrollTo(offset: Float64): Unit {
        this.value = if (offset < 0.0) { 0.0 } else { offset }
    }

    public func offsetX(): Float64 { this.valueX }

    public func scrollToX(offset: Float64): Unit {
        this.valueX = if (offset < 0.0) { 0.0 } else { offset }
    }
}

public func ScrollView(child: Widget, controller!: Option<ScrollController> = None,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    Widget(WidgetKind.ScrollView, key: key, modifier: modifier, child: Some(child),
        control: Some(Control(scrollController: controller)))
}

public class ListItem {
    public let key: String
    public let title: String
    public let subtitle: String

    public init(key: String, title: String, subtitle!: String = "") {
        this.key = key
        this.title = title
        this.subtitle = subtitle
    }
}

public func List(items: Array<ListItem>, selectedKey!: String = "",
    onSelect!: Option<(String) -> Unit> = None, controller!: Option<ScrollController> = None,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    let keys = items.map { it: ListItem => it.key }
    let titles = items.map { it: ListItem => it.title }
    let subs = items.map { it: ListItem => it.subtitle }
    Widget(WidgetKind.List, key: key, modifier: modifier,
        control: Some(Control(itemKeys: keys, itemTitles: titles, itemContents: subs, selectedKey: selectedKey,
            onSelectString: onSelect, scrollController: controller)))
}

public func TableView(headers: Array<String>, rows: Array<Array<String>>, rowKeys: Array<String>,
    selectedKey!: String = "", onSelect!: Option<(String) -> Unit> = None,
    controller!: Option<ScrollController> = None, modifier!: Modifier = Modifier.empty(),
    key!: String = ""): Widget {
    let keys = if (rowKeys.size == rows.size) { rowKeys } else { rows.map { _: Array<String> => "" } }
    Widget(WidgetKind.TableView, key: key, modifier: modifier,
        control: Some(Control(itemKeys: keys, itemTitles: headers, cells: rows, selectedKey: selectedKey,
            onSelectString: onSelect, scrollController: controller)))
}
