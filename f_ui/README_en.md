# f_ui

The **declarative UI kernel** of the GUI library: fine-grained reactivity, bindings, layout, theme and styling, immutable widget descriptions with a retained reconciler, event/focus/hit testing, semantics export and diagnostics. `UiApp` paints the retained tree into an `f_gfx` `DrawScene` and can render headlessly to bitmaps without any window or platform code.

Depends only on `f_gfx` (drawing/geometry) and `f_font` (text measurement/glyphs), pure Cangjie; no `f_base` / `f_svg`, no filesystem access, no threading assumptions.

> Overall design: [`docs/图形界面库设计.md`](../docs/图形界面库设计.md) §3, §6, §7; module spec: [`doc/spec/add-f-ui/`](doc/spec/add-f-ui/).

## Scope and boundaries

- **Implemented**: `Signal` / `Readable` / `Computed` / `Effect` / `Scope`, `batch` / `untracked` / `modify`, bindings and projections, `Constraints` / `UiEnv` (dpr / fontScale / safe area / breakpoints), `Row` / `Column` (Flex), `Stack`, `Grid`, `Spacer`, `AspectRatio`, theme tokens and `ThemeScope`, `Modifier` chains and state overlays, `glass` material, widgets `Text` / `Button` / `Canvas` / `ThemeScope` / `Listener`, `Keyed` / `ForEach`, retained reconciliation with key reuse, build/layout/paint dirty frames, capture→target→bubble event dispatch, hit testing, focus ring with Tab/Enter, semantics export, `UiStats` / `UiLimits` / diagnostics, headless `renderToBitmap`.
- **Added in follow-up changes beyond the first phase**: platform windows/event loops/IME/text editing/selection/clipboard (`f_view`/`f_view_wasm`), overlays and multi-overlay zIndex, animations/transitions/multi-type Animated and spring, scroll views and virtualized lists, CSS stylesheet parsing and RTL, the `@Widget` macro, GPU batch encoding / EGL+GLES3 hardware backend / WebGPU encoding, and native accessibility bridges (CSS remains a practical subset; Bidi/GSUB/vertical text remain simplified; see limitations below).

## Dependency and installation

```toml
[dependencies]
  "fountain::f_gfx" = { path = "../fountain/f_gfx" }
  "fountain::f_font" = { path = "../fountain/f_font" }
```

Version `1.3.2036`, `cjc-version = "1.3.0"`, `output-type = "dynamic"`, compile flags `--dy-std -O2`; registered in the repository `.modules` file.

## Subpackages and API summary

| Subpackage | Responsibility | Main entry points |
| --- | --- | --- |
| `fountain::f_ui.reactive` | Fine-grained reactivity | `Readable<T>` (`get()`), `Signal<T>` (`value` read/write, `version`, `modify`, `observerCount`), `Computed<T>`, `Effect`, `Scope` (`effect` / `computed` / `child` / `dispose`), `batch`, `untracked`, `flushEffects`, `neverEqualSignal`, `EqualityPolicy`, `ReactiveException` |
| `fountain::f_ui.binding` | Bindings and projections | `Binding<T>` (`get` / `set` / `lastError` / `pendingValue` / `commit` / `cancel` / `withValidator` / `map`), `bindingOf(signal, mode!, writeBack!)`, `projectBinding(...)`, `BindingMode`, `BindingWriteBack`, `BindingResult` |
| `fountain::f_ui.layout` | Constraints, environment, text measurement, errors/limits | `Constraints`, `UiEnv`, `Insets`, `Alignment`, `Breakpoint`, `LayoutBox`, `TextMeasurer`, `TextMeasureResult`, `UiException` / `UiErrorKind`, `UiLimits` |
| `fountain::f_ui.theme` | Theme tokens and roles, diagnostics | `Theme` (`light` / `dark` / `withFontFamily` / `withGlass` / `withExtra` / `customToken`), `ThemeController`, `TextStyleToken`, `ThemeColors`, `TypographyTokens`, `SpacingTokens`, `RadiusTokens`, `ShadowSpec` / `ShadowTokens`, `GlassTokens`, `RoleStyle` / `RoleStyles`, `StateStyle`, `DiagnosticKind`, `LayoutDiagnostic` |
| `fountain::f_ui.style` | Modifiers and style resolution | `Modifier` (`padding` / `background` / `border` / `borderRadius` / `width` / `height` / `size` / `align` / `opacity` / `glass` / `id` / `then`), `ModifierPhase`, `InteractionFlags`, `ResolvedStyle`, `resolveStyle`, `modifierLayout` |
| `fountain::f_ui.widgets` | Immutable widgets and builders | `Widget` / `WidgetKind`, `Text`, `Button`, `Row`, `Column`, `Stack`, `Grid`, `Spacer`, `AspectRatio`, `ThemeScope`, `Canvas`, `Listener`, `Keyed`, `ForEach`, `Flex`, `Justify`, `CrossAlign`, `DrawContext` |
| `fountain::f_ui.events` | Input events | `PointerEvent` / `PointerKind`, `KeyEvent` / `KeyKind` |
| `fountain::f_ui.runtime` | Reconciliation, layout, painting, events and queries | `UiApp`, `UiOptions`, `FrameResult`, `SemanticsNode`, `UiStats` |

The root package `fountain::f_ui` re-exports all subpackages. Units `Vp` / `Px` come from `f_gfx.geom`; size parameters are built with `Vp(8.0)` (the `.vp` extension follows `f_gfx` import rules).

## Quick start

```cangjie
import fountain::f_gfx.geom.*
import fountain::f_font.engine.TextEngine
import fountain::f_ui.*

let engine = TextEngine()
engine.register(fontBytes, "Sans")
let count = Signal<Int64>(0)

let app = UiApp({ =>
    Column([
        Text("计数：" + count.value.toString()),
        Button("+1", onClick: { => count.value = count.value + 1 },
            modifier: Modifier.empty().size(Vp(120.0), Vp(40.0))),
        Row([
            Text("A"),
            Spacer(),
            Text("B")
        ], gap: Vp(8.0))
    ], gap: Vp(8.0), padding: Vp(16.0))
}, options: UiOptions(
    theme: Theme.light().withFontFamily("Sans"),
    viewportWidthVp: 400.0,
    viewportHeightVp: 300.0,
    textEngine: Some(engine)
))

let bitmap = app.renderToBitmap()          // first frame + paint
app.dispatchPointer(PointerEvent(PointerKind.Move, 70.0, 70.0))
app.frame()                               // hover: paint-only, no rebuild/relayout
let stats = app.stats()
let sems = app.semantics()
```

## Reactive kernel (`reactive`)

- `Signal<T>` (`T <: Equatable<T>`): `value` read/write; default equality uses `==` (equal writes do not bump version or notify); custom `compare!` or `EqualityPolicy.Never` supported; `modify(fn)` mutates in place and force-notifies (throwing callbacks do not notify); `Readable<T>` exposes `get()` only.
- `Computed<T>`: lazy + cached; upstream changes mark dirty and propagate; recomputes on read after clearing old dependencies, avoiding glitches; dynamic/branching dependencies release cleanly.
- `Effect`: runs only when dirty during `flushEffects()` at frame start; coalesced per batch; writing its own dependency re-runs once after the current pass (`maxReentry` default 100, exceeding throws `ReactiveException`).
- `batch(fn)`: notifications deduplicated and delivered at the outermost exit, even when the callback throws. `untracked(fn)`: reads create no dependency.
- `Scope`: manages `effect` / `computed` / `child`, disposes in reverse order, idempotent.

## Bindings (`binding`)

- `bindingOf(signal, mode!: OneWay|TwoWay|OneShot, writeBack!: Immediate|OnCommit, compare!)`: defaults to `OneWay`; writes only in `TwoWay`; equal values are not written; `set` returns `BindingResult{ok, status, error}`.
- Validation: `withValidator(predicate, message)`; failures or throwing validators keep the source unchanged and record `lastError()`, cleared on the next success.
- Projection: `projectBinding(rootSignal, getField, setField, mode!)`; multiple projected writes in one batch coalesce; the root model implements `Equatable`.
- Write-back timing: under `OnCommit`, `set` stages a candidate (`pendingValue()`), `commit()` validates and writes, `cancel()` drops it.
- `map<U>(toView, fromView)` converts types; conversion failures return invalid without overwriting the source.

## Layout (`layout` and runtime layout)

- `Constraints(minWidth, maxWidth, minHeight, maxHeight)`: `loose` / `tight` / `unbounded`; invalid (negative or min > max) throws `UiException(InvalidArgument)`.
- `UiEnv`: `dpr`, `fontScale`, viewport, safe area `Insets`, `reduceTransparency`, `reduceMotion`; `vpToPx(v) = v*dpr`, `fpToPx(fp) = fp*fontScale*dpr`; `breakpointVp()`: `compact < 600vp`, `medium < 840vp`, otherwise `expanded`.
- Containers: `Row` / `Column` (`gap`, `padding`, `justify`, `align`, `Flex(weight, child)`, `Spacer()` with default flex 1); `Stack` (nine-grid `Alignment`); `Grid(columns, gap)` with equal column widths and row height = tallest child; `AspectRatio(ratio, child)`.
- Text measurement: `TextMeasurer(engine, maxEntries!)` measures via `f_font` `TextEngine.layout` with caching (identical content/style/constraints do not re-measure); unregistered families fall back to zero width with `fontSize × lineHeight` placeholder height and a `MissingFont` diagnostic; `Text(wrap: false)` wider than available truncates and records `TextTruncated`.
- Two-level cache: node layout cache keyed by constraints; unchanged subtrees are not re-laid out; text measurement has its own cache.
- Overflow: children exceeding the main axis record `Overflow` diagnostics (node path, axis, desired/available). Exceeding `UiLimits.maxNodes` or `maxTreeDepth` throws `UiException(LimitExceeded)`.

## Theme and styling (`theme` / `style`)

- `Theme.light()` / `Theme.dark()` ship complete default tokens (semantic colors, typography scales, spacing, radii, shadows, `glassSurface`, and `text` / `label` / `button` / `surface` role styles); default text/background and button pairs pass AA contrast (>= 4.5:1); `withFontFamily` / `withGlass` / `withExtra` return new themes.
- `ThemeScope(theme, child)` overrides locally; `ThemeController` holds a `Signal<Theme>` for light/dark switching with rebuild; missing custom tokens fall back via `customToken(key, diagnostics!, nodePath!)` and record `MissingToken`.
- `Modifier`: immutable chain, later writes override earlier ones, `then` concatenates in order; each op is tagged by phase (Layout / Paint / Event), paint-only modifiers never trigger layout; `modifierLayout(modifier)` extracts `padding` / `width` / `height` / `align`.
- Style priority: tokens -> role style -> local `Modifier` -> state overlays (order hover -> press -> focus -> disabled, later wins). `resolveStyle(role, modifier, flags, theme, env)` produces `ResolvedStyle`.
- Glass: `Modifier.glass()` reads `GlassTokens` from the theme and draws an `f_gfx` glass command; `UiOptions.reduceTransparency = true`, `opaqueFallback` or `quality = Off` switches to an opaque fallback, increments `glassFallbacks` and records `GlassFallback`; text is drawn after glass and never blurred.

## Widgets and runtime (`widgets` / `events` / `runtime`)

### Widgets and reconciliation

- The view is a plain function `() -> Widget` returning immutable `Widget` values; conditionals use language `if` / `match`; lists use `ForEach(items, key, builder)` (wrapping items with `Keyed`). `Listener` hosts parent pointer/key handlers; `Canvas(onDraw: (DrawContext) -> Unit, modifier!)` provides read-only custom drawing (`DrawContext{canvas, x, y, width, height, theme, env}`).
- Paths: root is `root`; a child is `root/<key>` (when keyed) or `root/<Kind>[index]` (unkeyed); stable across rebuilds and used by `nodeBounds(path)`, `requestFocus(path)`, `hitTest`, semantics ids and diagnostics.
- Reconciliation: nodes with the same key (or same position + same kind when unkeyed) reuse identity and focus; key/type changes rebuild and dispose; field and phase-aware Modifier comparison decides layout vs paint changes; only changed nodes count in `UiStats.rebuilds`.
- Frame `UiApp.frame()`: process events -> `flushEffects()` -> when needed evaluate `view()` (collecting dependencies then subscribing) and reconcile -> lay out only dirty layout trees -> rebuild `DrawScene` only when painting is needed. Frames with no work return `FrameResult.NoWork` without rebuild/layout/paint.
- Subscriptions: signals read by `view()` are tracked by `UiApp` and re-collected next frame; branch switches, node removal or `dispose()` unsubscribe automatically (`Signal.observerCount()` verifies).

### Events, hit testing and focus

- Events: `app.dispatchPointer(PointerEvent(kind, xVp, yVp))`, `app.dispatchKey(KeyEvent(kind, key, shift!, ctrl!, alt!, meta!))`; processed at the start of the next frame. `PointerKind.Move/Enter/Leave/Down/Up`; key names such as `"Tab"`, `"Enter"`, `" "`.
- Hit testing: reverse paint order over layout geometry picks the deepest node; `app.hitTest(px, py)`; outside boxes miss.
- Dispatch: capture (root -> parent) -> target -> bubble (parent -> root); `onPointer` / `onKey` returning `true` consumes and stops; `Button` fires `onClick` on release over the same pressed button and consumes the event (no parent bubble); disabled `Button` never clicks but events may still bubble. Pointer `Move` updates the hover chain, `Down`/`Up` maintain press, state changes only mark paint dirty.
- Focus: `Tab` cycles focusable `Button`s skipping disabled ones, `Shift+Tab` reverses; `Enter` / space activates the focused button; `onFocus` / `onBlur` callbacks; rebuilds keep focus on the same node; removing the focused node moves focus to the next focusable node (or clears it); key events bubble from the focused node to the root.
- Semantics: `app.semantics()` exports `SemanticsNode{id, role, label, value, enabled, focused, bounds}`; roles are `text` / `button` / `canvas` / `group`; `bounds` share the exact layout geometry used by hit testing and painting.

### Queries and rendering

`UiApp` methods: `frame()`, `requestFrame()`, `dispatchPointer` / `dispatchKey`, `setViewport(widthVp, heightVp)`, `setTheme(theme)`, `environment(): UiEnv`, `setEnvironment(dpr!, fontScale!, safeArea!, reduceTransparency!, reduceMotion!)` (runtime environment update preserving node identity/focus/semantics ids; no extra work when unchanged; invalid values throw `InvalidArgument`), `breakpoint()`, `paintScene(): DrawScene`, `renderToBitmap(): Bitmap`, `render(bitmap): RenderStats`, `hitTest(px, py): Option<String>`, `nodeBounds(path): Option<Rect>`, `focusId(): Option<String>`, `requestFocus(path): Bool`, `semantics()`, `stats(): UiStats`, `textEngine()`, `dispose()`.

`UiOptions`: `theme`, `dpr`, `fontScale`, `viewportWidthVp` / `viewportHeightVp`, `safeArea`, `reduceTransparency`, `reduceMotion`, `diagnosticsEnabled`, `textEngine`, `limits`.

`UiStats`: `frameIndex`, `rebuilds`, `layouts`, `paints`, `nodesCreated`, `nodesReused`, `nodesDisposed`, `activeSubscriptions`, `textMeasureCount`, `glassFallbacks`, `diagnostics: ArrayList<LayoutDiagnostic>`, `frameNs` / `buildNs` / `layoutNs` / `paintNs`. With `diagnosticsEnabled = false` statistics are not updated and outputs are unchanged.

`UiLimits`: `maxNodes = 10000`, `maxTreeDepth = 64`, `maxEffectReentry = 100`, `maxTextCacheEntries = 4096`.

## Performance budgets and measurements

Environment: WSL Ubuntu-24.04, `cjc 1.3.0-alpha`, `-O2`, single-threaded headless, fixed synthetic font and a ~1100-node UI tree (100 rows x 10 children + root); `runUiBench` uses 1 warmup and 5 samples, reporting the median; `cjpm.toml` fixes `-O2`.

| Benchmark | Scenario | Budget | Measured median | Measured P95 |
| --- | --- | --- | --- | --- |
| `ui-incremental-1000` | change one text signal -> one frame (view evaluation + reconcile + affected layout + draw scene) | <= 4 ms | 1.71 ms | 2.56 ms |
| `ui-hover-paint-1000` | pointer hover toggle -> interaction paint frame (no rebuild/layout/text re-measure) | <= 2 ms | 0.42 ms | 0.55 ms |
| `ui-cold-mount-1000` | first build + reconcile + layout + text measure + draw scene for ~1100 nodes | <= 20 ms | 11.52 ms | 12.16 ms |

How to run:

```bash
source /path/to/cangjie.sh
cd f_ui
cjpm test --filter "UiBenchTest" --show-all-output
```

## Tests

```bash
source /path/to/cangjie.sh
cd f_ui
cjpm test
```

118 test cases (`fountain::f_ui`): reactive 6, binding 4, layout 7, theme/style 15, input/navigation/overlay/drag controls 15, box model and text ellipsis 4, animation runtime 5, services/editing 4, runtime/events/focus/semantics/diagnostics 8, benchmarks/overview 2, final polish 12, completeness (input viewport, overlay stack, drag inertia, percent/elliptical radii, multi-type Animated and spring, CSS/RTL/macro) 12, advanced CSS (@media/@supports/@layer/calc/selector list/HSL/inheritance) 3, CSS boundaries (@keyframes/animation sampling/:has/@font-face/units/pseudo-elements/selectors) 6, progress bar and radio buttons (ProgressBar/Radio/RadioGroup) 3. Tests use an in-tree minimal synthetic TrueType builder (`src/FontFixtures_test.cj`); no external font binaries.

## Downstream integration

- `f_view_core` / `f_view` / `f_view_wasm`: translate platform events into `PointerEvent` / `KeyEvent` for `UiApp.dispatchPointer/dispatchKey`, call `frame()` as needed and present `paintScene()` or `renderToBitmap()`; font bytes are read by the platform and injected into `TextEngine`.
- Phase 4: text editing/IME/selection, `Overlay` / `Modal`, animations/transitions, scroll/virtualized lists and the `@Widget` macro syntax sugar extend this module's widget and frame model.
- Phase 5: accessibility bridging builds on `semantics()`; full CSS stylesheets/RTL, imperative UI transactions and GPU `Painter` are separate changes.


## Widgets and runtime capabilities (add-f-ui-widgets)

- Controls: `TextField`/`TextArea` (masking, readOnly, placeholder, maxLength, submit, Enter newline), `Checkbox`, `Switch`, `Slider`, `Image` (Contain/Cover/Fill/NoFit), `ScrollView` + `ScrollController`, `List`/`ListItem`, `TableView`, `Tabs`/`TabItem`, `Tree`/`TreeNode`, `Accordion`/`AccordionSection`, `BladeView`/`BladeItem` (`AutoCollapseCountThreshold` auto-collapses the oldest open blade), `Dialog`, `Menu`/`MenuItem`, `Tooltip`, `Draggable`/`DropTarget` (4vp threshold, accepts filter, drag preview overlay, modal restriction, Esc cancel).
- Style/theme: `ColorCodec.parse` (#RGB/#RRGGBB/#RRGGBBAA/named), `Modifier.foreground/background/border/borderSide/backgroundGradient/backgroundImage/borderRadius`, `Modifier.font(...)` with italic, per-side `paddingEach`/`marginEach`, `textAlign`, `textOverflow(Clip|Ellipsis)`, `clip()`, `StateStyle` radius/opacity/shadow, `Theme.motion`/`withMotion`; override order: theme -> role -> state -> local Modifier -> animation instant value.
- Animation runtime: `Modifier.transition(...)` animates opacity/background/borderColor/radius with retargeting from the current interpolated value; frames are scheduled only while animations are active and stop when settled; `reduceMotion` completes transitions immediately; Dialog/Menu/Tooltip fade in on open; deterministic clock via `setClockMs`/`advanceClockMs`, `isAnimating()`, `resolvedStyleOf(path)`.
- Editing/services: `TextEditOps` (UTF-8 rune boundaries, selection, replace/delete), Ctrl/Cmd+A/C/X/V via `ClipboardService` with per-control charset via `charset4cj` (`TextCodec`, default UTF-8), IME preedit/commit/cancel via `ImeService`/`ImeEvent` with focus lifecycle; `UiOptions.clipboard/ime` injected by `f_view_core`/`f_view`/`f_view_wasm`; missing services degrade safely and increment `UiStats.clipboardUnavailable`.
- Mouse caret placement/drag selection, cross-line selection, wheel/scrollbar painting, CSS transforms/radial gradients, overlay channel/focus trap, IME/clipboard services and `Animated` are implemented in the follow-up changes summarized in the Chinese README and in `doc/verify-*.md`; platform verification scope is documented in `f_view`/`f_view_wasm` READMEs.

## Final polish (add-f-ui-final-polish)

- Transform-aware hit testing: `UiApp.hitTest`, pointer dispatch, Tooltip hover and control pointer handling map the pointer through the inverse of `nodePaintTransform` (translate/scale/rotate about the node center); layout and `nodeBounds` stay untransformed.
- Glyph-accurate text selection: TextField/TextArea line boxes, cumulative advances, line height, caret/selection rectangles, mouse index mapping, vertical arrow moves and `imeCursorRect` share `TextMeasurer` glyph metrics (`UiApp.caretRectOf(path)` exposes the caret rect); missing fonts fall back to 8vp/20vp; password mode maps runes to `*` while preserving newline offsets.
- Tooltip hover: `Tooltip(show, message, delayMs, hover: Bool = false)` starts a `delayMs` timer on hovering the trigger box, cancels/hides on leave, hides on press until re-entry, and re-arms after leaving; controlled `show` keeps prior behavior.
- Drag auto-scroll: while dragging with the pointer inside the top/bottom 28vp edge zone of the nearest `ScrollView`/`List`/`TableView`, scrolls 4..8vp per pointer move and per frame (linear with depth), lays out before hit-testing and stops on leave/release.
- Per-corner border radius: `Modifier.borderRadiusEach(topLeft, topRight, bottomRight, bottomLeft)` and `ResolvedStyle.radius*Px`; backgrounds, gradients, glass fallback, strokes, shadows, background-image clipping and `clip()` use the four-corner path with CSS radius clamping.
- `Animated` wrapper: `Animated(target, builder, spec, key)` with `WidgetKind.Animated` interpolates via `TransitionSpec`/`EasingKind` on the UI clock, retargets from the current value, rebuilds children per frame, jumps on initial/reduceMotion/zero-duration, and stops frame scheduling when settled.
## Completeness (add-gui-completeness)

- Input viewport scrolling (TextField horizontal, TextArea both axes, caret kept visible, `inputScrollOf`), password selection highlight over star layout.
- `Tooltip(target, message, delayMs, key)` wrapper + overlay fade (`tooltipOpacityOf`); `Modifier.zIndex` overlay stacking with multiple dialogs/menus/tooltips and topmost-z Esc/outside handling.
- ScrollView horizontal offset (`ScrollController.offsetX`, `scrollOffsetX`); drag auto-scroll on all four edges with hold-time acceleration (up to 4x) and 0.82-decay inertia.
- `borderRadiusEachPercent` / `borderRadiusElliptical` with CSS radius clamping; per-corner radius transitions.
- `AnimatedColor`, `AnimatedTransform`, `AnimatedSize`, spring-mode `Animated(..., spring: Some(SpringSpec))` and `ui-animated-frame-16ms` benchmark.
- `StyleSheet` parser (selectors/combinators/pseudo/variables/!important/common properties), `LayoutDirection.Rtl` mirroring, `@Widget` macro, vertical text (`Modifier.verticalText()` with `vhea/vmtx` and non-CJK glyph rotation), and `f_font` GSUB feature filtering/type-1 single substitution/type-4 ligatures and UAX#9 explicit embedding/override (see `f_font` README).
- Advanced CSS: `@media` (width/height/orientation/prefers-color-scheme/prefers-reduced-motion), `@supports`, `@layer`, `calc()/min()/max()/clamp()`, attribute selectors (`= ~= ^= $=`), sibling combinators (`+`/`~`), `:not/:nth-child/:is/:where`, `rgb()/rgba()/hsl()`, `linear-gradient()`, `color`/`font` inheritance, `StyleSheet.parseColor()` and `modifierFor(..., media: CssMedia, parent: Option<ResolvedStyle>)`; the parser fixes math-function comma tokenization, HSL hue-sector clamping and top-level splitting of `:is()`/comma selector lists.

### CSS boundaries (add-gui-final-boundaries)

- `@keyframes`: parses `from`/`to`/percentage frames into `CssKeyframes` (`StyleSheet.keyframes(name)`); `animation` shorthand and `animation-name/-duration/-delay/-timing-function/-iteration-count/-direction` parse into `CssAnimation` (`animationFor`/`animationForElement`, including `cubic-bezier`, `infinite` and `alternate`); `sampleKeyframes(name, t, media)` and `sampleAnimation(anim, timeMs, media)` sample into a `Modifier` (opacity, color/background-color/border-color, transform, border-radius, width/height).
- `@font-face`: parses `font-family`/first `url()`/`format()`/`font-weight`/`font-style` into `CssFontFace` (`fontFaces()`, `fontFaceFor(family)`); font byte loading stays with the platform/runtime.
- Selectors: `:has(selector)` (descendant and `> ` direct child, argument counted in specificity), `:empty`, `:only-child`, `:nth-last-child()`, attribute `*=`/`|=`, top-level comma splitting for `:is/:where/:not`.
- Units: `vw/vh/vmin/vmax` from `CssMedia` viewport, `rem` from `:root`/`html` `font-size` (default 16), `em` from the element's computed font size (inherited `parent` or 16), `%` from per-property base (width/padding/margin/border-radius/transform use viewport width, height uses viewport height, font-size uses parent font size); also inside `calc()/min()/max()/clamp()`.
- Pseudo-elements: `::before`/`::after` rules are excluded from the element's own style; `StyleSheet.pseudoElement(el, which)` / `pseudoElementForElement` return `CssPseudoElement(content, modifier)`.

### Progress bar and radio buttons (ProgressBar / Radio)

- `ProgressBar(progress, label!, indeterminate!, modifier!, enabled!, key!)`: clamps progress to 0..1 and paints a track plus primary fill; a non-empty `label` renders `label percentage%` above the bar; `indeterminate=true` paints a fixed center segment (no clock animation); semantics are `role="progressbar"` with `value="50%"` or `"indeterminate"`; not focusable.
- `Radio(checked, label!, onChange!, modifier!, enabled!, key!)`: ring + inner dot; click or Space/Enter only fires `onChange(true)` when unchecked (cannot be deselected by clicking); semantics `role="radio"` with `value="true"/"false"`; focusable and Tab-reachable.
- `RadioGroup(options: Array<RadioOption>, selectedKey!, onSelect!, modifier!, enabled!, gap!, key!)`: convenience factory building independent `Radio` nodes in a controlled Column (child keys `<key>.<option>` or `radio-<option>`); mutual exclusion is driven by the caller updating `selectedKey`; each option remains its own radio semantics node.
- Limits: the indeterminate bar is a static indicator, not a continuous animation; `Radio` has no built-in arrow-key movement inside a group (Tab moves focus, Space/Enter selects).
- Remaining limitations: overlay sorting has no arbitrary z-context; tooltip wrapper tracks the target layout box; CSS covers the subset above plus `@keyframes`/`animation-*` (sampling driven by the caller), `:has()`, `@font-face` declarations (not font loading), `vw/vh/vmin/vmax/rem/em/%`, `::before/::after` evaluation (returns content and Modifier, no automatic nodes), `:empty/:only-child/:nth-last-child()` and attribute `*=`/`|=`; no full CSS3 layout, imperative stylesheet injection or complex relative selectors; GSUB supports ScriptList/language-system selection (`TextStyle.scriptTag/languageTag`), lookup type 1/4 and vertical `vert/vrt2`; GPOS supports `kern/vkrn` pairs (lookup type 2 format 1/2 and type 9 extension); UAX#9 covers explicit embeddings/overrides/isolates, W1-W7, N0 bracket pairs, N1-N2, I1-I2 and L1/L2; Arabic/Indic joining, GPOS mark positioning and multi-line paragraph bidi remain unsupported; vertical mode reads `vhea/vmtx` and rotates non-CJK glyphs with `vert` single substitutions; GPU has true triangulation, `GpuBatchRasterizer`, and a real EGL + OpenGL ES 3 backend on Linux/Android (`EglGlesRenderer`, tested with WSL Mesa), while other targets fall back to CPU batch rendering with `degraded` marked; native accessibility bridges cover wasm DOM ARIA, Windows `NotifyWinEvent`, Linux X11 properties and Apple shims (NSAccessibility/UIAccessibility, code only), while Android/Harmony stay memory-aligned; platform verification boundaries are listed in `f_view`/`f_view_wasm` READMEs.
