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
package fountain::f_ui.widgets

import std.collection.ArrayList
import fountain::f_gfx.base.Bitmap
import fountain::f_gfx.geom.Vp
import fountain::f_ui.layout.*
import cangjie_tpc::charset4cj.charset.Charsets
import cangjie_tpc::charset4cj.charset.encoding.Charset
import fountain::f_ui.style.Modifier

/** 输入控件共享描述（受控值 + 回调 + 约束）。 */
public class Control {
    public let multiline: Bool
    public let value: String
    public let checked: Bool
    public let valueFloat: Float64
    public let minValue: Float64
    public let maxValue: Float64
    public let step: Float64
    public let placeholder: String
    public let label: String
    public let readOnly: Bool
    public let maxLength: Int64
    public let password: Bool
    public let onChangeText: Option<(String) -> Unit>
    public let onSubmit: Option<(String) -> Unit>
    public let onChangeBool: Option<(Bool) -> Unit>
    public let onChangeFloat: Option<(Float64) -> Unit>
    public let itemKeys: Array<String>
    public let itemTitles: Array<String>
    public let itemContents: Array<String>
    public let itemParents: Array<String>
    public let selectedKey: String
    public let expandedKeys: Array<String>
    public let allowMultiple: Bool
    public let autoCollapseCountThreshold: Int64
    public let image: Option<Bitmap>
    public let imageFit: String
    public let onSelectString: Option<(String) -> Unit>
    public let onToggleString: Option<(String) -> Unit>
    public let onChangeKeys: Option<(Array<String>) -> Unit>
    public let scrollController: Option<ScrollController>
    public let cells: Array<Array<String>>
    public let isOpen: Bool
    public let onDismiss: Option<() -> Unit>
    public let payload: String
    public let dragThresholdVp: Float64
    public let onDragStart: Option<() -> Unit>
    public let onDragEnd: Option<(Bool) -> Unit>
    public let dropAccepts: Option<(String) -> Bool>
    public let onDrop: Option<(DragEvent) -> Unit>
    public let charset: Charset
    public let anchorX: Float64
    public let anchorY: Float64
    public let anchorKey: String
    public let delayMs: Int64
    public let hoverTrigger: Bool
    public let indeterminate: Bool

    public init(multiline!: Bool = false, value!: String = "", checked!: Bool = false, valueFloat!: Float64 = 0.0,
        minValue!: Float64 = 0.0, maxValue!: Float64 = 1.0, step!: Float64 = 0.0, placeholder!: String = "",
        label!: String = "", readOnly!: Bool = false, maxLength!: Int64 = -1, password!: Bool = false,
        onChangeText!: Option<(String) -> Unit> = None, onSubmit!: Option<(String) -> Unit> = None,
        onChangeBool!: Option<(Bool) -> Unit> = None, onChangeFloat!: Option<(Float64) -> Unit> = None,
        itemKeys!: Array<String> = [], itemTitles!: Array<String> = [], itemContents!: Array<String> = [],
        itemParents!: Array<String> = [],
        selectedKey!: String = "", expandedKeys!: Array<String> = [], allowMultiple!: Bool = true,
        autoCollapseCountThreshold!: Int64 = 0, image!: Option<Bitmap> = None, imageFit!: String = "contain",
        onSelectString!: Option<(String) -> Unit> = None, onToggleString!: Option<(String) -> Unit> = None,
        onChangeKeys!: Option<(Array<String>) -> Unit> = None,
        scrollController!: Option<ScrollController> = None, cells!: Array<Array<String>> = [],
        isOpen!: Bool = false, onDismiss!: Option<() -> Unit> = None, payload!: String = "",
        dragThresholdVp!: Float64 = 4.0, onDragStart!: Option<() -> Unit> = None,
        onDragEnd!: Option<(Bool) -> Unit> = None, dropAccepts!: Option<(String) -> Bool> = None,
        onDrop!: Option<(DragEvent) -> Unit> = None, charset!: Charset = Charsets.UTF8,
        anchorX!: Float64 = -1.0, anchorY!: Float64 = -1.0, anchorKey!: String = "", delayMs!: Int64 = 0,
        hoverTrigger!: Bool = false, indeterminate!: Bool = false) {
        this.multiline = multiline
        this.value = value
        this.checked = checked
        this.valueFloat = valueFloat
        this.minValue = minValue
        this.maxValue = maxValue
        this.step = step
        this.placeholder = placeholder
        this.label = label
        this.readOnly = readOnly
        this.maxLength = maxLength
        this.password = password
        this.onChangeText = onChangeText
        this.onSubmit = onSubmit
        this.onChangeBool = onChangeBool
        this.onChangeFloat = onChangeFloat
        this.itemKeys = itemKeys
        this.itemTitles = itemTitles
        this.itemContents = itemContents
        this.itemParents = itemParents
        this.selectedKey = selectedKey
        this.expandedKeys = expandedKeys
        this.allowMultiple = allowMultiple
        this.autoCollapseCountThreshold = autoCollapseCountThreshold
        this.image = image
        this.imageFit = imageFit
        this.onSelectString = onSelectString
        this.onToggleString = onToggleString
        this.onChangeKeys = onChangeKeys
        this.scrollController = scrollController
        this.cells = cells
        this.isOpen = isOpen
        this.onDismiss = onDismiss
        this.payload = payload
        this.dragThresholdVp = dragThresholdVp
        this.onDragStart = onDragStart
        this.onDragEnd = onDragEnd
        this.dropAccepts = dropAccepts
        this.onDrop = onDrop
        this.charset = charset
        this.anchorX = anchorX
        this.anchorY = anchorY
        this.anchorKey = anchorKey
        this.delayMs = delayMs
        this.hoverTrigger = hoverTrigger
        this.indeterminate = indeterminate
    }
}

/** 进度条：受控进度 0..1 的确定模式，或 indeterminate 不定模式（绘制移动示意段，不依赖时钟）。 */
public func ProgressBar(progress: Float64, label!: String = "", indeterminate!: Bool = false,
    modifier!: Modifier = Modifier.empty(), enabled!: Bool = true, key!: String = ""): Widget {
    let safe = if (progress < 0.0) { 0.0 } else if (progress > 1.0) { 1.0 } else { progress }
    Widget(WidgetKind.ProgressBar, key: key, modifier: modifier, enabled: enabled,
        control: Some(Control(valueFloat: safe, label: label, indeterminate: indeterminate)))
}

/** 单选框：受控选中；点击或 Space/Enter 仅触发选中（onChange(true)），不会取消已选中项。 */
public func Radio(checked: Bool, label!: String = "", onChange!: Option<(Bool) -> Unit> = None,
    modifier!: Modifier = Modifier.empty(), enabled!: Bool = true, key!: String = ""): Widget {
    Widget(WidgetKind.Radio, key: key, modifier: modifier, enabled: enabled,
        control: Some(Control(checked: checked, label: label, onChangeBool: onChange)))
}

/** 单选项：key 为稳定标识，label 为显示文本。 */
public class RadioOption {
    public let key: String
    public let label: String

    public init(key: String, label: String) {
        this.key = key
        this.label = label
    }
}

func radioChoiceCallback(itemKey: String, onSelect: Option<(String) -> Unit>): Option<(Bool) -> Unit> {
    match (onSelect) {
        case Some(cb) => Some({ v: Bool => if (v) { cb(itemKey) } })
        case None => None
    }
}

/** 单选组：按 selectedKey 控制选中项；组内各选项仍为独立 Radio 节点（语义 role=radio）。 */
public func RadioGroup(options: Array<RadioOption>, selectedKey!: String = "",
    onSelect!: Option<(String) -> Unit> = None, modifier!: Modifier = Modifier.empty(),
    enabled!: Bool = true, gap!: Vp = Vp(4.0), key!: String = ""): Widget {
    let children = ArrayList<Widget>()
    for (opt in options) {
        let childKey = if (key != "") { "${key}.${opt.key}" } else { "radio-${opt.key}" }
        children.add(Radio(opt.key == selectedKey, label: opt.label,
            onChange: radioChoiceCallback(opt.key, onSelect),
            modifier: Modifier.empty().height(Vp(28.0)), enabled: enabled, key: childKey))
    }
    Column(children.toArray(), gap: gap, modifier: modifier, key: key)
}

public func TextField(value: String, onChange!: Option<(String) -> Unit> = None,
    onSubmit!: Option<(String) -> Unit> = None, placeholder!: String = "", readOnly!: Bool = false,
    maxLength!: Int64 = -1, password!: Bool = false, modifier!: Modifier = Modifier.empty(),
    enabled!: Bool = true, key!: String = "", charset!: Charset = Charsets.UTF8): Widget {
    Widget(WidgetKind.TextField, key: key, modifier: modifier, enabled: enabled,
        control: Some(Control(value: value, placeholder: placeholder, readOnly: readOnly, maxLength: maxLength,
            password: password, onChangeText: onChange, onSubmit: onSubmit, charset: charset)))
}

public func TextArea(value: String, onChange!: Option<(String) -> Unit> = None,
    onSubmit!: Option<(String) -> Unit> = None, placeholder!: String = "", readOnly!: Bool = false,
    maxLength!: Int64 = -1, rows!: Int64 = 3, modifier!: Modifier = Modifier.empty(), enabled!: Bool = true,
    key!: String = "", charset!: Charset = Charsets.UTF8): Widget {
    let safeRows = if (rows < 1) { 1 } else { rows }
    Widget(WidgetKind.TextArea, key: key, modifier: modifier, enabled: enabled,
        control: Some(Control(multiline: true, value: value, placeholder: placeholder, readOnly: readOnly,
            maxLength: maxLength, onChangeText: onChange, onSubmit: onSubmit, charset: charset)),
        flex: safeRows)
}

public func Checkbox(checked: Bool, label!: String = "", onChange!: Option<(Bool) -> Unit> = None,
    modifier!: Modifier = Modifier.empty(), enabled!: Bool = true, key!: String = ""): Widget {
    Widget(WidgetKind.Checkbox, key: key, modifier: modifier, enabled: enabled,
        control: Some(Control(checked: checked, label: label, onChangeBool: onChange)))
}

public func Switch(checked: Bool, label!: String = "", onChange!: Option<(Bool) -> Unit> = None,
    modifier!: Modifier = Modifier.empty(), enabled!: Bool = true, key!: String = ""): Widget {
    Widget(WidgetKind.Switch, key: key, modifier: modifier, enabled: enabled,
        control: Some(Control(checked: checked, label: label, onChangeBool: onChange)))
}

public func Slider(value: Float64, min!: Float64 = 0.0, max!: Float64 = 1.0, step!: Float64 = 0.0,
    onChange!: Option<(Float64) -> Unit> = None, label!: String = "", modifier!: Modifier = Modifier.empty(),
    enabled!: Bool = true, key!: String = ""): Widget {
    if (max <= min) {
        throw UiException(InvalidArgument, "Slider max 必须大于 min")
    }
    Widget(WidgetKind.Slider, key: key, modifier: modifier, enabled: enabled,
        control: Some(Control(valueFloat: value, minValue: min, maxValue: max, step: step, label: label,
            onChangeFloat: onChange)))
}
