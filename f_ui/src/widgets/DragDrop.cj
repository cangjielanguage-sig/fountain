/*
Copyright (c) 2027 WuJingrun（吴京润）
Licensed under the Apache License, Version 2.0 (the "License");
*/
package fountain::f_ui.widgets

import fountain::f_ui.style.Modifier

public class DragEvent {
    public let payload: String
    public let xVp: Float64
    public let yVp: Float64
    public let targetKey: String

    public init(payload: String, xVp: Float64, yVp: Float64, targetKey!: String = "") {
        this.payload = payload
        this.xVp = xVp
        this.yVp = yVp
        this.targetKey = targetKey
    }
}

public func Draggable(payload: String, child: Widget, onDragStart!: Option<() -> Unit> = None,
    onDragEnd!: Option<(Bool) -> Unit> = None, dragThresholdVp!: Float64 = 4.0,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    Widget(WidgetKind.Draggable, key: key, modifier: modifier, child: Some(child),
        control: Some(Control(payload: payload, dragThresholdVp: dragThresholdVp, onDragStart: onDragStart,
            onDragEnd: onDragEnd)))
}

public func DropTarget(child: Widget, onDrop!: Option<(DragEvent) -> Unit> = None,
    accepts!: Option<(String) -> Bool> = None, modifier!: Modifier = Modifier.empty(),
    key!: String = ""): Widget {
    Widget(WidgetKind.DropTarget, key: key, modifier: modifier, child: Some(child),
        control: Some(Control(dropAccepts: accepts, onDrop: onDrop)))
}
