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
package fountain::fdbm.sql

import std.reflect.TypeInfo
import fountain::f_base.toHex
import fountain::f_data.*
import fountain::f_dbd.common.DbdErrorCode
import fountain::fdbm.exception.FdbmException

/**
 * AST → SQL（设计 §8.2 / D3）：按目标方言重建语句，供下推与 `parse → render → parse` 往返。
 *
 * - 原文带引用符的标识符按方言重写（PostgreSQL `"..."` / MySQL `` `...` ``）；
 * - 未引用的标识符保持裸名（与历史行为一致，避免把普通 SQL 全量改写）；
 * - 二元/IN/NOT 一律加括号，渲染结果可能与原文不同，但语义等价、可再次解析。
 */
protected struct SqlRenderer {
    public static func render(statement: SqlStatement, dialect!: SqlDialect = SqlDialect.Unknown,
        unqualified!: Bool = false): String {
        match (statement) {
            case s: SelectStatement => String(renderSelect(s, dialect, unqualified))
            case s: InsertStatement => String(renderInsert(s, dialect, unqualified))
            case s: UpdateStatement => String(renderUpdate(s, dialect, unqualified))
            case s: DeleteStatement => String(renderDelete(s, dialect, unqualified))
            case s: ShowStatement => String(renderShow(s, dialect))
            case s: DdlStatement => s.sql
            case s: ExportStatement =>
                let quoted: String = String(quoteText(s.value, dialect))
                'export ${s.key}=${quoted}'
            case s: SessionCtlStatement => s.sql
            case _ => ''
        }
    }

    private static exclave func renderSelect(statement: SelectStatement, dialect: SqlDialect,
        unqualified: Bool): String @ local! {
        let builder: StringBuilder @ local! = StringBuilder() @ local!
        builder.append('select ')
        if (statement.distinct) {
            builder.append('distinct ')
        }
        var i: Int64 = 0
        while (i < statement.columns.size) {
            if (i > 0) {
                builder.append(', ')
            }
            let item = statement.columns[i]
            builder.append(renderExpression(item.expression, dialect))
            match (item.alias) {
                case Some(alias) =>
                    builder.append(' as ${renderName(alias, item.aliasQuoted, dialect)}')
                case None => ()
            }
            i += 1
        }
        if (!statement.from.isEmpty()) {
            builder.append(' from ')
            i = 0
            while (i < statement.from.size) {
                if (i > 0) {
                    builder.append(', ')
                }
                builder.append(renderTable(statement.from[i], dialect, unqualified))
                i += 1
            }
            for (join in statement.joins) {
                builder.append(' ')
                match (join.joinType) {
                    case JoinType.Inner => builder.append('inner join ')
                    case JoinType.Left => builder.append('left join ')
                    case JoinType.Right => builder.append('right join ')
                }
                builder.append(renderTable(join.table, dialect, unqualified))
                match (join.on) {
                    case Some(on) => builder.append(' on ${renderExpression(on, dialect)}')
                    case None => ()
                }
            }
        }
        match (statement.condition) {
            case Some(condition) => builder.append(' where ${renderExpression(condition, dialect)}')
            case None => ()
        }
        if (!statement.orderBy.isEmpty()) {
            builder.append(' order by ')
            i = 0
            while (i < statement.orderBy.size) {
                if (i > 0) {
                    builder.append(', ')
                }
                builder.append(renderExpression(statement.orderBy[i][0], dialect))
                builder.append(if (statement.orderBy[i][1]) { ' asc' } else { ' desc' })
                i += 1
            }
        }
        match (statement.limit) {
            case Some(limit) => builder.append(' limit ${renderExpression(limit, dialect)}')
            case None => ()
        }
        match (statement.offset) {
            case Some(offset) => builder.append(' offset ${renderExpression(offset, dialect)}')
            case None => ()
        }
        builder.toString()
    }

    private static exclave func renderInsert(statement: InsertStatement, dialect: SqlDialect,
        unqualified: Bool): String @ local! {
        let builder: StringBuilder @ local! = StringBuilder() @ local!
        builder.append('insert into ${renderTable(statement.table, dialect, unqualified)}')
        if (!statement.columns.isEmpty()) {
            builder.append(' (')
            var i: Int64 = 0
            while (i < statement.columns.size) {
                if (i > 0) {
                    builder.append(', ')
                }
                builder.append(renderIdentifier(statement.columns[i], dialect))
                i += 1
            }
            builder.append(')')
        }
        if (!statement.values.isEmpty()) {
            builder.append(' values ')
            var r: Int64 = 0
            while (r < statement.values.size) {
                if (r > 0) {
                    builder.append(', ')
                }
                builder.append('(')
                let row = statement.values[r]
                var c: Int64 = 0
                while (c < row.size) {
                    if (c > 0) {
                        builder.append(', ')
                    }
                    builder.append(renderExpression(row[c], dialect))
                    c += 1
                }
                builder.append(')')
                r += 1
            }
        } else if (!statement.setPairs.isEmpty()) {
            builder.append(' set ')
            var i: Int64 = 0
            while (i < statement.setPairs.size) {
                if (i > 0) {
                    builder.append(', ')
                }
                builder.append('${renderIdentifier(statement.setPairs[i][0], dialect)} = ')
                builder.append(renderExpression(statement.setPairs[i][1], dialect))
                i += 1
            }
        } else {
            match (statement.fromSelect) {
                case Some(select) => builder.append(' ${renderSelect(select, dialect, unqualified)}')
                case None => ()
            }
        }
        if (!statement.returning.isEmpty()) {
            builder.append(' returning ')
            var i: Int64 = 0
            while (i < statement.returning.size) {
                if (i > 0) {
                    builder.append(', ')
                }
                builder.append(renderIdentifier(statement.returning[i], dialect))
                i += 1
            }
        }
        builder.toString()
    }

    private static exclave func renderUpdate(statement: UpdateStatement, dialect: SqlDialect,
        unqualified: Bool): String @ local! {
        let builder: StringBuilder @ local! = StringBuilder() @ local!
        builder.append('update ${renderTable(statement.table, dialect, unqualified)}')
        for (join in statement.joins) {
            builder.append(' ')
            match (join.joinType) {
                case JoinType.Inner => builder.append('inner join ')
                case JoinType.Left => builder.append('left join ')
                case JoinType.Right => builder.append('right join ')
            }
            builder.append(renderTable(join.table, dialect, unqualified))
            match (join.on) {
                case Some(on) => builder.append(' on ${renderExpression(on, dialect)}')
                case None => ()
            }
        }
        builder.append(' set ')
        var i: Int64 = 0
        while (i < statement.assignments.size) {
            if (i > 0) {
                builder.append(', ')
            }
            let (column, value) = statement.assignments[i]
            builder.append('${renderExpression(column, dialect)} = ')
            builder.append(renderExpression(value, dialect))
            i += 1
        }
        match (statement.condition) {
            case Some(condition) => builder.append(' where ${renderExpression(condition, dialect)}')
            case None => ()
        }
        builder.toString()
    }

    private static exclave func renderDelete(statement: DeleteStatement, dialect: SqlDialect,
        unqualified: Bool): String @ local! {
        let builder: StringBuilder @ local! = StringBuilder() @ local!
        builder.append('delete from ${renderTable(statement.table, dialect, unqualified)}')
        for (join in statement.joins) {
            builder.append(' ')
            match (join.joinType) {
                case JoinType.Inner => builder.append('inner join ')
                case JoinType.Left => builder.append('left join ')
                case JoinType.Right => builder.append('right join ')
            }
            builder.append(renderTable(join.table, dialect, unqualified))
            match (join.on) {
                case Some(on) => builder.append(' on ${renderExpression(on, dialect)}')
                case None => ()
            }
        }
        match (statement.condition) {
            case Some(condition) => builder.append(' where ${renderExpression(condition, dialect)}')
            case None => ()
        }
        builder.toString()
    }

    private static exclave func renderShow(statement: ShowStatement, dialect: SqlDialect): String @ local! {
        match (statement.showKind) {
            case ShowKind.Databases => 'show databases'
            case ShowKind.Tables =>
                let builder: StringBuilder @ local! = StringBuilder() @ local!
                builder.append('show tables')
                match (statement.database) {
                    case Some(database) => builder.append(' ${database}')
                    case None => ()
                }
                match (statement.like) {
                    case Some(pattern) => builder.append(' like ${quoteText(pattern, dialect)}')
                    case None => ()
                }
                builder.toString()
        }
    }

    static exclave func renderTable(table: TableRef, dialect: SqlDialect,
        unqualified: Bool): String @ local! {
        match (table.derived) {
            case Some(inner) =>
                let alias = match (table.alias) {
                    case Some(value) => renderName(value, table.aliasQuoted, dialect)
                    case None => ''
                }
                return '(${renderSelect(inner, dialect, unqualified)}) as ${alias}'
            case None => ()
        }
        let name: String @ local! = renderName(table.name, table.quoted, dialect)
        let qualified: String @ local! = match (table.database) {
            // G22：逻辑库限定名只用于选择逻辑库，下推时去掉，由目标连接的默认物理库定位
            case Some(database) =>
                if (unqualified) {
                    name
                } else {
                    let builder: StringBuilder @ local! = StringBuilder() @ local!
                    builder.append(renderName(database, table.databaseQuoted, dialect))
                    builder.append('.')
                    builder.append(name)
                    builder.toString()
                }
            case None => name
        }
        match (table.alias) {
            case Some(alias) => '${qualified} ${renderName(alias, table.aliasQuoted, dialect)}'
            case None => qualified
        }
    }

    /** 只在原文引用了该部分时加引用符（G18：表名/库名/别名/列名各自独立）。 */
    private static exclave func renderName(name: String @ local?, quoted: Bool, dialect: SqlDialect): String @ local! {
        if (quoted) {
            SqlDialects.quoteIdentifierLocal(name, dialect)
        } else {
            let builder: StringBuilder @ local! = StringBuilder() @ local!
            builder.append(name)
            builder.toString()
        }
    }

    static exclave func renderIdentifier(identifier: Identifier, dialect: SqlDialect): String @ local! {
        if (identifier.quoted) {
            SqlDialects.quoteIdentifierLocal(identifier.name, dialect)
        } else {
            let builder: StringBuilder @ local! = StringBuilder() @ local!
            builder.append(identifier.name)
            builder.toString()
        }
    }

    static exclave func renderExpression(expression: SqlExpression, dialect: SqlDialect): String @ local! {
        match (expression) {
            case c: ColumnExpression =>
                let column = renderName(c.column, c.quoted, dialect)
                match (c.table) {
                    case Some(table) => '${renderName(table, c.tableQuoted, dialect)}.${column}'
                    case None => column
                }
            case l: LiteralExpression => literalLocal(l.data, dialect)
            case h: HexLiteralExpression =>
                match (dialect) {
                    case SqlDialect.MySql => "X'${h.hex}'"
                    case _ => "'\\x${h.hex}'"
                }
            case p: ParameterExpression => '?'
            case b: BinaryExpression =>
                '(${renderExpression(b.left, dialect)} ${b.op} ${renderExpression(b.right, dialect)})'
            case i: InExpression =>
                let builder: StringBuilder @ local! = StringBuilder() @ local!
                builder.append('(')
                builder.append(renderExpression(i.operand, dialect))
                builder.append(' ')
                if (i.negated) {
                    builder.append('not ')
                }
                builder.append('in (')
                var index: Int64 = 0
                while (index < i.values.size) {
                    if (index > 0) {
                        builder.append(', ')
                    }
                    builder.append(renderExpression(i.values[index], dialect))
                    index += 1
                }
                builder.append('))')
                builder.toString()
            case n: NotExpression => '(not ${renderExpression(n.operand, dialect)})'
            case f: FunctionExpression =>
                let builder: StringBuilder @ local! = StringBuilder() @ local!
                builder.append('${f.name}(')
                var index: Int64 = 0
                while (index < f.args.size) {
                    if (index > 0) {
                        builder.append(', ')
                    }
                    builder.append(renderExpression(f.args[index], dialect))
                    index += 1
                }
                builder.append(')')
                builder.toString()
            case _: CountExpression => 'count(*)'
            case _: StarExpression => '*'
            case _ => ''
        }
    }

    /** 单参重载：等价于 `dialect = Unknown`（未知方言只翻倍单引号）。 */
    public static func literal(data: Data): String {
        String(literalLocal(data, SqlDialect.Unknown))
    }

    /**
     * 参数值 → SQL 字面量（**类型白名单**，D06）。
     *
     * 只接受 `String` / `Real` / `Bool` / `None` / `DateTime` / 字节序列；其它类型 fail-closed
     * （`CONVERSION`），绝不再用 `toString()` 拼出非法 SQL。
     */
    public static func literal(data: Data, dialect!: SqlDialect): String {
        String(literalLocal(data, dialect))
    }

    private static exclave func literalLocal(data: Data, dialect: SqlDialect): String @ local! {
        match (data) {
            case s: DataString => quoteText(s.data, dialect)
            case d: DataReal =>
                let builder: StringBuilder @ local! = StringBuilder() @ local!
                builder.append(d.data.toString())
                builder.toString()
            case b: DataBool =>
                let builder: StringBuilder @ local! = StringBuilder() @ local!
                builder.append(b.data.toString())
                builder.toString()
            case _: DataNone =>
                let builder: StringBuilder @ local! = StringBuilder() @ local!
                builder.append('null')
                builder.toString()
            case t: DataDateTime => quoteText(dateTimeText(t.data), dialect)
            case bytes: DataCollection<Array<Byte>, Byte> => byteLiteral(bytes.data, dialect)
            case other => throw FdbmException(DbdErrorCode.CONVERSION,
                'parameter value of type ${TypeInfo.of(other)} cannot be rendered as a SQL literal')
        }
    }

    /** 该值能否安全表示为 SQL 字面量（`ParameterBinder` 在渲染前用同一判定）。 */
    public static func isLiteral(data: Data): Bool {
        match (data) {
            case _: DataString => true
            case _: DataReal => true
            case _: DataBool => true
            case _: DataNone => true
            case _: DataDateTime => true
            case _: DataCollection<Array<Byte>, Byte> => true
            case _ => false
        }
    }

    /** `yyyy-MM-dd HH:mm:ss[.fffffffff]`（本地时区，不做时区转换）。 */
    private static exclave func dateTimeText(value: DateTime): String @ local! {
        let builder: StringBuilder @ local! = StringBuilder() @ local!
        builder.append(value.format("yyyy-MM-dd HH:mm:ss"))
        let nanos = value.nanosecond
        if (nanos == 0) {
            return builder.toString()
        }
        let frac: StringBuilder @ local! = StringBuilder() @ local!
        frac.append(nanos)
        var text: String @ local! = frac.toString()
        while (text.size < 9) {
            let padded: StringBuilder @ local! = StringBuilder() @ local!
            padded.append("0")
            padded.append(text)
            text = padded.toString()
        }
        while (text.endsWith("0")) {
            text = text[0..text.size - 1]
        }
        builder.append(".")
        builder.append(text)
        builder.toString()
    }

    private static exclave func byteLiteral(bytes: Array<Byte> @ local?, dialect: SqlDialect): String @ local! {
        let hex: StringBuilder @ local! = StringBuilder() @ local!
        for (byte in bytes) {
            hex.append(toHex(byte))
        }
        let builder: StringBuilder @ local! = StringBuilder() @ local!
        if (dialect == SqlDialect.MySql) {
            builder.append("X'")
        } else {
            builder.append("'\\x")
        }
        builder.append(hex.toString())
        builder.append("'")
        builder.toString()
    }

    /**
     * 字符串字面量：MySQL 族先转义反斜杠（`\` → `\\`）再翻倍单引号（G21）；其它方言只翻倍单引号。
     */
    private static exclave func quoteText(value: String @ local?, dialect: SqlDialect): String @ local! {
        let builder: StringBuilder @ local! = StringBuilder() @ local!
        builder.append("'")
        for (ch in value.runes()) {
            if (ch == r'\\' && dialect == SqlDialect.MySql) {
                builder.append("\\\\")
            } else if (ch == r'\'') {
                builder.append("''")
            } else {
                builder.append(ch)
            }
        }
        builder.append("'")
        builder.toString()
    }
}
