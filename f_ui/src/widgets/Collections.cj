/*
Copyright (c) 2027 WuJingrun（吴京润）
Licensed under the Apache License, Version 2.0 (the "License");
*/
package fountain::f_ui.widgets

import fountain::f_ui.style.Modifier

public class ScrollController {
    private var value: Float64 = 0.0

    public init() {}

    public func offset(): Float64 { this.value }

    public func scrollTo(offset: Float64): Unit {
        this.value = if (offset < 0.0) { 0.0 } else { offset }
    }
}

public func ScrollView(child: Widget, controller!: Option<ScrollController> = None,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    Widget(WidgetKind.ScrollView, key: key, modifier: modifier, child: Some(child),
        control: Some(Control(scrollController: controller)))
}
