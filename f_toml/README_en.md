# f_toml

Generic **TOML v1.0.0** parser and generator for fountain. It is schema-agnostic: configuration files, project manifests, and tool inputs that follow TOML 1.0 can all use the same event-stream / DOM / serialization capabilities.

## Dependencies

```
f_toml
├── f_base               BaseException / StringGenerator
└── std.io / std.fs      streams, files and paths
```

- Input and output are UTF-8; no dependency on `f_xml`, `f_io`, or third-party libraries.

## Build and test

```bash
# WSL Ubuntu-24.04
source /mnt/d/docs/work/cangjie/cangjie.sh
cd f_toml
cjpm build
cjpm test
```

## Capabilities

- **Parsing**: strict TOML v1.0.0 syntax and value types, table/dotted-key/array-of-tables semantics, line/column errors, safety limits.
- **Event stream**: `TomlPullParser` (pull) + `TomlParser.parse(...)` push callbacks.
- **DOM**: `TomlDocument` / `TomlTable` / `TomlArray` / `TomlValue`.
- **Generation**: `TomlWriter` whole-tree and incremental writing.

## Input, strings and keys

- Input must be strict UTF-8; at most one leading UTF-8 BOM is ignored.
- LF and CRLF are accepted and newline-normalized to LF; a bare CR raises `Syntax`.
- Line/column are 1-based Unicode scalar counts (a tab counts as one column).
- Key segments are bare `[A-Za-z0-9_-]+` or basic/literal quoted strings; an empty quoted key is valid; whitespace is allowed around dotted-key dots; empty segments are invalid.
- Basic strings support `\b \t \n \f \r \" \\ \uXXXX \UXXXXXXXX`; invalid escapes, surrogates and out-of-range code points raise `InvalidValue`. Literal strings perform no escaping.
- Multiline basic/literal strings trim the first newline right after the opening delimiter; multiline basic strings support a line-ending backslash continuation. At the end, 3 quotes close the string, 4/5 quotes include 1/2 content quotes, and 6+ quotes are an error.
- Decoded UTF-8 bytes of strings and quoted keys are bounded by `TomlParserOptions.maxStringBytes`; exceeding it raises `LimitExceeded`.

## Tables, arrays of tables and dotted keys

- Standard tables `[a.b]` resolve from the document root; missing parent tables are implicit and may be explicitly defined later with `[a]`. A table cannot be defined twice.
- Each `[[a.b]]` appends a new table element to the array; later child tables `[a.b.child]` attach to the most recent element and do not leak into the next one.
- Dotted keys `a.b = 1` create and define intermediate tables. A table defined by dotted keys cannot be reopened with `[a.b]`, but its sub-tables may be declared with `[a.b.child]`.
- Dotted keys cannot traverse tables explicitly defined by headers, inline tables, array tables, or scalars; headers cannot traverse scalars/plain arrays/inline tables.
- Table vs array-table vs scalar conflicts raise `TableConflict`; duplicate keys in one table raise `DuplicateKey`.

## Value syntax

- Integers: decimal with optional `+`/`-`; `0x`/`0o`/`0b` are unsigned; underscores only between digits; no redundant leading zeros in decimal; must fit in Int64.
- Floats: must have a fractional or exponent part; underscores, `inf`/`+inf`/`-inf`/`nan`/`+nan`/`-nan` (lowercase only); finite literals overflowing binary64 raise `InvalidValue`; `-0.0` keeps its sign.
- Booleans: `true` / `false` only.
- Date-time: offset date-time (`Z`/`z`/`±HH:MM`), local date-time, local date, local time; separators `T`/`t`/space; Gregorian leap years and clock ranges are validated (seconds allow `0..60`); fractional-second digits are preserved verbatim.
- Arrays: may span lines, include comments and a trailing comma, and mix element types; missing commas/invalid trailers raise `Syntax`; nesting is bounded by `maxNestingDepth`.
- Inline tables: `{...}` forbids structural newlines, comments, and a trailing comma (newlines inside nested arrays/multiline strings remain valid); dotted keys and nesting are supported; an inline table cannot be extended from outside.

## Event stream and parser entry points

```cangjie
import fountain::f_toml.*

// Pull mode: handle events one by one without building a DOM
let parser = TomlPullParser(File("config.toml", OpenMode.Read))
while (let Some(event) <- parser.nextEvent()) {
    match (event) {
        case TomlEvent.KeyValue(path, value) => println("${path}: ${value}")
        case _ => ()
    }
}
parser.close()
```

- `TomlEvent`: `StartDocument` / `StartTable(path, kind)` / `KeyValue(absolutePath, value)` / `EndTable(path)` / `EndDocument`.
- The root table always starts with `StartTable([], Root)` and ends with `EndTable([])`; table sections are emitted in source order, each previous section ends before the next header, and implicit parent tables emit no events.
- `skipTable()` is only valid immediately after a `StartTable`: it skips the rest of the current table and its descendant sections while still emitting the matching `EndTable`; for array tables it stops before the next same-path element.
- Push mode: `TomlParser.parse(input, handler)` (`TomlEventHandler` methods all default to `Continue`) or the single-callback `TomlParser.parse(input, onEvent)`; `TomlAction.Stop` terminates immediately, and `SkipTable` returned from `onStartTable` matches pull-mode `skipTable()`.
- DOM entry points: `TomlParser.parse(input / bytes / text / path)`; `parse(path)` closes the file, while the other entry points leave the caller's stream open. Push and pull event logs match line by line.

## Whole-tree Writer

```cangjie
let output = ByteBuffer()
let writer = TomlWriter(output)
writer.write(doc)
writer.close()
```

- Default output: LF newlines, a trailing newline, spaces around `=`; configure with `TomlWriterOptions(newline: "\r\n", trailingNewline: false, spacesAroundEquals: false)`; `newline` accepts only `"\n"` and `"\r\n"`.
- Key segments match `[A-Za-z0-9_-]+` verbatim and are otherwise rendered as basic-string keys with quoting/escaping; string control characters use `\b \t \n \f \r` or `\uXXXX`; non-ASCII text is emitted verbatim.
- Floats use the shortest round-trip representation, integer-valued floats get `.0`, and `-0.0`, `inf`, `-inf`, `nan` are emitted per spec; date-time fields are range-checked before canonical output.
- Table contents emit non-table entries first, then `[table]` headers and `[[array-table]]` sections in relative order; tables in value positions are always rendered as `{ ... }` inline tables.
- Before writing, the DOM is validated for duplicate keys, reference cycles, invalid table-kind combinations, and invalid date-time fields; errors are `WriterState` or `InvalidValue`.
- `flush()` flushes the buffer and calls the underlying flush; `close()` closes the underlying `Resource`; writes/`flush` after close raise `WriterState`; a writer can perform whole-tree output only once.

## Incremental Writer

```cangjie
let writer = TomlWriter(output)
writer.keyValue(TomlKeyPath(["title"]), TomlValue.StringValue("demo"))
writer.startTable(TomlKeyPath(["server"]))
writer.keyValue(TomlKeyPath(["host"]), TomlValue.StringValue("a"))
writer.startTable(TomlKeyPath(["tls"]))
writer.keyValue(TomlKeyPath(["enabled"]), TomlValue.BooleanValue(true))
writer.endTable()
writer.endTable()
writer.startTable(TomlKeyPath(["items"]), array: true)
writer.keyValue(TomlKeyPath(["id"]), TomlValue.IntegerValue(1))
writer.endTable()
writer.close()
```

- Initially the implicit root table is current; `startTable(path, array)` takes a path relative to the current table and emits the absolute header (`[]` or `[[]]`); `endTable()` returns to the parent table; `keyValue(key, value)` writes a relative key/value (dotted keys allowed).
- Once a table opens a child it is sealed: keys cannot be written after returning to it. Unclosed tables at close, duplicate headers/keys, mixing with whole-tree writing, and calls after close raise `WriterState`.
- Tables in value positions are always inline; invalid date-time fields raise `InvalidValue`; incremental output matches the equivalent whole-tree `TomlDocument` output.

## Public model

- `TomlDocument`: non-null `root: TomlTable`, with `get(key)` / `getPath(path)`.
- `TomlTable`: `kind: TomlTableKind` (`Root` / `Standard` / `ArrayElement` / `Inline`) and ordered `entries`; `set` replaces an existing key in place, `keys()` preserves insertion order.
- `TomlArray`: ordered heterogeneous `items`, chainable `add`, out-of-range `get` returns `None`.
- `TomlValue`: ten variants: `StringValue` / `IntegerValue` / `FloatValue` / `BooleanValue` / four date-time kinds / `ArrayValue` / `TableValue`.
- Date-time values: `TomlDate`, `TomlTime`, `TomlOffsetDateTime`, `TomlLocalDateTime`, `TomlLocalDate`, `TomlLocalTime`; zero offset renders as `Z`, fractional-second digits are preserved verbatim.
- `TomlKeyPath`: ordered key segments, compared segment-wise; `toString()` renders a dotted key with quoting when needed.
- Errors: `TomlException <: BaseException` carries 1-based `line` / `column` and `TomlErrorKind`.

```cangjie
import fountain::f_toml.*

let doc = TomlDocument()
doc.root.set("server", TomlValue.TableValue(TomlTable()))
if (let Some(server) <- doc.root.table("server")) {
    server.set("port", TomlValue.IntegerValue(8080))
}
let port = doc.getPath(["server", "port"])
```

---

## Other public API

The declarations below are not expanded above; they are grouped by module level and by type (members declared in `extend` blocks are listed under the extended type). See the corresponding files under `src/` for the full semantics.

- Module level: `TomlEntry` (struct)
- `TomlArray`: `size` (func)
- `TomlDate`: `let day: Int64`, `let month: Int64`, `let year: Int64`
- `TomlKeyPath`: `isRoot` (func), `let segments: Array<String>`
- `TomlLocalDate`: `let date: TomlDate`
- `TomlLocalDateTime`: `let date: TomlDate`, `let time: TomlTime`
- `TomlLocalTime`: `let time: TomlTime`
- `TomlOffsetDateTime`: `let date: TomlDate`, `let offsetMinutes: Int64`, `let time: TomlTime`
- `TomlTable`: `contains` (func)
- `TomlTime`: `let fraction: String`, `let hour: Int64`, `let minute: Int64`, `let second: Int64`
