/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.orm

import std.collection.{ArrayList, HashMap, Map}
import std.database.sql.{ColumnInfo, Connection, ConnectionState, Datasource, Driver, DriverManager,
    QueryResult, SqlDbType, SqlException, Statement, Transaction as SqlTransaction,
    TransactionAccessMode, TransactionDeferrableMode, TransactionIsoLevel, UpdateResult}
import cjoy.orm.sql.{BasicDialect, Database}

const TEST_DRIVER: String = "orm-api-test-driver"
const TEST_DIALECT: String = "orm-api-test"
const NUMBERED_DIALECT: String = "orm-api-numbered"

// 测试用更新结果
class FakeUpdateResult <: UpdateResult {
    public prop rowCount: Int64 {
        get() {
            1
        }
    }
    public prop lastInsertId: Int64 {
        get() {
            7
        }
    }
}

// 测试用列信息
class FakeColumnInfo <: ColumnInfo {
    private let _name: String

    init(name: String) {
        this._name = name
    }

    public prop name: String {
        get() {
            _name
        }
    }

    public prop typeName: String {
        get() {
            "ANY"
        }
    }

    public prop length: Int64 {
        get() {
            0
        }
    }

    public prop scale: Int64 {
        get() {
            0
        }
    }

    public prop nullable: Bool {
        get() {
            true
        }
    }

    public prop displaySize: Int64 {
        get() {
            0
        }
    }
}

// 测试用查询结果
class FakeQueryResult <: QueryResult {
    static var row: Array<Any> = [Int64(1), "Tom", Int64(20)]
    static var names: Array<String> = ["id", "user_name", "age"]
    static var nulls: Array<Int64> = []
    private var _closed: Bool = false
    private var _nextCalled: Bool = false

    public prop columnInfos: Array<ColumnInfo> {
        get() {
            let infos = ArrayList<ColumnInfo>()
            for (name in names) {
                infos.add(FakeColumnInfo(name))
            }
            infos.toArray()
        }
    }

    @Deprecated
    public func next(values: Array<SqlDbType>): Bool {
        false
    }

    public func next(): Bool {
        if (_nextCalled) {
            false
        } else {
            _nextCalled = true
            true
        }
    }

    public func get<T>(index: Int64): T {
        (row[index] as T).getOrThrow()
    }

    public func getOrNull<T>(index: Int64): ?T {
        for (i in nulls) {
            if (i == index) {
                return None
            }
        }
        row[index] as T
    }

    public func isClosed(): Bool {
        _closed
    }

    public func close(): Unit {
        _closed = true
    }
}

// 测试用预编译语句，记录 SQL 与绑定参数
class FakeStatement <: Statement {
    private let _sql: String

    public init(sql: String) {
        _sql = sql
    }

    public prop parameterColumnInfos: Array<ColumnInfo> {
        get() {
            []
        }
    }

    public func setOption(key: String, value: String): Unit {}

    @Deprecated
    public func update(params: Array<SqlDbType>): UpdateResult {
        FakeUpdateResult()
    }

    @Deprecated
    public func query(params: Array<SqlDbType>): QueryResult {
        FakeQueryResult()
    }

    public func set<T>(index: Int64, value: T): Unit {
        FakeDriver.bound.add((index, value))
    }

    public func setNull(index: Int64): Unit {
        FakeDriver.nullIndexes.add(index)
    }

    public func update(): UpdateResult {
        FakeDriver.lastSql = _sql
        FakeUpdateResult()
    }

    public func query(): QueryResult {
        FakeDriver.lastSql = _sql
        FakeQueryResult()
    }

    public func isClosed(): Bool {
        false
    }

    public func close(): Unit {}
}

// 测试用事务，记录提交与回滚调用
class FakeTransaction <: SqlTransaction {
    public mut prop isoLevel: TransactionIsoLevel {
        get() {
            TransactionIsoLevel.Unspecified
        }
        set(value) {}
    }

    public mut prop accessMode: TransactionAccessMode {
        get() {
            TransactionAccessMode.Unspecified
        }
        set(value) {}
    }

    public mut prop deferrableMode: TransactionDeferrableMode {
        get() {
            TransactionDeferrableMode.Unspecified
        }
        set(value) {}
    }

    public func begin(): Unit {
        FakeDriver.begun = true
    }

    public func commit(): Unit {
        FakeDriver.committed = true
    }

    public func rollback(): Unit {
        FakeDriver.rolledBack = true
    }

    public func rollback(savePointName: String): Unit {}

    public func save(savePointName: String): Unit {}

    public func release(savePointName: String): Unit {}
}

// 测试用连接
class FakeConnection <: Connection {
    private var _closed: Bool = false

    public prop state: ConnectionState {
        get() {
            if (_closed) { ConnectionState.Closed } else { ConnectionState.Connected }
        }
    }

    public func getMetaData(): Map<String, String> {
        HashMap<String, String>()
    }

    public func prepareStatement(sql: String): Statement {
        FakeStatement(sql)
    }

    public func createTransaction(): SqlTransaction {
        FakeTransaction()
    }

    public func isClosed(): Bool {
        _closed
    }

    public func close(): Unit {
        _closed = true
        FakeDriver.connectionClosed = true
    }
}

// 测试用数据源
class FakeDatasource <: Datasource {
    public func setOption(key: String, value: String): Unit {
        FakeDriver.options.add((key, value))
    }

    public func connect(): Connection {
        if (FakeDriver.connectFails) {
            throw SqlException("simulated connection failure")
        }
        FakeConnection()
    }

    public func isClosed(): Bool {
        false
    }

    public func close(): Unit {
        FakeDriver.datasourceClosed = true
    }
}

// 测试用驱动，通过静态字段观测 ORM 层行为
class FakeDriver <: Driver {
    static var lastSql: String = ""
    static var bound: ArrayList<(Int64, Any)> = ArrayList<(Int64, Any)>()
    static var nullIndexes: ArrayList<Int64> = ArrayList<Int64>()
    static var options: ArrayList<(String, String)> = ArrayList<(String, String)>()
    static var begun: Bool = false
    static var committed: Bool = false
    static var rolledBack: Bool = false
    static var connectionClosed: Bool = false
    static var connectFails: Bool = false
    static var datasourceClosed: Bool = false
    static var lastConnectionString: String = ""

    static func reset(): Unit {
        lastSql = ""
        lastConnectionString = ""
        bound = ArrayList<(Int64, Any)>()
        nullIndexes = ArrayList<Int64>()
        options = ArrayList<(String, String)>()
        begun = false
        committed = false
        rolledBack = false
        connectionClosed = false
        connectFails = false
        datasourceClosed = false
    }

    public prop name: String {
        get() {
            TEST_DRIVER
        }
    }

    public prop version: String {
        get() {
            "1.0"
        }
    }

    public prop preferredPooling: Bool {
        get() {
            true
        }
    }

    public func open(connectionString: String, opts: Array<(String, String)>): Datasource {
        lastConnectionString = connectionString
        for (opt in opts) {
            options.add(opt)
        }
        FakeDatasource()
    }
}

// 使用编号占位符的方言，用于验证 SQL 改写
class NumberedDialect <: BasicDialect {
    public init() {
        super(NUMBERED_DIALECT, driver: TEST_DRIVER)
    }

    public override func placeholder(index: Int64): String {
        "$${index + 1}"
    }

    // 模拟 MySQL 风格的分页语法
    public override func pagination(limit: ?Int64, offset: ?Int64): String {
        match (limit) {
            case Some(count) =>
                match (offset) {
                    case Some(skip) => "LIMIT ${skip}, ${count}"
                    case None => "LIMIT ${count}"
                }
            case None => ""
        }
    }
}

// 测试前的全局注册，所有测试套件共享
private func registerTestFixtures(): Unit {
    DriverManager.register(TEST_DRIVER, FakeDriver())
    Database.registerDialect(BasicDialect(TEST_DIALECT, driver: TEST_DRIVER))
    Database.registerDialect(NumberedDialect())
}

private let _: Unit = registerTestFixtures()
