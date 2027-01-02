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

import fountain::f_gfx.base.Bitmap
import fountain::f_ui.style.Modifier

public enum ImageFit {
    | Cover
    | Contain
    | Fill
    | NoFit

    public func toString(): String {
        match (this) {
            case Cover => "cover"
            case Contain => "contain"
            case Fill => "fill"
            case NoFit => "none"
        }
    }
}

public func Image(bitmap: Bitmap, fit!: ImageFit = ImageFit.Contain, alt!: String = "",
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    Widget(WidgetKind.Image, key: key, modifier: modifier,
        control: Some(Control(image: Some(bitmap), imageFit: fit.toString(), label: alt)))
}

public class TabItem {
    public let key: String
    public let title: String
    public let content: String

    public init(key: String, title: String, content!: String = "") {
        this.key = key
        this.title = title
        this.content = content
    }
}

public func Tabs(items: Array<TabItem>, selectedKey!: String = "", onSelect!: Option<(String) -> Unit> = None,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    let keys = items.map { it: TabItem => it.key }
    let titles = items.map { it: TabItem => it.title }
    let contents = items.map { it: TabItem => it.content }
    let sel = if (selectedKey == "" && keys.size > 0) { keys[0] } else { selectedKey }
    Widget(WidgetKind.Tabs, key: key, modifier: modifier,
        control: Some(Control(itemKeys: keys, itemTitles: titles, itemContents: contents, selectedKey: sel,
            onSelectString: onSelect)))
}

public class AccordionSection {
    public let key: String
    public let title: String
    public let content: String

    public init(key: String, title: String, content!: String = "") {
        this.key = key
        this.title = title
        this.content = content
    }
}

public func Accordion(sections: Array<AccordionSection>, expandedKeys!: Array<String> = [],
    allowMultiple!: Bool = true, onToggle!: Option<(String) -> Unit> = None,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    let keys = sections.map { it: AccordionSection => it.key }
    let titles = sections.map { it: AccordionSection => it.title }
    let contents = sections.map { it: AccordionSection => it.content }
    Widget(WidgetKind.Accordion, key: key, modifier: modifier,
        control: Some(Control(itemKeys: keys, itemTitles: titles, itemContents: contents, expandedKeys: expandedKeys,
            allowMultiple: allowMultiple, onToggleString: onToggle)))
}

public class BladeItem {
    public let key: String
    public let title: String
    public let content: String

    public init(key: String, title: String, content!: String = "") {
        this.key = key
        this.title = title
        this.content = content
    }
}

/** 刀片视图：水平 BladeItem 面板，超过 autoCollapseCountThreshold 时自动折叠最早打开的面板。 */
public func BladeView(items: Array<BladeItem>, openKeys!: Array<String> = [],
    autoCollapseCountThreshold!: Int64 = 0, onChangeKeys!: Option<(Array<String>) -> Unit> = None,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    let keys = items.map { it: BladeItem => it.key }
    let titles = items.map { it: BladeItem => it.title }
    let contents = items.map { it: BladeItem => it.content }
    Widget(WidgetKind.BladeView, key: key, modifier: modifier,
        control: Some(Control(itemKeys: keys, itemTitles: titles, itemContents: contents, expandedKeys: openKeys,
            autoCollapseCountThreshold: autoCollapseCountThreshold, onChangeKeys: onChangeKeys)))
}

public class TreeNode {
    public let key: String
    public let title: String
    public let parentKey: String
    public let content: String

    public init(key: String, title: String, parentKey!: String = "", content!: String = "") {
        this.key = key
        this.title = title
        this.parentKey = parentKey
        this.content = content
    }
}

public func Tree(nodes: Array<TreeNode>, expandedKeys!: Array<String> = [], selectedKey!: String = "",
    onToggle!: Option<(String) -> Unit> = None, onSelect!: Option<(String) -> Unit> = None,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    let keys = nodes.map { it: TreeNode => it.key }
    let titles = nodes.map { it: TreeNode => it.title }
    let contents = nodes.map { it: TreeNode => it.content }
    let parents = nodes.map { it: TreeNode => it.parentKey }
    Widget(WidgetKind.Tree, key: key, modifier: modifier,
        control: Some(Control(itemKeys: keys, itemTitles: titles, itemContents: contents, itemParents: parents,
            expandedKeys: expandedKeys, selectedKey: selectedKey, onToggleString: onToggle, onSelectString: onSelect)))
}

public func Dialog(open: Bool, title: String, message!: String = "",
    onClose!: Option<() -> Unit> = None, content!: Option<Widget> = None,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    Widget(WidgetKind.Dialog, key: key, modifier: modifier, text: title, child: content,
        control: Some(Control(label: title, placeholder: message, isOpen: open, onDismiss: onClose)))
}

public class MenuItem {
    public let key: String
    public let label: String
    public init(key: String, label: String) { this.key = key; this.label = label }
}

public func Menu(open: Bool, items: Array<MenuItem>, onSelect!: Option<(String) -> Unit> = None,
    onClose!: Option<() -> Unit> = None, anchorX!: Float64 = -1.0, anchorY!: Float64 = -1.0,
    anchorKey!: String = "",
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    let keys = items.map { it: MenuItem => it.key }
    let labels = items.map { it: MenuItem => it.label }
    Widget(WidgetKind.Menu, key: key, modifier: modifier,
        control: Some(Control(itemKeys: keys, itemTitles: labels, isOpen: open, onSelectString: onSelect,
            onDismiss: onClose, anchorX: anchorX, anchorY: anchorY, anchorKey: anchorKey)))
}

/** Tooltip：受控 `show` 模式（按 delayMs 延迟显示）；`hover=true` 时还可在悬停触发区后自动探测显示。 */
public func Tooltip(show: Bool, message: String, delayMs!: Int64 = 0, hover!: Bool = false,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    Widget(WidgetKind.Tooltip, key: key, modifier: modifier, text: message,
        control: Some(Control(label: message, isOpen: show, delayMs: delayMs, hoverTrigger: hover)))
}

/** 目标包装 Tooltip：把目标的布局盒作为 hover 触发区，消息气泡由 overlay 通道锚定绘制。 */
public func Tooltip(target: Widget, message: String, delayMs!: Int64 = 400, key!: String = ""): Widget {
    Widget(WidgetKind.Tooltip, key: key, child: Some(target), text: message,
        control: Some(Control(label: message, delayMs: delayMs, hoverTrigger: true)))
}
