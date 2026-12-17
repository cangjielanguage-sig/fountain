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

import std.collection.ArrayList
import fountain::f_data.Data
import fountain::f_base.*

/** 语句种类（设计 §8.2）。 */
protected enum SqlKind {
    | Select | Insert | Update | Delete | Show | Ddl | Export | SessionCtl
}

/** 二元运算符。 */
protected enum BinaryOp <: Equatable<BinaryOp> & ToString {
    | And | Or | Eq | Neq | Lt | Lte | Gt | Gte | Like | Add | Sub | Mul | Div

    public operator func ==(other: BinaryOp): Bool {
        index() == other.index()
    }

    func index(): Int64 {
        match (this) {
            case And => 0
            case Or => 1
            case Eq => 2
            case Neq => 3
            case Lt => 4
            case Lte => 5
            case Gt => 6
            case Gte => 7
            case Like => 8
            case Add => 9
            case Sub => 10
            case Mul => 11
            case Div => 12
        }
    }

    public func toString(): String {
        match (this) {
            case And => 'and'
            case Or => 'or'
            case Eq => '='
            case Neq => '<>'
            case Lt => '<'
            case Lte => '<='
            case Gt => '>'
            case Gte => '>='
            case Like => 'like'
            case Add => '+'
            case Sub => '-'
            case Mul => '*'
            case Div => '/'
        }
    }
}

/** 表达式基接口。 */
protected interface SqlExpression {}

/** 标识符（列名 / 表名）：保留「原文是否带引用符」，渲染时按目标方言重写。 */
protected class Identifier <: Equatable<Identifier> {
    protected let name: String
    protected let quoted: Bool

    protected init(name: String, quoted!: Bool = false) {
        this.name = name
        this.quoted = quoted
    }

    /** 相等按裸名比较（引用符不参与；ASCII 大小写不敏感，G19）。 */
    public operator func ==(other: Identifier): Bool {
        equalsName(other.name)
    }

    protected func equalsName(name: String): Bool {
        asciiEquals(this.name, name)
    }
}

/** `[table.]column` */
protected class ColumnExpression <: SqlExpression {
    protected let table: ?String
    protected let column: String
    /** 列名在原文里是否带引用符。 */
    protected let quoted: Bool
    /** 表限定名在原文里是否带引用符（与列名独立，G18）。 */
    protected let tableQuoted: Bool

    protected init(table: ?String, column: String, quoted!: Bool = false,
        tableQuoted!: Bool = false) {
        this.table = table
        this.column = column
        this.quoted = quoted
        this.tableQuoted = tableQuoted
    }
}

/** 十六进制字面量 `X'...'`：MySQL 原样下发，PostgreSQL 渲染为 bytea 的 `'\\x...'`。 */
protected class HexLiteralExpression <: SqlExpression {
    protected let hex: String

    protected init(hex: String) {
        this.hex = hex
    }
}

/** 字面量（数字 / 字符串 / NULL / 布尔）。 */
protected class LiteralExpression <: SqlExpression {
    protected let data: Data

    protected init(data: Data) {
        this.data = data
    }
}

/** `?` 占位符（index 从 0 起，按出现顺序）。 */
protected class ParameterExpression <: SqlExpression {
    protected let index: Int64

    protected init(index: Int64) {
        this.index = index
    }
}

/** 二元表达式（`and` / `or` / 比较 / 算术）。 */
protected class BinaryExpression <: SqlExpression {
    protected let op: BinaryOp
    protected let left: SqlExpression
    protected let right: SqlExpression

    protected init(op: BinaryOp, left: SqlExpression, right: SqlExpression) {
        this.op = op
        this.left = left
        this.right = right
    }
}

/** `[not] in (...)` */
protected class InExpression <: SqlExpression {
    protected let operand: SqlExpression
    protected let values: Array<SqlExpression>
    protected let negated: Bool

    protected init(operand: SqlExpression, values: Array<SqlExpression>, negated!: Bool = false) {
        this.operand = operand
        this.values = values
        this.negated = negated
    }
}

/** 函数调用：仅用于识别后报 `UNSUPPORTED_SQL`（本期不支持函数）。 */
protected class FunctionExpression <: SqlExpression {
    protected let name: String
    protected let args: Array<SqlExpression>

    protected init(name: String, args: Array<SqlExpression>) {
        this.name = name
        this.args = args
    }
}

/** `not <expr>`：路由层对 NOT 一律保守（无法判定时按 Unroutable）。 */
protected class NotExpression <: SqlExpression {
    protected let operand: SqlExpression

    protected init(operand: SqlExpression) {
        this.operand = operand
    }
}

/** `*`（select 列清单 / count(*) 的实参）。 */
protected class StarExpression <: SqlExpression {
    protected init() {}
}

/** `count(*)`（f_orm 分页的唯一聚合；其它聚合仍不支持）。 */
protected class CountExpression <: SqlExpression {
    protected init() {}
}

/** 表引用：`database` 缺省时由解析器补当前库（`key()` 使用）。 */
protected class TableRef {
    protected let database: ?String
    protected let name: String
    protected let alias: ?String
    /** 表名是否带引用符。 */
    protected let quoted: Bool
    /** 库限定名是否带引用符。 */
    protected let databaseQuoted: Bool
    /** 别名是否带引用符。 */
    protected let aliasQuoted: Bool
    /** `from ( <select> ) [as] alias` 的内层查询；普通表为 `None`。 */
    protected let derived: ?SelectStatement
    private let current: String

    protected init(database: ?String, name: String, alias: ?String, current: String,
        quoted!: Bool = false, databaseQuoted!: Bool = false, aliasQuoted!: Bool = false,
        derived!: ?SelectStatement = None) {
        this.database = database
        this.name = name
        this.alias = alias
        this.current = current
        this.quoted = quoted
        this.databaseQuoted = databaseQuoted
        this.aliasQuoted = aliasQuoted
        this.derived = derived
    }

    /** `'<database>.<name>'`（补全当前库后）；别名不参与。 */
    protected func key(): String {
        let db = match (database) {
            case Some(value) => value
            case None => current
        }
        '${db}.${name}'
    }

    protected func effectiveName(): String {
        match (alias) {
            case Some(value) => value
            case None => name
        }
    }

    /** 语句话术里的真实表集合：派生表递归展开为内层查询的表引用。 */
    protected func collectTables(): Array<TableRef> {
        match (derived) {
            case Some(inner) => inner.tables
            case None => [this]
        }
    }

    /** 派生表替换内层查询（参数绑定后重建 AST 用）。 */
    protected func withDerived(inner: SelectStatement): TableRef {
        TableRef(database, name, alias, current, quoted: quoted,
            databaseQuoted: databaseQuoted, aliasQuoted: aliasQuoted, derived: Some(inner))
    }
}

/** JOIN 子句。 */
protected enum JoinType <: Equatable<JoinType> {
    | Inner | Left | Right

    public operator func ==(other: JoinType): Bool {
        index() == other.index()
    }

    func index(): Int64 {
        match (this) {
            case Inner => 0
            case Left => 1
            case Right => 2
        }
    }
}

protected class JoinClause {
    protected let joinType: JoinType
    protected let table: TableRef
    protected let on: ?SqlExpression

    protected init(joinType: JoinType, table: TableRef, on: ?SqlExpression) {
        this.joinType = joinType
        this.table = table
        this.on = on
    }
}

/** ASCII 大小写不敏感的标识符比较（G19：保留原始拼写用于下推）。 */
protected func asciiEquals(left: String, right: String): Bool {
    let leftBytes = left.unsafeBytes()
    let rightBytes = right.unsafeBytes()
    if (leftBytes.size != rightBytes.size) {
        return false
    }
    var i: Int64 = 0
    while (i < leftBytes.size) {
        var a = leftBytes[i]
        var b = rightBytes[i]
        if (a >= 0x41 && a <= 0x5A) {
            a += 0x20
        }
        if (b >= 0x41 && b <= 0x5A) {
            b += 0x20
        }
        if (a != b) {
            return false
        }
        i += 1
    }
    true
}

/** SELECT 列项。 */
protected class SelectItem {
    protected let expression: SqlExpression
    protected let alias: ?String
    /** 别名是否带引用符（G18：渲染时按方言重新加）。 */
    protected let aliasQuoted: Bool

    protected init(expression: SqlExpression, alias: ?String, aliasQuoted!: Bool = false) {
        this.expression = expression
        this.alias = alias
        this.aliasQuoted = aliasQuoted
    }
}

/** 语句基接口。 */
protected interface SqlStatement {
    prop kind: SqlKind
    prop tables: Array<TableRef>
}

protected class SelectStatement <: SqlStatement {
    protected let distinct: Bool
    protected let columns: Array<SelectItem>
    protected let from: Array<TableRef>
    protected let joins: Array<JoinClause>
    protected let condition: ?SqlExpression
    protected let orderBy: Array<(SqlExpression, Bool)>   // (expr, asc)
    /** `limit` / `offset`：整数或 `?` 参数（绑定后为整数字面量）。 */
    protected let limit: ?SqlExpression
    protected let offset: ?SqlExpression

    protected init(distinct: Bool, columns: Array<SelectItem>, from: Array<TableRef>,
        joins: Array<JoinClause>, condition: ?SqlExpression, orderBy: Array<(SqlExpression, Bool)>,
        limit: ?SqlExpression, offset: ?SqlExpression) {
        this.distinct = distinct
        this.columns = columns
        this.from = from
        this.joins = joins
        this.condition = condition
        this.orderBy = orderBy
        this.limit = limit
        this.offset = offset
    }

    public prop kind: SqlKind {
        get() {
            SqlKind.Select
        }
    }

    public prop tables: Array<TableRef> {
        get() {
            let result = ArrayList<TableRef>()
            for (table in from) {
                for (expanded in table.collectTables()) {
                    result.add(expanded)
                }
            }
            for (join in joins) {
                for (expanded in join.table.collectTables()) {
                    result.add(expanded)
                }
            }
            result.toArray()
        }
    }
}

protected class InsertStatement <: SqlStatement {
    protected let table: TableRef
    protected let columns: Array<Identifier>
    protected let values: Array<Array<SqlExpression>>
    protected let setPairs: Array<(Identifier, SqlExpression)>
    protected let fromSelect: ?SelectStatement
    /** `returning <列>[, <列>...]`（仅 PostgreSQL 家族、单目标路由可执行）。 */
    protected let returning: Array<Identifier>

    protected init(table: TableRef, columns: Array<Identifier>, values: Array<Array<SqlExpression>>,
        setPairs: Array<(Identifier, SqlExpression)>, fromSelect: ?SelectStatement,
        returning!: Array<Identifier> = []) {
        this.table = table
        this.columns = columns
        this.values = values
        this.setPairs = setPairs
        this.fromSelect = fromSelect
        this.returning = returning
    }

    public prop kind: SqlKind {
        get() {
            SqlKind.Insert
        }
    }

    public prop tables: Array<TableRef> {
        get() {
            [table]
        }
    }
}

protected class UpdateStatement <: SqlStatement {
    protected let table: TableRef
    protected let joins: Array<JoinClause>
    protected let assignments: Array<(ColumnExpression, SqlExpression)>
    protected let condition: ?SqlExpression

    protected init(table: TableRef, joins: Array<JoinClause>,
        assignments: Array<(ColumnExpression, SqlExpression)>, condition: ?SqlExpression) {
        this.table = table
        this.joins = joins
        this.assignments = assignments
        this.condition = condition
    }

    public prop kind: SqlKind {
        get() {
            SqlKind.Update
        }
    }

    public prop tables: Array<TableRef> {
        get() {
            let result = ArrayList<TableRef>()
            result.add(table)
            for (join in joins) {
                result.add(join.table)
            }
            result.toArray()
        }
    }
}

protected class DeleteStatement <: SqlStatement {
    protected let table: TableRef
    protected let joins: Array<JoinClause>
    protected let condition: ?SqlExpression

    protected init(table: TableRef, joins: Array<JoinClause>, condition: ?SqlExpression) {
        this.table = table
        this.joins = joins
        this.condition = condition
    }

    public prop kind: SqlKind {
        get() {
            SqlKind.Delete
        }
    }

    public prop tables: Array<TableRef> {
        get() {
            let result = ArrayList<TableRef>()
            result.add(table)
            for (join in joins) {
                result.add(join.table)
            }
            result.toArray()
        }
    }
}

protected enum ShowKind <: Equatable<ShowKind> {
    | Databases | Tables

    public operator func ==(other: ShowKind): Bool {
        index() == other.index()
    }

    func index(): Int64 {
        match (this) {
            case Databases => 0
            case Tables => 1
        }
    }
}

protected class ShowStatement <: SqlStatement {
    protected let showKind: ShowKind
    protected let database: ?String
    protected let like: ?String

    protected init(showKind: ShowKind, database: ?String, like: ?String) {
        this.showKind = showKind
        this.database = database
        this.like = like
    }

    public prop kind: SqlKind {
        get() {
            SqlKind.Show
        }
    }

    public prop tables: Array<TableRef> {
        get() {
            Array<TableRef>()
        }
    }
}

protected class DdlStatement <: SqlStatement {
    protected let sql: String
    protected let table: ?TableRef

    protected init(sql: String, table: ?TableRef) {
        this.sql = sql
        this.table = table
    }

    public prop kind: SqlKind {
        get() {
            SqlKind.Ddl
        }
    }

    public prop tables: Array<TableRef> {
        get() {
            match (table) {
                case Some(value) => [value]
                case None => Array<TableRef>()
            }
        }
    }
}

protected class ExportStatement <: SqlStatement {
    protected let key: String
    protected let value: String

    protected init(key: String, value: String) {
        this.key = key
        this.value = value
    }

    public prop kind: SqlKind {
        get() {
            SqlKind.Export
        }
    }

    public prop tables: Array<TableRef> {
        get() {
            Array<TableRef>()
        }
    }
}

protected enum SessionCtlVerb <: Equatable<SessionCtlVerb> {
    | Begin | Commit | Rollback | Savepoint | RollbackTo | Release

    public operator func ==(other: SessionCtlVerb): Bool {
        index() == other.index()
    }

    func index(): Int64 {
        match (this) {
            case Begin => 0
            case Commit => 1
            case Rollback => 2
            case Savepoint => 3
            case RollbackTo => 4
            case Release => 5
        }
    }
}

protected class SessionCtlStatement <: SqlStatement {
    protected let verb: SessionCtlVerb
    protected let savepoint: ?String
    protected let sql: String

    protected init(verb: SessionCtlVerb, savepoint: ?String, sql: String) {
        this.verb = verb
        this.savepoint = savepoint
        this.sql = sql
    }

    public prop kind: SqlKind {
        get() {
            SqlKind.SessionCtl
        }
    }

    public prop tables: Array<TableRef> {
        get() {
            Array<TableRef>()
        }
    }
}
