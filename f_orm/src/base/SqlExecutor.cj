/*
Copyright (c) 2025 WuJingrun（吴京润）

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
package fountain::f_orm.base

import std.collection.HashMap
import fountain::f_collection.*
import fountain::f_data.*
import fountain::f_log.impl.*
import fountain::f_orm.wrap.*
import fountain::f_orm.exception.*

public class SqlCacheKey <: Hashable & Equatable<SqlCacheKey> & ToString {
    private let h: Int64
    public SqlCacheKey(private let sql: String, private let args: SqlArgs) {
        h = HashBuilder().append(sql).append(args).build()
    }
    public func hashCode(): Int64 {
        h
    }
    public operator func ==(other: SqlCacheKey): Bool {
        refEq(this, other) || (h == other.h && sql == other.sql && args == other.args)
    }
    public func toString(): String {
        "${sql} | ${args}"
    }
}

public class SqlExecutor <: Resource & RootDAO {
    private static let logger = LoggerFactory.getLogger<SqlExecutor>()
    private static let blankRegex = Regex(#"\s{2,}"#)
    private static let currents = ThreadLocal<HashMap<String, SqlExecutor>>()
    private static let current = ThreadLocal<SqlExecutor>()
    private var sql_ = String.empty
    private var readOnly = false
    private var args: SqlArgs = SqlArgs()
    private var hasRealTx = false
    private var _connection_: Connection
    private var stmt = None<Statement>
    private var tx = None<TransactionWrap>
    private var activeQueryResult = false
    private let cache: Map<SqlCacheKey, Any>
    private var clearCache = false
    private let useCache: Bool
    private var clearArgsAfterExec_ = true

    protected let partials = Partials()

    private SqlExecutor(protected let driverName: String) {
        useCache = ORMConfig.getUseCache(driverName: driverName) ?? true
        cache = if (useCache) {
            HashMap<SqlCacheKey, Any>()
        } else {
            EmptyMap<SqlCacheKey, Any>.instance()
        }
        _connection_ = getConnection(driverName)
    }

    protected mut prop sql: String {
        get() {
            sql_
        }
        set(value) {
            let normalized = blankRegex.replaceAll(value, " ").trimAsciiBlanks()
            // bug-orm.md §3.1 ORM-C4/ORM-L1：短于 6 个字符的 SQL 不可能是合法语句——原实现直接做
            // `sql_.trimAscii()[0..6]`，会抛 IndexOutOfBoundsException；改为显式报 ORMException。
            // 另：`normalized` 已由 trimAsciiBlanks() 去掉首尾空白，前缀判断不再需要第二次 trimAscii()。
            if (normalized.size < 6) {
                throw ORMException('sql is too short to be a valid statement: [${value}]')
            }
            sql_ = normalized
            if (isSelectStatement(normalized)) {
                readOnly = true
            }
        }
    }

    /**
     * 当前 SQL 是不是 select 语句（bug-orm.md §3.1 ORM-C4/L1 的前缀判断；长度不足 6 由 `sql` 的 setter
     * 显式报错，这里做防御性判断）。用于 ORM-L6：只缓存 SELECT 的结果。
     */
    private static func isSelectStatement(sql: String): Bool {
        sql.size >= 6 && sql[0..6].toAsciiLower() == 'select'
    }
    protected func clearSql(clearArgsAfterExec!: Bool = clearArgsAfterExec_) {
        sql_ = ''
        if (clearArgsAfterExec) {
            // 换新实例，而不是原地清空列表（bug.md §1.1 / ORM-1）：
            // 原地清空时，同一个 SqlArgs 实例会被后续查询继续复用，而 SqlCacheKey 持的就是这个实例——
            // 两个 key 因 SqlArgs.== 的 refEq 短路而恒等，导致同一 SQL 文本、不同参数的查询互相命中缓存。
            // 换实例后旧实例冻结（只被缓存 key 引用），key 之间退化为参数内容比较，误命中消失。
            this.args = SqlArgs()
        }
    }
    public prop isReadOnly: Bool {
        get() {
            readOnly
        }
    }

    protected static func getInstance(driverName: String): SqlExecutor {
        let exe = currents
            .getOrCompute {HashMap<String, SqlExecutor>()}
            .computeIfAbsent(driverName) {SqlExecutor(driverName)}
        if (!(exe._connection_ is NoneConnection)) {
            match (exe._connection_.state) {
                case Closed => exe._connection_ = NoneConnection.instance
                case Broken =>
                    try {
                        exe._connection_.close()
                    } catch (e: Exception) {
                        logger.warn(e)
                    }
                    exe._connection_ = NoneConnection.instance
                case _ => ()
            }
        }
        current.set(exe)
        exe
    }
    protected static func getCurrent(): SqlExecutor {
        current.get().getOrThrow()
    }

    /**
     * DAO接口必须声明相同的属性，不必真的提供实现。所有的DAO都是SqlExecutor的扩展
     */
    public prop executor: SqlExecutor {
        get() {
            this
        }
    }

    private static func getConnection(driverName: String) {
        let conn = ORM.connection(driverName)
        conn
    }
    public func isClosed(): Bool {
        _connection_.isClosed()
    }
    public func close(): Unit {
        if (this.tx.isNone() && !isClosed()) {
            current.set(None)
            currents.get()?.remove(driverName)
            cache.clear()
            if (!(stmt?.isClosed() ?? true)) {
                try {
                    stmt?.close()
                } catch (e: Exception) {
                    logger.warn(e)
                }
                stmt = None<Statement>
            }
            try {
                _connection_.close()
            } catch (e: Exception) {
                logger.warn(e)
            }
            _connection_ = NoneConnection.instance
            DirtyTag.clearAll()
        }
    }
    /**
     * 迭代器按「结果集 → 语句」关闭后的收尾（由 AbstractQueryResultIterator.close() 调用）：
     * 1）解除「活动结果集」保护，使同一 executor 可以继续执行 SQL；
     * 2）走 close() 归还连接——不在事务中时关闭连接，在事务中不动它（留给事务结束后的 close()）。
     * 语句由迭代器自己关闭（它就是该语句的唯一持有者），这里不再碰语句。
     */
    internal func releaseActiveQueryResult(): Unit {
        activeQueryResult = false
        close()
    }
    private func createTransaction(
        propagation!: Propagation = ORMConfig.getTransactionPropagation(driverName: driverName),
        isoLevel!: ?TransactionIsoLevel = ORMConfig.getTransactionLevel(driverName: driverName),
        accessMode!: ?TransactionAccessMode = ORMConfig.getTransactionAccessMode(driverName: driverName),
        deferrableMode!: ?TransactionDeferrableMode = ORMConfig.getTransactionDeferrableMode(driverName: driverName)
    ): TransactionWrap {
        func newDummyTx(
            mode!: DummyTransactionMode = Common,
            connection!: Connection = this.connection,
            suspend!: Bool = false,
            ex!: ?Exception = None
        ) {
            let tx = TransactionWrap(DummyTransaction(mode, ex), connection, suspend: suspend)
            tx.wrapping = this.tx
            this.tx = tx
        }
        match (propagation) {
            case Required =>
                //Support a current transaction, create a new one if none exists.
                try {
                if (!hasRealTx) {
                    if (let tx: TransactionWrap <- connection.createTransaction()) {
                        hasRealTx = true
                        tx.wrapping = this.tx
                        this.tx = tx
                    }
                } else {
                    newDummyTx()
                }
            } catch (e: Exception) {
                newDummyTx(mode: StartFailure, ex: e)
            }
            case Supports => //Support a current transaction, execute non-transactionally if none exists.
                newDummyTx()
            case Mandatory =>
                //Support a current transaction, throw an exception if none exists.
                if (hasRealTx) {
                    newDummyTx(mode: DummyTransactionMode.Mandatory)
                } else {
                    throw MandatoryTransactionException()
                }
            case RequiresNew =>
                //Create a new transaction, and suspend the current transaction if one exists.
                try {
                    let connection = if (hasRealTx) {
                        getConnection(driverName)
                    } else {
                        this.connection
                    }
                    if (let tx: TransactionWrap <- connection.createTransaction()) {
                        tx.wrapping = this.tx
                        tx.suspend = hasRealTx
                        hasRealTx = true
                        this.tx = tx
                    }
                } catch (e: Exception) {
                    newDummyTx(mode: StartFailure, ex: e)
                }
            case NotSupported =>
                // Execute non-transactionally, suspend the current transaction if one exists.
                newDummyTx(
                    connection: if (hasRealTx) {
                        getConnection(driverName)
                    } else {
                        this.connection
                    },
                    suspend: hasRealTx
                )
            case Never =>
                //Execute non-transactionally, throw an exception if a transaction exists.
                if (hasRealTx) {
                    throw NeverTransactionException()
                } else {
                    newDummyTx(mode: DummyTransactionMode.Never)
                }
            case Nested =>
                //Execute within a nested transaction if a current transaction exists, behave like REQUIRED otherwise.
                try {
                    if (let tx: TransactionWrap <- connection.createTransaction()) {
                        tx.wrapping = this.tx
                        hasRealTx = true
                        this.tx = tx
                    }
                } catch (e: Exception) {
                    newDummyTx(mode: StartFailure, ex: e)
                }
        }
        let tx = this.tx.getOrThrow()
        if (let Some(lv) <- isoLevel) {
            tx.isoLevel = lv
        }
        if (let Some(mode) <- accessMode) {
            tx.accessMode = mode
        }
        if (let Some(mode) <- deferrableMode) {
            tx.deferrableMode = mode
        }
        this.tx.getOrThrow()
    }
    public func newTxAndBegin(
        propagation!: Propagation = ORMConfig.getTransactionPropagation(driverName: driverName),
        isoLevel!: ?TransactionIsoLevel = ORMConfig.getTransactionLevel(driverName: driverName),
        accessMode!: ?TransactionAccessMode = ORMConfig.getTransactionAccessMode(driverName: driverName),
        deferrableMode!: ?TransactionDeferrableMode = ORMConfig.getTransactionDeferrableMode(driverName: driverName)
    ): SqlExecutor {
        createTransaction(
            propagation: propagation,
            isoLevel: isoLevel,
            accessMode: accessMode,
            deferrableMode: deferrableMode
        ).begin()
        this
    }
    public func commit(): Unit {
        finishTransaction(false, false) {tx => tx.commit()}
    }
    public func rollback(): Unit {
        finishTransaction(true, false) {tx => tx.rollback()}
    }
    public func rollback(savepoint: String): Unit {
        finishTransaction(false, true) {tx => tx.rollback(savepoint)}
    }
    private func finishTransaction(unwrapAnyway: Bool, withSavepoint: Bool, callback: (Transaction) -> Unit) {
        try {
            if (let Some(tx) <- this.tx) {
                try {
                    callback(tx)
                    if (!withSavepoint) {
                        this.tx = tx.wrapping
                    }
                } catch (e: Exception) {
                    if (unwrapAnyway && !withSavepoint) {
                        this.tx = tx.wrapping
                    }
                    throw e
                } finally {
                    if (tx.suspend && !withSavepoint) {
                        try {
                            if (!tx.connection.isClosed()) {
                                try {
                                    tx.connection.close()
                                } catch (e: Exception) {
                                    logger.warn(e)
                                }
                                tx.connection = NoneConnection.instance
                            }
                        } catch (e: Exception) {
                            throw TransactionException(e)
                        }
                    }
                }
            }
        } finally {
            if (!(tx?.suspend ?? false) && !withSavepoint) {
                close()
            }
        }
    }
    public func noRollbackFor(e: Exception): Exception {
        try {
            commit()
        } catch (ex: Exception) {
            let re: BaseException = match (ex) {
                case x: BaseException =>
                    x.addSuppressed(e)
                    x
                case x =>
                    let txe = TransactionException(x)
                    txe.addSuppressed(e)
                    txe
            }
            try {
                rollback()
            } catch (e: Exception) {
                re.addSuppressed(e)
            }
            return re
        }
        return e
    }
    public func rollbackFor(e: Exception): Exception {
        try {
            rollback()
        } catch (ex: BaseException) {
            ex.addSuppressed(e)
            return ex
        } catch (ex: Exception) {
            let txe = TransactionException(ex)
            txe.addSuppressed(e)
            return txe
        }
        return e
    }

    /**
     * 执行本函数前必须先启动一个事务，然后执行callee，最后commit。
     * 本函数不执行回滚。
     */
    public func callAndCommit<T>(callee: () -> T): T {
        tx.getOrThrow {TransactionException("no transaction started")}
        let result = callee()
        commit()
        return result
    }
    public func save(savepoint: String): Unit {
        tx?.save(savepoint)
    }
    public func release(savepoint: String): Unit {
        tx?.release(savepoint)
    }
    /**
     * 等驱动把状态从 `Connecting` 推进过去（bug-orm.md §3.2 ORM-L9）：原先是无 sleep、无超时的死转，
     * 驱动永不推进就永远烧一核；现在按 `ORMConfig.getConnectingTimeout()` 设上限，超时抛 `ConnectionException`。
     * 起算点与上限只取一次（不能每轮重算，否则永远等不到超时）；配置读取只在真进入该分支时发生。
     */
    private func waitConnecting(): Unit {
        let connectingStart = MonoTime.now()
        let connectingTimeout = ORMConfig.getConnectingTimeout(driverName: driverName)
        while (this._connection_.state == Connecting) {
            if (MonoTime.now() - connectingStart >= connectingTimeout) {
                throw ConnectionException('connecting is timeout')
            }
        }
    }
    private prop connection: Connection {
        get() {
            while (!(this._connection_ is NoneConnection)) {
                match (this._connection_.state) {
                    case Connecting =>
                        // 等完（或超时抛出）后回到循环头重新判状态：可能已 Connected，也可能转成 Closed/Broken
                        waitConnecting()
                        continue
                    case Connected => return this._connection_
                    case Closed => throw ORMException("connection is closed")
                    case Broken =>
                        try {
                            this._connection_.close()
                        } catch (e: Exception) {
                            logger.warn(e)
                        }
                        throw ORMException("connection is broken")
                }
            }
            this._connection_ = getConnection(driverName)
            this.connection
        }
    }
    private func logMsg(now: DateTime): () -> String {
        let duration = now - start
        let sql = this.sql_
        // bug-orm.md §3.1 ORM-C3/ORM-L2：原来调 `this.args.clone()`（实为共享同一 ArrayList 的"假副本"），
        // 现直接引用原对象；闭包只在真要输出时才插值，且 `clearSql()` 是换新实例（§1.1 / ORM-1），
        // 因此读到的是本次执行当时的参数。
        let args = this.args
        {
            => "${driverName} is executing a sql: ${sql}, args: ${args}, consumed: ${duration}"
        }
    }
    private var start = DateTime.UnixEpoch
    private prop statement: Statement {
        get() {
            start = DateTime.now()
            let stmt = connection.prepareStatement(sql)
            this.stmt = stmt
            args.set(stmt)
            stmt
        }
    }

    private prop updateOrDelete: Int64 {
        get() {
            execute<Int64> {r: UpdateResult => r.rowCount}
        }
    }
    public prop update: Int64 {
        get() {
            updateOrDelete
        }
    }
    public prop delete: Int64 {
        get() {
            updateOrDelete
        }
    }
    public prop insert: Int64 {
        get() {
            execute<Int64> {r: UpdateResult => r.lastInsertId}
        }
    }

    public func singleFirst<T>(): Option<T> {
        singleFirst<T>(0)
    }
    public func singleFirst<T>(index: Int64): Option<T> {
        execute<Option<T>> {
            result =>
                while (result.next()) {
                    let value = result.get<T>(index)
                    return value
                }
                return None<T>
        }
    }
    public func singleFirst<T>(column: String): Option<T> {
        execute<Option<T>> {
            result =>
                while (result.next()) {
                    let value = result.get<T>(column)
                    return value
                }
                return None<T>
        }
    }
    public func singleList<T>(): ArrayList<T> {
        singleList<T>(0)
    }
    public func singleList<T>(index: Int64): ArrayList<T> {
        execute<ArrayList<T>> {
            result =>
                let list = ArrayList<T>()
                while (result.next()) {
                    let value = result.get<T>(index)
                    list.add(value)
                }
                return list
        }
    }
    public func singleList<T>(column: String): ArrayList<T> {
        execute<ArrayList<T>> {
            result =>
                let list = ArrayList<T>()
                while (result.next()) {
                    let value = result.get<T>(column)
                    list.add(value)
                }
                return list
        }
    }
    public func singleIterator<T>(): SingleColumnIterator<T> {
        singleIterator<T>(0)
    }
    public func singleIterator<T>(index: Int64): SingleColumnIterator<T> {
        executeIterator<SingleColumnIterator<T>> {
            r, stmt => SingleColumnIterator<T>(r, stmt, this, index: index)
        }
    }
    public func singleIterator<T>(column: String): SingleColumnIterator<T> {
        executeIterator<SingleColumnIterator<T>> {
            r, stmt => SingleColumnIterator<T>(r, stmt, this, column: column)
        }
    }
    public func first<T>(mappers: QueryMappers<T>): Option<T> {
        execute<Option<T>> {
            r => try {
                mappers.doMap(r)
            } finally {
                DirtyTag.setBeforeDirty<T>()
            }
        }
    }
    public func first<T>(): Option<T> where T <: QueryMappersInit<T> {
        if (T.isSimpleData()) {
            singleFirst<T>()
        } else {
            first<T>(T.queryMappers())
        }
    }
    public func firstToMap(): Map<String, Any> {
        execute<Map<String, Any>> {
            result => if (result.next()) {
                result.toMap()
            } else {
                EmptyMap<String, Any>.instance()
            }
        }
    }
    public func firstToDataMap(): Map<String, DataAny> {
        execute<Map<String, DataAny>> {
            result => if (result.next()) {
                result.toDataMap()
            } else {
                EmptyMap<String, DataAny>.instance()
            }
        }
    }
    public func list<T>(mappers: QueryMappers<T>): ArrayList<T> {
        execute<ArrayList<T>> {
            r => try {
                mappers.list(r)
            } finally {
                DirtyTag.setBeforeDirty<T>()
            }
        }
    }
    public func list<T>(): ArrayList<T> where T <: QueryMappersInit<T> {
        if (T.isSimpleData()) {
            singleList<T>()
        } else {
            list<T>(T.queryMappers())
        }
    }
    public func mapList(): ArrayList<HashMap<String, Any>> {
        execute<ArrayList<HashMap<String, Any>>> {
            result =>
                let list = ArrayList<HashMap<String, Any>>()
                while (result.next()) {
                    list.add(result.toMap())
                }
                list
        }
    }
    public func dataMapList(): ArrayList<HashMap<String, DataAny>> {
        execute<ArrayList<HashMap<String, DataAny>>> {
            result =>
                let list = ArrayList<HashMap<String, DataAny>>()
                while (result.next()) {
                    list.add(result.toDataMap())
                }
                list
        }
    }
    public func iterator<T>(mappers: QueryMappers<T>): QueryResultIterator<T> {
        executeIterator<QueryResultIterator<T>> {
            r, stmt => mappers.iterator(r, stmt, this)
        }
    }
    public func iterator<T>(): AbstractQueryResultIterator<T> where T <: QueryMappersInit<T> {
        if (T.isSimpleData()) {
            singleIterator<T>()
        } else {
            iterator<T>(T.queryMappers())
        }
    }
    public func one<T>(mappers: QueryMappers<T>): Option<T> {
        execute<Option<T>> {
            r => mappers.one(r)
        }
    }
    public func one<T>(): Option<T> where T <: QueryMappersInit<T> {
        if (T.isSimpleData()) {
            singleFirst<T>()
        } else {
            one<T>(T.queryMappers())
        }
    }

    // bug.md §2.13（ORM-6）/§2.14（ORM-7）：分支按绑定频率排序——常用类型在前、可空（?T）组在后。
    // 逐元素走这里时，失败的类型检查次数从「位次」降到「常数」，实测 Int64 8→1、String 16→2。
    // 各分支运行时类型互斥，顺序不影响语义；与 RootDAO.arg 的分支顺序保持同步。
    public func add<T>(arg: T): SqlExecutor where T <: ToString {
        match (arg) {
            case x: Int64 => add(x)
            case x: String => add(x)
            case x: DateTime => add(x)
            case x: Bool => add(x)
            case x: Decimal => add(x)
            case x: UInt64 => add(x)
            case x: Int32 => add(x)
            case x: Int16 => add(x)
            case x: Int8 => add(x)
            case x: UInt32 => add(x)
            case x: UInt16 => add(x)
            case x: UInt8 => add(x)
            case x: Float64 => add(x)
            case x: Float32 => add(x)
            case x: Float16 => add(x)
            case x: BigInt => add(x)
            case x: Duration => add(x)
            case x: Rune => add(x)
            case x: Array<Byte> => add(x)

            case x: ?Int64 => add(x)
            case x: ?String => add(x)
            case x: ?DateTime => add(x)
            case x: ?Bool => add(x)
            case x: ?Decimal => add(x)
            case x: ?UInt64 => add(x)
            case x: ?Int32 => add(x)
            case x: ?Int16 => add(x)
            case x: ?Int8 => add(x)
            case x: ?UInt32 => add(x)
            case x: ?UInt16 => add(x)
            case x: ?UInt8 => add(x)
            case x: ?Float64 => add(x)
            case x: ?Float32 => add(x)
            case x: ?Float16 => add(x)
            case x: ?BigInt => add(x)
            case x: ?Duration => add(x)
            case x: ?Rune => add(x)
            case x: ?Array<Byte> => add(x)

            case x => add(x.toString())
        }
    }
    public func add(arg: Bool) {
        args.add(arg)
        this
    }
    public func add(arg: ?Bool) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: Int8) {
        args.add(arg)
        this
    }
    public func add(arg: ?Int8) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: UInt8) {
        args.add(arg)
        this
    }
    public func add(arg: ?UInt8) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: Int16) {
        args.add(arg)
        this
    }
    public func add(arg: ?Int16) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: UInt16) {
        args.add(arg)
        this
    }
    public func add(arg: ?UInt16) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: Int32) {
        args.add(arg)
        this
    }
    public func add(arg: ?Int32) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: UInt32) {
        args.add(arg)
        this
    }
    public func add(arg: ?UInt32) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: Int64) {
        args.add(arg)
        this
    }
    public func add(arg: ?Int64) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: UInt64) {
        args.add(arg)
        this
    }
    public func add(arg: ?UInt64) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: BigInt) {
        args.add(arg)
        this
    }
    public func add(arg: ?BigInt) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: Decimal) {
        args.add(arg)
        this
    }
    public func add(arg: ?Decimal) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: Float16) {
        args.add(arg)
        this
    }
    public func add(arg: ?Float16) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: Float32) {
        args.add(arg)
        this
    }
    public func add(arg: ?Float32) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: Float64) {
        args.add(arg)
        this
    }
    public func add(arg: ?Float64) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: Rune) {
        args.add(arg)
        this
    }
    public func add(arg: ?Rune) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: String) {
        args.add(arg)
        this
    }
    public func add(arg: ?String) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: InputStream) {
        args.add(arg)
        this
    }
    public func add(arg: ?InputStream) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: Duration) {
        args.add(arg)
        this
    }
    public func add(arg: ?Duration) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: DateTime) {
        args.add(arg)
        this
    }
    public func add(arg: ?DateTime) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func add(arg: Array<Byte>) {
        args.add(arg)
        this
    }
    public func add(arg: ?Array<Byte>) {
        match (arg) {
            case Some(x) => add(x)
            case _ => addNull()
        }
    }
    public func addNull() {
        args.addNull()
        this
    }
    public func add(arg: Any) {
        match (arg) {
            case x: ToString => add<ToString>(x)
            case x: InputStream => add(x)
            case x: ?InputStream => add(x)
            case _ => throw SqlException("Unsupported data type")
        }
    }
    protected func add(all!: SqlExecutor) {
        this.args.add(all: all.args)
    }

    public func setSql(sql: String, clearArgsAfterExec!: Bool = true): SqlExecutor {
        this.clearArgsAfterExec_ = clearArgsAfterExec
        this.sql = sql
        this
    }
    public operator func ()(sql: String): SqlExecutor {
        setSql(sql)
    }

    /**
     * bug-orm.md §3.2 ORM-C6（陷阱 1 / B）：本次执行的结果是否交出过流（BLOB/CLOB）。含流的结果**不写结果缓存**
     * ——缓存会把值留到结果集关闭之后，一旦驱动交出的是"绑定结果集/句柄的流"，缓存里留下的就是失效值。
     * 由 `execute<T>(closeBeforeReturning:extract:)` 在取数完成后写入（取 `QueryResultWrap.hadStream`）。
     */
    private var lastResultHadStream = false
    private func execute<T>(executor: () -> T): T {
        func exec() {
            if (tx.isSome()) {
                return executor()
            }
            try {
                return executor()
            } finally {
                // 结果集已移交迭代器（executeIterator 通道）时不能在这里归还连接：
                // Statement/Connection 由迭代器关闭时经 releaseActiveQueryResult()/close() 收尾
                if (!activeQueryResult) {
                    this.close()
                }
            }
        }
        try {
            // bug-orm.md §3.1 ORM-L6：只缓存 SELECT 的结果。UPDATE/INSERT 等本来就走 `clearCache = true`
            // 的分支（不建 key、只清一次缓存）；这里再按当前 SQL 前缀确认一次：非 SELECT 连 cache key 都不构造
            // ——key 会对 SqlArgs 求哈希，BLOB 参数在旧实现里会被整体格式化成字符串（等大内存峰值）。
            let v = if (useCache && !clearCache && isSelectStatement(sql)) {
                let key = SqlCacheKey(sql, args)
                match (cache.get(key)) {
                    case Some(v: T) => v
                    case Some(_) => throw ORMException("type of cached data with key '${key}' does not match")
                    case _ =>
                        let v = exec()
                        // 迭代器有状态：移交结果集的查询不写缓存，否则同一「SQL + 参数」会拿到同一个已被消费的迭代器
                        // bug-orm.md §3.2 ORM-C6（陷阱 1 / B）：含流（BLOB/CLOB）的结果同样不写缓存——判定只能在
                        // 取数之后（`lastResultHadStream` 由本次执行的内层 execute 写入，见字段注释）。
                        if (!activeQueryResult && !lastResultHadStream) {
                            cache[key] = v
                        }
                        v
                }
            } else {
                exec()
            }
            if (useCache && clearCache) {
                cache.clear()
                clearCache = false
            }
            v
        } catch (e: Exception) {
            logger.warn(e, logMsg(DateTime.now()))
            throw e
        } finally {
            //事务切面也会执行这个函数，从而一次事务内除了每次执行SQL会执行到这个finally，
            //结束事务时也会执行这个finally，不过结束事务前sql已经清除了，会导致记一行空日志
            //因此，记录日志前要做这个判断
            if (sql.size > 0) {
                logger.debug(logMsg(DateTime.now()))
                start = DateTime.UnixEpoch
                clearSql()
            }
        }
    }
    private func execute<T>(closeBeforeReturning: Bool, executor: (Statement) -> T): T {
        execute<T> {
            let stmt = statement
            try {
                executor(stmt)
            } finally {
                // 结果集已移交迭代器时不在此关闭语句：Statement 留给 SqlExecutor.close() 统一关闭
                if (closeBeforeReturning) {
                    stmt.close()
                    this.stmt = None<Statement>
                }
            }
        }
    }
    private func execute<T>(extract: (UpdateResult) -> T): T {
        clearCache = true
        execute<T>(true) {
            stmt: Statement =>
                let result = stmt.update()
                extract(result)
        }
    }
    private func execute<T>(closeBeforeReturning: Bool, extract: (QueryResultWrap, Statement) -> T): T {
        if (activeQueryResult) {
            throw ORMException("cannot execute SQL while a previous query result is still active")
        }
        execute<T>(closeBeforeReturning) {
            stmt: Statement =>
                var r = None<QueryResultWrap>
                var ex = None<Exception>
                var handedOver = false
                try {
                    activeQueryResult = true
                    lastResultHadStream = false
                    r = Some((stmt.query() as QueryResultWrap).getOrThrow())
                    let value = extract(r.getOrThrow(), stmt)
                    // bug-orm.md §3.2 ORM-C6（陷阱 1 / B）：取数完成后再定"本次结果有没有交出流"——含流的结果不写缓存
                    // （缓存会把流留到结果集关闭之后）。必须晚于 extract：流是取数（读单元格）时才读出来的。
                    lastResultHadStream = r.getOrThrow().hadStream
                    // 走到这里说明迭代器已构造成功：结果集所有权移交，本次调用不再关闭它
                    handedOver = !closeBeforeReturning
                    value
                } catch (e: Exception) {
                    ex = Some(e)
                    throw e
                } finally {
                    // 消费型路径（closeBeforeReturning = true）与「构造中途抛异常」仍在此关闭，避免泄漏；
                    // 移交成功则由迭代器 close()/读尽时经 releaseActiveQueryResult() 收尾
                    let mustClose = closeBeforeReturning || !handedOver
                    try {
                        if (mustClose) {
                            r?.close()
                        }
                    } catch (e: Exception) {
                        logger.error(e)
                        if (let ei: BaseException <- e && let Some(eo) <- ex) {
                            ei.addSuppressed(eo)
                            throw ei
                        } else if (let Some(eo) <- ex) {
                            let ei = ORMException(e)
                            ei.addSuppressed(eo)
                            throw ei
                        }
                        throw e
                    } finally {
                        if (mustClose) {
                            activeQueryResult = false
                        }
                    }
                }
        }
    }
    /** 消费型查询：返回前关闭结果集与语句（first/singleFirst/list/... 走这条） */
    private func execute<T>(extract: (QueryResultWrap) -> T): T {
        execute<T>(true) {r, _ => extract(r)}
    }
    /** 迭代器型查询：返回前不关闭结果集/语句，把「结果集 + 语句 + executor」一并交给返回的迭代器 */
    private func executeIterator<T>(extract: (QueryResultWrap, Statement) -> T): T {
        execute<T>(false, extract)
    }
    public func execute<T>(executor: (SqlExecutor) -> T): T {
        execute<T> {
            exec: SqlExecutor => (executor(exec), true)
        }
    }

    private let rollbackExceptions = ConcurrentHashMap<String, HashSet<TypeInfo>>()
    //executor返回元组的第二个值，如果是true就执行commit，否则执行rollback
    public func execute<T>(propagation!: Propagation = ORMConfig.getTransactionPropagation(driverName: driverName),
        isoLevel!: ?TransactionIsoLevel = ORMConfig.getTransactionLevel(driverName: driverName),
        accessMode!: ?TransactionAccessMode = ORMConfig.getTransactionAccessMode(driverName: driverName),
        deferrableMode!: ?TransactionDeferrableMode = ORMConfig.getTransactionDeferrableMode(driverName: driverName),
        noRollbackFor!: ?String = ORMConfig.getTransactionNoRollbackFor(driverName: driverName),
        rollbackFor!: ?String = ORMConfig.getTransactionRollbackFor(driverName: driverName),
        executor!: (SqlExecutor) -> (T, Bool)): T {
        execute<T> {
            var txStatus = TransactionStatus.Unknown
            try {
                ORM.hooks.beforeTx()
                this.newTxAndBegin(
                    propagation: propagation,
                    isoLevel: isoLevel,
                    accessMode: accessMode,
                    deferrableMode: deferrableMode
                )
                let (result, commit) = executor(this)
                if (commit) {
                    ORM.hooks.beforeCommit(this.isReadOnly)
                    this.commit()
                    txStatus = Committed
                    ORM.hooks.afterCommit()
                    result
                } else {
                    throw ORMException()
                }
            } catch (e: Exception) {
                ORM.hooks.afterThrowing(e)
                let et = ClassTypeInfo.of(e)
                func genExceptionSet(ex: String) {
                    rollbackExceptions.computeIfAbsent(ex) {
                        let set = HashSet<TypeInfo>()
                        for (e in ex.split("|") where e.size > 0) {
                            set.add(TypeInfos.get(e.trimAscii()))
                        }
                        set
                    }
                }
                if (let Some(noRollbackFor) <- noRollbackFor && noRollbackFor.size > 0) {
                    let set: Set<TypeInfo> = genExceptionSet(noRollbackFor)
                    for (noRollback in set where et.isSubtypeOf(noRollback)) {
                        ORM.hooks.beforeCommit(this.isReadOnly)
                        let thrown = this.noRollbackFor(e)
                        txStatus = Committed
                        ORM.hooks.afterCommit()
                        throw thrown
                    }
                }
                if (let Some(rollbackFor) <- rollbackFor && rollbackFor.size > 0) {
                    let set: Set<TypeInfo> = genExceptionSet(rollbackFor)
                    for (rollback in set where et.isSubtypeOf(rollback)) {
                        ORM.hooks.beforeRollback(e)
                        let thrown = this.rollbackFor(e)
                        txStatus = Rollback
                        ORM.hooks.afterRollback(e)
                        throw thrown
                    }
                    ORM.hooks.beforeCommit(this.isReadOnly)
                    let thrown = this.noRollbackFor(e)
                    txStatus = Committed
                    ORM.hooks.afterCommit()
                    throw thrown
                } else {
                    ORM.hooks.beforeRollback(e)
                    this.rollback()
                    txStatus = Rollback
                    ORM.hooks.afterRollback(e)
                    throw e
                }
            } finally {
                ORM.hooks.afterComplete(txStatus)
                this.close()
            }
        }
    }
}
