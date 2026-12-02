/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.orm.sql

import std.database.sql.{ColumnInfo, Connection, QueryResult, SqlDbType, SqlException, Statement, UpdateResult}
import std.io.InputStream
import std.math.numeric.Decimal
import std.sync.AtomicBool
import std.time.DateTime
import cjoy.log.macros.*

// 统计 SQL 中引用符之外的 `?` 个数，用于校验原始 SQL 的绑定参数数量
private func countPlaceholders(sql: String): Int64 {
    let runes = sql.toRuneArray()
    var quoteRune: ?Rune = None
    var count: Int64 = 0
    var i = 0
    while (i < runes.size) {
        let rune = runes[i]
        match (quoteRune) {
            case Some(q) =>
                if (rune == q) {
                    if (i + 1 < runes.size && runes[i + 1] == q) {
                        i += 1
                    } else {
                        quoteRune = None
                    }
                }
            case None =>
                if (rune == r'\'' || rune == r'"' || rune == r'`') {
                    quoteRune = rune
                } else if (rune == r'?') {
                    count += 1
                }
        }
        i += 1
    }
    count
}

// 包装查询结果，在结果关闭时同时释放对应的预编译语句
private class SessionQueryResult <: QueryResult {
    private let _result: QueryResult
    private let _statement: Statement
    private var _closed: Bool = false

    init(result: QueryResult, statement: Statement) {
        _result = result
        _statement = statement
    }

    public prop columnInfos: Array<ColumnInfo> {
        get() {
            _result.columnInfos
        }
    }

    @Deprecated
    public func next(values: Array<SqlDbType>): Bool {
        _result.next(values)
    }

    public func next(): Bool {
        _result.next()
    }

    public func get<T>(index: Int64): T {
        _result.get<T>(index)
    }

    public func getOrNull<T>(index: Int64): ?T {
        _result.getOrNull<T>(index)
    }

    public func isClosed(): Bool {
        _result.isClosed()
    }

    public func close(): Unit {
        if (_closed) {
            return
        }
        _closed = true
        _result.close()
        _statement.close()
    }
}

// 按运行时类型调用带具体类型参数的 Statement.set，避免以 Any 形式下发
private func setParameter(statement: Statement, index: Int64, value: Any): Unit {
    match (value) {
        case v: String => statement.set<String>(index, v)
        case v: Array<Byte> => statement.set<Array<Byte>>(index, v)
        case v: InputStream => statement.set<InputStream>(index, v)
        case v: Bool => statement.set<Bool>(index, v)
        case v: Int8 => statement.set<Int8>(index, v)
        case v: Int16 => statement.set<Int16>(index, v)
        case v: Int32 => statement.set<Int32>(index, v)
        case v: Int64 => statement.set<Int64>(index, v)
        case v: Float32 => statement.set<Float32>(index, v)
        case v: Float64 => statement.set<Float64>(index, v)
        case v: DateTime => statement.set<DateTime>(index, v)
        case v: Duration => statement.set<Duration>(index, v)
        case v: Decimal => statement.set<Decimal>(index, v)
        case _ => setOptionalParameter(statement, index, value)
    }
}

// Option<T> 拆包后按 T 绑定；没有值时写入数据库 NULL，不支持的类型抛出异常
private func setOptionalParameter(statement: Statement, index: Int64, value: Any): Unit {
    match (value) {
        case v: ?String => setOptional<String>(statement, index, v)
        case v: ?Array<Byte> => setOptional<Array<Byte>>(statement, index, v)
        case v: ?InputStream => setOptional<InputStream>(statement, index, v)
        case v: ?Bool => setOptional<Bool>(statement, index, v)
        case v: ?Int8 => setOptional<Int8>(statement, index, v)
        case v: ?Int16 => setOptional<Int16>(statement, index, v)
        case v: ?Int32 => setOptional<Int32>(statement, index, v)
        case v: ?Int64 => setOptional<Int64>(statement, index, v)
        case v: ?Float32 => setOptional<Float32>(statement, index, v)
        case v: ?Float64 => setOptional<Float64>(statement, index, v)
        case v: ?DateTime => setOptional<DateTime>(statement, index, v)
        case v: ?Duration => setOptional<Duration>(statement, index, v)
        case v: ?Decimal => setOptional<Decimal>(statement, index, v)
        case _ => throw SqlException("Unsupported SQL parameter type at index ${index}")
    }
}

// 泛型拆包：由调用点确定 T，保证 set<T> 收到的是解包后的具体值
private func setOptional<T>(statement: Statement, index: Int64, value: ?T): Unit {
    match (value) {
        case Some(v) => statement.set<T>(index, v)
        case None => statement.setNull(index)
    }
}

/**
 * 数据库会话，维护方言与从连接池获取的连接。
 *
 * 会话不是线程安全的；查询结果应在会话关闭前使用完毕。
 */
public class Session <: Resource {
    private let _connection: Connection
    private let _closed: AtomicBool = AtomicBool(false)

    /** 当前会话使用的方言 */
    public let dialect: Dialect
    /** 打开数据库时使用的配置 */
    public let options: Options

    internal init(dialect: Dialect, connection: Connection, options: Options) {
        this.dialect = dialect
        this._connection = connection
        this.options = options
    }

    /**
     * 执行查询，返回 std.database.sql 的结果集
     *
     * @param sql SQL 语句，`?` 占位符由方言改写
     * @return 查询结果
     */
    public func query(sql: String): QueryResult {
        query(sql, [])
    }

    /**
     * 执行查询，返回 std.database.sql 的结果集
     *
     * @param sql SQL 语句，`?` 占位符由方言改写
     * @param params 绑定参数，下标从 0 开始
     * @return 查询结果
     */
    public func query(sql: String, params: Array<SqlValue>): QueryResult {
        ensureBindCount(sql, params.size)
        executeQuery(sql, params)
    }

    /**
     * 执行由子句构建的查询
     *
     * @param stmt SQL 语句对象
     * @return 查询结果
     */
    public func query(stmt: SqlStmt): QueryResult {
        let (text, values) = stmt.build(dialect)
        executeQuery(text, values)
    }

    /**
     * 执行更新，返回受影响行数等信息
     *
     * @param sql SQL 语句，`?` 占位符由方言改写
     * @return 更新结果
     */
    public func update(sql: String): UpdateResult {
        update(sql, [])
    }

    /**
     * 执行更新，返回受影响行数等信息
     *
     * @param sql SQL 语句，`?` 占位符由方言改写
     * @param params 绑定参数，下标从 0 开始
     * @return 更新结果
     */
    public func update(sql: String, params: Array<SqlValue>): UpdateResult {
        ensureBindCount(sql, params.size)
        let statement = prepare(sql, params)
        try {
            return statement.update()
        } finally {
            statement.close()
        }
    }

    /**
     * 执行由子句构建的更新
     *
     * @param stmt SQL 语句对象
     * @return 更新结果
     */
    public func update(stmt: SqlStmt): UpdateResult {
        let (text, values) = stmt.build(dialect)
        let statement = prepare(text, values)
        try {
            return statement.update()
        } finally {
            statement.close()
        }
    }

    /**
     * 开启事务，返回尚未 begin 的事务对象
     *
     * @return 事务实例
     */
    public func openTransaction(): Transaction {
        if (_closed.load()) {
            throw SqlException("Database session is closed")
        }
        return Transaction(this, _connection.createTransaction())
    }

    /** 会话是否已关闭 */
    public func isClosed(): Bool {
        _closed.load()
    }

    /** 关闭连接，连接将归还连接池 */
    public func close(): Unit {
        if (!_closed.compareAndSwap(false, true)) {
            return
        }
        _connection.close()
    }

    // 原始 SQL 声明了 `?` 时校验绑定数量；方言原生占位符不做检查
    private func ensureBindCount(sql: String, values: Int64): Unit {
        let placeholders = countPlaceholders(sql)
        if (placeholders > 0 && placeholders != values) {
            throw SqlException("SQL declares ${placeholders} placeholders but ${values} values were bound")
        }
    }

    // 执行查询并把 Statement 生命周期绑定到结果集
    private func executeQuery(sql: String, params: Array<SqlValue>): QueryResult {
        let statement = prepare(sql, params)
        let result: QueryResult
        try {
            result = statement.query()
        } catch (e: Exception) {
            statement.close()
            throw e
        }
        SessionQueryResult(result, statement)
    }

    // 按方言改写 SQL 并设置参数，Statement 由调用方负责关闭
    private func prepare(sql: String, params: Array<SqlValue>): Statement {
        if (_closed.load()) {
            throw SqlException("Database session is closed")
        }
        let text = dialect.rewrite(sql)
        @JoyLogDebug("[ORM] prepare sql=${text}, params=${params.size}")
        let statement = _connection.prepareStatement(text)
        for (i in 0..params.size) {
            match (params[i]) {
                case SqlValue.Value(value) => setParameter(statement, Int64(i), value)
                case SqlValue.Null => statement.setNull(Int64(i))
            }
        }
        statement
    }
}
