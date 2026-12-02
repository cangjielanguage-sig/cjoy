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

import std.collection.ArrayList
import std.database.sql.{Connection, QueryResult, SqlException, Statement, UpdateResult}
import std.sync.AtomicBool

/**
 * 数据库会话，维护方言与从连接池获取的连接。
 *
 * 会话不是线程安全的；查询结果应在会话关闭前使用完毕。
 */
public class Session <: Resource {
    private let _connection: Connection
    private let _statements: ArrayList<Statement> = ArrayList<Statement>()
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
     * @param params 绑定参数，下标从 0 开始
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
        prepare(sql, params).query()
    }

    /**
     * 执行由子句构建的查询
     *
     * @param stmt SQL 语句对象
     * @return 查询结果
     */
    public func query(stmt: SqlStmt): QueryResult {
        let (text, values) = stmt.build(dialect)
        query(text, values)
    }

    /**
     * 执行更新，返回受影响行数等信息
     *
     * @param sql SQL 语句，`?` 占位符由方言改写
     * @param params 绑定参数，下标从 0 开始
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
        prepare(sql, params).update()
    }

    /**
     * 执行由子句构建的更新
     *
     * @param stmt SQL 语句对象
     * @return 更新结果
     */
    public func update(stmt: SqlStmt): UpdateResult {
        let (text, values) = stmt.build(dialect)
        update(text, values)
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

    /** 关闭预编译语句与连接，连接将归还连接池 */
    public func close(): Unit {
        if (!_closed.compareAndSwap(false, true)) {
            return
        }
        for (statement in _statements) {
            try {
                statement.close()
            } catch (_: Exception) {
                // 关闭语句失败时继续清理其余资源
            }
        }
        _connection.close()
    }

    // 按方言改写 SQL 并设置参数，预编译语句由会话统一管理
    private func prepare(sql: String, params: Array<SqlValue>): Statement {
        if (_closed.load()) {
            throw SqlException("Database session is closed")
        }
        let statement = _connection.prepareStatement(dialect.rewrite(sql))
        _statements.add(statement)
        for (i in 0..params.size) {
            match (params[i]) {
                case SqlValue.Value(value) => statement.set(Int64(i), value)
                case SqlValue.Null => statement.setNull(Int64(i))
            }
        }
        statement
    }
}
