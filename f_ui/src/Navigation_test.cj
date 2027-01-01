/*
Copyright (c) 2027 WuJingrun（吴京润）
Licensed under the Apache License, Version 2.0 (the "License");
*/
package fountain::f_ui

import std.unittest.*
import std.unittest.testmacro.*
import std.collection.ArrayList
import fountain::f_gfx.base.Rgba8
import fountain::f_gfx.geom.Vp
import fountain::f_gfx.base.Bitmap
import fountain::f_ui.style.Modifier
import fountain::f_ui.widgets.*
import fountain::f_ui.layout.*
import fountain::f_ui.theme.Theme
import fountain::f_ui.runtime.*
import fountain::f_ui.events.*
import fountain::f_ui.reactive.Signal

@Test
public class NavigationTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 800.0, viewportHeightVp: 600.0)
    }

    @TestCase
    public func tabsClickAndKeyboard(): Unit {
        let selected = Signal<String>("t1")
        let app = UiApp({ =>
            Tabs([TabItem("t1", "One", content: "C1"), TabItem("t2", "Two", content: "C2"),
                TabItem("t3", "Three", content: "C3")], selectedKey: selected.value,
                onSelect: { k: String => selected.value = k },
                modifier: Modifier.empty().size(Vp(300.0), Vp(100.0)))
        }, options: opts())
        app.frame()
        let b = app.nodeBounds("root").getOrThrow()
        // click t2 (x = 150)
        app.dispatchPointer(PointerEvent(PointerKind.Down, 150.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 150.0, 10.0))
        app.frame()
        @Assert(selected.value == "t2")
        // ArrowRight -> t3
        app.dispatchKey(KeyEvent(KeyKind.Down, "ArrowRight"))
        app.frame()
        @Assert(selected.value == "t3")
        // ArrowLeft -> t2
        app.dispatchKey(KeyEvent(KeyKind.Down, "ArrowLeft"))
        app.frame()
        @Assert(selected.value == "t2")
        @Assert(b.width == 300.0)
    }

    @TestCase
    public func accordionToggle(): Unit {
        let expanded = Signal<Array<String>>(["s1"])
        let app = UiApp({ =>
            Accordion([AccordionSection("s1", "S1", content: "A1"), AccordionSection("s2", "S2", content: "A2")],
                expandedKeys: expanded.value, allowMultiple: true,
                onToggle: { k: String =>
                    var found = false
                    for (x in expanded.value) { if (x == k) { found = true } }
                    if (found) {
                        let out = ArrayList<String>()
                        for (x in expanded.value) { if (x != k) { out.add(x) } }
                        expanded.value = out.toArray()
                    } else {
                        let out = ArrayList<String>()
                        for (x in expanded.value) { out.add(x) }
                        out.add(k)
                        expanded.value = out.toArray()
                    }
                }, modifier: Modifier.empty().size(Vp(300.0), Vp(120.0)))
        }, options: opts())
        app.frame()
        // s1 expanded => s2 header y = 28 + 24 + 10 = 62
        app.dispatchPointer(PointerEvent(PointerKind.Down, 10.0, 62.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 10.0, 62.0))
        app.frame()
        @Assert(expanded.value.size == 2)
        // click s1 header again (y=10) collapse
        app.dispatchPointer(PointerEvent(PointerKind.Down, 10.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 10.0, 10.0))
        app.frame()
        @Assert(expanded.value.size == 1 && expanded.value[0] == "s2")
    }

    @TestCase
    public func bladeViewAutoCollapseThreshold(): Unit {
        let open = Signal<Array<String>>([])
        let app = UiApp({ =>
            BladeView([BladeItem("b1", "B1", content: "C1"), BladeItem("b2", "B2", content: "C2"),
                BladeItem("b3", "B3", content: "C3")], openKeys: open.value, autoCollapseCountThreshold: 2,
                onChangeKeys: { keys: Array<String> => open.value = keys },
                modifier: Modifier.empty().size(Vp(600.0), Vp(100.0)))
        }, options: opts())
        app.frame()
        app.dispatchPointer(PointerEvent(PointerKind.Down, 10.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 10.0, 10.0))
        app.frame()
        @Assert(open.value.size == 1 && open.value[0] == "b1")
        app.dispatchPointer(PointerEvent(PointerKind.Down, 198.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 198.0, 10.0))
        app.frame()
        @Assert(open.value.size == 2 && open.value[1] == "b2")
        app.dispatchPointer(PointerEvent(PointerKind.Down, 386.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 386.0, 10.0))
        app.frame()
        @Assert(open.value.size == 2 && open.value[0] == "b2" && open.value[1] == "b3")
        // 关闭 b2
        app.dispatchPointer(PointerEvent(PointerKind.Down, 198.0, 10.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 198.0, 10.0))
        app.frame()
        @Assert(open.value.size == 1 && open.value[0] == "b3")
    }

    @TestCase
    public func imageFitRenders(): Unit {
        let bmp = Bitmap(20, 10)
        bmp.fill(Rgba8(255, 0, 0, alpha: 255))
        let app = UiApp({ =>
            Column([Image(bmp, fit: ImageFit.Contain, alt: "red", modifier: Modifier.empty().size(Vp(100.0), Vp(100.0))),
                Image(Bitmap(1, 1), fit: ImageFit.Fill, modifier: Modifier.empty().size(Vp(40.0), Vp(40.0)))])
        }, options: opts())
        app.frame()
        let out = app.renderToBitmap()
        @Assert(out.width > 0 && out.height > 0)
    }
}

@Test
public class TreeTest {
    func opts(): UiOptions {
        UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 600.0, viewportHeightVp: 400.0)
    }

    @TestCase
    public func treeExpandCollapseAndSelect(): Unit {
        let expanded = Signal<Array<String>>(["root", "r1"])
        let selected = Signal<String>("")
        let nodes = [TreeNode("root", "Root"), TreeNode("r1", "R1", parentKey: "root"),
            TreeNode("r11", "R11", parentKey: "r1"), TreeNode("r2", "R2", parentKey: "root")]
        let app = UiApp({ =>
            Tree(nodes, expandedKeys: expanded.value, selectedKey: selected.value,
                onToggle: { k: String =>
                    var found = false
                    for (x in expanded.value) { if (x == k) { found = true } }
                    if (found) {
                        let out = ArrayList<String>()
                        for (x in expanded.value) { if (x != k) { out.add(x) } }
                        expanded.value = out.toArray()
                    } else {
                        let out = ArrayList<String>()
                        for (x in expanded.value) { out.add(x) }
                        out.add(k)
                        expanded.value = out.toArray()
                    }
                },
                onSelect: { k: String => selected.value = k },
                modifier: Modifier.empty().size(Vp(300.0), Vp(150.0)))
        }, options: opts())
        app.frame()
        // 4 可见行（root,r1,r11,r2）；r1 行箭头区域点击折叠
        app.dispatchPointer(PointerEvent(PointerKind.Down, 10.0, 36.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 10.0, 36.0))
        app.frame()
        @Assert(expanded.value.size == 1 && expanded.value[0] == "root")
        // 折叠后 3 行：root(0-26), r1(26-52), r2(52-78)，点击 r2 选择
        app.dispatchPointer(PointerEvent(PointerKind.Down, 150.0, 64.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 150.0, 64.0))
        app.frame()
        @Assert(selected.value == "r2")
        var roles: Array<String> = []
        for (s in app.semantics()) { if (s.role == "tree") { roles = [s.role] } }
        @Assert(roles.size == 1)
    }
}

@Test
public class ScrollViewTest {
    @TestCase
    public func scrollViewKeyboardAndController(): Unit {
        let ctrl = ScrollController()
        let rows = ArrayList<Widget>()
        for (i in 0..10) { rows.add(Button("R${i}")) }
        let app = UiApp({ =>
            ScrollView(Column(rows.toArray()), controller: Some(ctrl),
                modifier: Modifier.empty().size(Vp(200.0), Vp(80.0)))
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 400.0, viewportHeightVp: 300.0))
        app.frame()
        ctrl.scrollTo(40.0)
        app.frame()
        @Assert(ctrl.offset() == 40.0)
        @Assert(app.renderToBitmap().width > 0)
        ctrl.scrollTo(0.0)
        app.frame()
        @Assert(ctrl.offset() == 0.0)
    }
}

@Test
public class ListTableTest {
    @TestCase
    public func listAndTableSelection(): Unit {
        let items = ArrayList<ListItem>()
        for (i in 0..100) { items.add(ListItem("k${i}", "Item ${i}")) }
        let sel = Signal<String>("")
        let ctrl = ScrollController()
        let app = UiApp({ =>
            Column([
                List(items.toArray(), selectedKey: sel.value, onSelect: { k: String => sel.value = k },
                    controller: Some(ctrl), modifier: Modifier.empty().size(Vp(200.0), Vp(80.0))),
                TableView(["A", "B"], [["a1", "b1"], ["a2", "b2"]], ["r1", "r2"], selectedKey: sel.value,
                    onSelect: { k: String => sel.value = k }, modifier: Modifier.empty().size(Vp(200.0), Vp(100.0)))
            ])
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 400.0, viewportHeightVp: 300.0))
        app.frame()
        // 点击列表第 2 行 (y=40)
        app.dispatchPointer(PointerEvent(PointerKind.Down, 20.0, 40.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 20.0, 40.0))
        app.frame()
        @Assert(sel.value == "k1")
        // 点击表格第 2 行 (表格 y 起点 80，表头 28，行高 28 => 第二行中心约 80+28+28+14=150)
        app.dispatchPointer(PointerEvent(PointerKind.Down, 20.0, 150.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 20.0, 150.0))
        app.frame()
        @Assert(sel.value == "r2")
        var roles = 0
        for (s in app.semantics()) { if (s.role == "list" || s.role == "table") { roles += 1 } }
        @Assert(roles == 2)
    }
}

@Test
public class OverlayBasicTest {
    @TestCase
    public func dialogAndMenuCallbacks(): Unit {
        let dismissed = [0]
        let picked = [""]
        let app = UiApp({ =>
            Column([
                Dialog(true, "Title", message: "Msg", onClose: { => dismissed[0] += 1 },
                    modifier: Modifier.empty().size(Vp(300.0), Vp(120.0))),
                Menu(true, [MenuItem("m1", "One"), MenuItem("m2", "Two")],
                    onSelect: { k: String => picked[0] = k }, onClose: { => dismissed[0] += 1 },
                    modifier: Modifier.empty().size(Vp(160.0), Vp(56.0)))
            ])
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 400.0, viewportHeightVp: 300.0))
        app.frame()
        // Menu y starts at 120; second row center 120 + 28 + 14 = 162
        app.dispatchPointer(PointerEvent(PointerKind.Down, 20.0, 162.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 20.0, 162.0))
        app.frame()
        @Assert(picked[0] == "m2")
        // Dialog click
        app.dispatchPointer(PointerEvent(PointerKind.Down, 20.0, 20.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 20.0, 20.0))
        app.frame()
        @Assert(dismissed[0] >= 2)
    }
}

@Test
public class DragDropTest {
    @TestCase
    public func draggableToDropTarget(): Unit {
        let started = [0]
        let placed = [false]
        let dropped = [""]
        let app = UiApp({ =>
            Row([
                Draggable("payload-a",
                    Text("Drag", modifier: Modifier.empty().size(Vp(80.0), Vp(40.0))),
                    onDragStart: { => started[0] += 1 },
                    onDragEnd: { ok: Bool => placed[0] = ok },
                    modifier: Modifier.empty().size(Vp(80.0), Vp(40.0))),
                DropTarget(Text("Drop", modifier: Modifier.empty().size(Vp(100.0), Vp(50.0))),
                    onDrop: { ev: DragEvent => dropped[0] = ev.payload },
                    modifier: Modifier.empty().size(Vp(100.0), Vp(50.0)))
            ])
        }, options: UiOptions(theme: Theme.light(), dpr: 1.0, viewportWidthVp: 400.0, viewportHeightVp: 300.0))
        app.frame()
        // 按下后移动小于阈值不开始拖拽
        app.dispatchPointer(PointerEvent(PointerKind.Down, 20.0, 20.0))
        app.dispatchPointer(PointerEvent(PointerKind.Move, 21.0, 21.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 21.0, 21.0))
        app.frame()
        @Assert(started[0] == 0)
        // 超过阈值拖到目标释放
        app.dispatchPointer(PointerEvent(PointerKind.Down, 20.0, 20.0))
        app.dispatchPointer(PointerEvent(PointerKind.Move, 120.0, 20.0))
        app.dispatchPointer(PointerEvent(PointerKind.Up, 120.0, 20.0))
        app.frame()
        @Assert(started[0] == 1 && placed[0] && dropped[0] == "payload-a")
    }
}
