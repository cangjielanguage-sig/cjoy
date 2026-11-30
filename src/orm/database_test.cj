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
    PooledDatasource, QueryResult, SqlDbType, SqlException, SqlOption, Statement, Transaction as SqlTransaction,
    TransactionAccessMode, TransactionDeferrableMode, TransactionIsoLevel, UpdateResult}
import std.unittest.testmacro.*
import cjoy.orm.api.*
import cjoy.orm.dialect.*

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

// 测试用查询结果
class FakeQueryResult <: QueryResult {
    private var _closed: Bool = false
    private var _nextCalled: Bool = false

    public prop columnInfos: Array<ColumnInfo> {
        get() {
            []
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
        throw SqlException("not supported")
    }

    public func getOrNull<T>(index: Int64): ?T {
        None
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
        FakeConnection()
    }

    public func isClosed(): Bool {
        false
    }

    public func close(): Unit {}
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

    static func reset(): Unit {
        lastSql = ""
        bound = ArrayList<(Int64, Any)>()
        nullIndexes = ArrayList<Int64>()
        options = ArrayList<(String, String)>()
        begun = false
        committed = false
        rolledBack = false
        connectionClosed = false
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

@Test
public class OrmApiTestCaseSuit {
    // 检查驱动收到的连接参数
    private func hasOption(key: String, value: String): Bool {
        for ((k, v) in FakeDriver.options) {
            if (k == key && v == value) {
                return true
            }
        }
        return false
    }

    // 统计驱动收到的某个连接参数次数
    private func countOption(key: String): Int64 {
        var count: Int64 = 0
        for ((k, _) in FakeDriver.options) {
            if (k == key) {
                count += 1
            }
        }
        return count
    }

    @BeforeAll
    public func setup(): Unit {
        DriverManager.register(TEST_DRIVER, FakeDriver())
        Database.registerDialect(BasicDialect(TEST_DIALECT, driver: TEST_DRIVER))
        Database.registerDialect(NumberedDialect())
    }

    @AfterAll
    public func teardown(): Unit {
        Database.deregisterDialect(TEST_DIALECT)
        Database.deregisterDialect(NUMBERED_DIALECT)
        DriverManager.deregister(TEST_DRIVER)
    }

    /**
     * 测试打开数据库与关闭连接池
     */
    @TestCase
    public func testOpenAndClose(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        @Assert(db.url, "${TEST_DIALECT}://localhost/testdb")
        @Assert(db.dialect.name, TEST_DIALECT)
        @Assert(!db.isClosed())
        db.close()
        @Assert(db.isClosed())
        try {
            db.openSession()
            @Assert(false)
        } catch (e: SqlException) {
            @Assert(e.message.contains("closed"))
        }
    }

    /**
     * 测试通过参数中的 driver 打开数据库
     */
    @TestCase
    public func testOpenWithDriverParam(): Unit {
        FakeDriver.reset()
        let db = Database.open("custom://localhost/testdb", [(SqlOption.Driver, TEST_DIALECT)])
        @Assert(db.dialect.name, TEST_DIALECT)
        @Assert(hasOption(SqlOption.Driver, TEST_DIALECT))
        db.close()
    }

    /**
     * 测试未注册方言时抛出异常，异常信息为英文
     */
    @TestCase
    public func testUnregisteredDialect(): Unit {
        try {
            Database.open("orm-api-missing://localhost/testdb")
            @Assert(false)
        } catch (e: SqlException) {
            @Assert(e.message.contains("is not registered"))
        }
    }

    /**
     * 测试会话查询、更新与参数绑定
     */
    @TestCase
    public func testQueryAndUpdate(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        @Assert(!session.isClosed())

        let result = session.query("select * from t where id = ?", [SqlValue.Value(Int64(3)), SqlValue.Null])
        @Assert(result.next())
        @Assert(!result.next())
        result.close()
        @Assert(FakeDriver.lastSql, "select * from t where id = ?")
        @Assert(FakeDriver.bound.size, 1)
        let (firstIndex, firstValue) = FakeDriver.bound[0]
        @Assert(firstIndex, 0)
        let boundValue = (firstValue as Int64).getOrThrow()
        @Assert(boundValue, 3)
        @Assert(FakeDriver.nullIndexes.size, 1)
        @Assert(FakeDriver.nullIndexes[0], 1)

        let updated = session.update("update t set id = ?", [SqlValue.Value(Int64(4))])
        @Assert(updated.rowCount, 1)
        @Assert(updated.lastInsertId, 7)

        session.close()
        @Assert(session.isClosed())
        try {
            session.query("select 1")
            @Assert(false)
        } catch (e: SqlException) {
            @Assert(e.message.contains("closed"))
        }
        db.close()
        @Assert(FakeDriver.connectionClosed)
    }

    /**
     * 测试 withTx 正常提交
     */
    @TestCase
    public func testWithTxCommit(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let tx = session.openTransaction()
        @Assert(tx.isClosed())
        let result = tx.withTx<Int64>({ sess =>
            sess.update("insert into t values (?)", [SqlValue.Value("x")])
            42
        })
        @Assert(result, 42)
        @Assert(FakeDriver.begun)
        @Assert(FakeDriver.committed)
        @Assert(!FakeDriver.rolledBack)
        @Assert(tx.isClosed())
        session.close()
        db.close()
    }

    /**
     * 测试 withTx 业务异常时回滚
     */
    @TestCase
    public func testWithTxRollback(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let tx = session.openTransaction()
        try {
            tx.withTx<Int64>({ sess =>
                sess.update("insert into t values (?)", [SqlValue.Value("x")])
                throw Exception("boom")
            })
            @Assert(false)
        } catch (e: Exception) {
            @Assert(e.message.contains("boom"))
        }
        @Assert(FakeDriver.begun)
        @Assert(!FakeDriver.committed)
        @Assert(FakeDriver.rolledBack)
        @Assert(tx.isClosed())
        session.close()
        db.close()
    }

    /**
     * 测试方言占位符改写，字符串字面量中的问号保持不变
     */
    @TestCase
    public func testDialectRewrite(): Unit {
        FakeDriver.reset()
        let db = Database.open("${NUMBERED_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let result = session.query("select '?', ?, ?", [SqlValue.Value(1), SqlValue.Value(2)])
        result.close()
        @Assert(FakeDriver.lastSql, "select '?', $1, $2")
        session.close()
        db.close()
    }

    /**
     * 测试使用 Expr 与 Clause 构建 SELECT 语句
     */
    @TestCase
    public func testBuildSelect(): Unit {
        let dialect = BasicDialect(TEST_DIALECT)
        let stmt = SqlStmt([
            Clause.Select([
                Expr.Column("id"),
                Expr.As(Expr.Column("name"), "n"),
                Expr.Call("COUNT", [Expr.Star])
            ]),
            Clause.From("app.user"),
            Clause.Join("app.order", Expr.Eq(Expr.Column("user.id"), Expr.Column("order.user_id"))),
            Clause.Where([
                Expr.And([
                    Expr.Eq(Expr.Column("user.id"), Expr.Value(SqlValue.Value(Int64(1)))),
                    Expr.Range(
                        Expr.Column("user.age"),
                        Expr.Value(SqlValue.Value(Int64(18))),
                        Expr.Value(SqlValue.Value(Int64(60)))
                    ),
                    Expr.In(Expr.Column("user.status"), [
                        Expr.Value(SqlValue.Value("A")),
                        Expr.Value(SqlValue.Value("B"))
                    ])
                ])
            ]),
            Clause.OrderBy([Expr.Ordered(Expr.Column("user.id"), OrderDirection.Desc)]),
            Clause.Limit(10),
            Clause.Offset(5)
        ])
        @Assert(stmt.sql(dialect),
            "SELECT \"id\", \"name\" AS \"n\", COUNT(*) FROM \"app\".\"user\" " +
            "JOIN \"app\".\"order\" ON \"user\".\"id\" = \"order\".\"user_id\" " +
            "WHERE (\"user\".\"id\" = ? AND \"user\".\"age\" BETWEEN ? AND ? " +
            "AND \"user\".\"status\" IN (?, ?)) " +
            "ORDER BY \"user\".\"id\" DESC LIMIT 10 OFFSET 5")
        let params = stmt.params(dialect)
        @Assert(params.size, 5)
    }

    /**
     * 测试构建 UPDATE 与 INSERT 语句
     */
    @TestCase
    public func testBuildWrite(): Unit {
        let dialect = BasicDialect(TEST_DIALECT)
        let updateStmt = SqlStmt([
            Clause.Update("user"),
            Clause.Set([
                ("name", Expr.Value(SqlValue.Value("Tom"))),
                ("age", Expr.Value(SqlValue.Value(Int64(20))))
            ]),
            Clause.Where([Expr.Eq(Expr.Column("id"), Expr.Value(SqlValue.Value(Int64(1))))])
        ])
        @Assert(updateStmt.sql(dialect),
            "UPDATE \"user\" SET \"name\" = ?, \"age\" = ? WHERE \"id\" = ?")
        @Assert(updateStmt.params(dialect).size, 3)

        let insertStmt = SqlStmt([
            Clause.Insert("user"),
            Clause.Columns(["name", "age"]),
            Clause.Values([
                [Expr.Value(SqlValue.Value("A")), Expr.Value(SqlValue.Value(Int64(1)))],
                [Expr.Value(SqlValue.Value("B")), Expr.Value(SqlValue.Value(Int64(2)))]
            ])
        ])
        @Assert(insertStmt.sql(dialect),
            "INSERT INTO \"user\" (\"name\", \"age\") VALUES (?, ?), (?, ?)")
        @Assert(insertStmt.params(dialect).size, 4)
    }

    /**
     * 测试通过会话执行 SqlStmt，占位符按方言改写且不重复改写
     */
    @TestCase
    public func testExecuteSqlStmt(): Unit {
        FakeDriver.reset()
        let db = Database.open("${NUMBERED_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let stmt = SqlStmt([
            Clause.Select([Expr.Column("id")]),
            Clause.From("t"),
            Clause.Where([Expr.Eq(Expr.Column("id"), Expr.Value(SqlValue.Value(Int64(9))))])
        ])
        let result = session.query(stmt)
        result.close()
        @Assert(FakeDriver.lastSql, "SELECT \"id\" FROM \"t\" WHERE \"id\" = $1")
        @Assert(FakeDriver.bound.size, 1)

        let updateStmt = SqlStmt([
            Clause.Update("t"),
            Clause.Set([("id", Expr.Value(SqlValue.Value(Int64(10))))])
        ])
        session.update(updateStmt)
        @Assert(FakeDriver.lastSql, "UPDATE \"t\" SET \"id\" = $1")
        @Assert(FakeDriver.bound.size, 2)
        session.close()
        db.close()
    }

    /**
     * 测试分页语法由方言决定，并支持只分页不改写占位符
     */
    @TestCase
    public func testDialectPagination(): Unit {
        let stmt = SqlStmt([
            Clause.Select([Expr.Column("id")]),
            Clause.From("user"),
            Clause.Limit(10),
            Clause.Offset(5)
        ])
        @Assert(stmt.sql(BasicDialect(TEST_DIALECT)),
            "SELECT \"id\" FROM \"user\" LIMIT 10 OFFSET 5")
        @Assert(stmt.sql(NumberedDialect()), "SELECT \"id\" FROM \"user\" LIMIT 5, 10")
        @Assert(SqlStmt([Clause.Select([Expr.Star]), Clause.From("user")]).sql(NumberedDialect()),
            "SELECT * FROM \"user\"")
    }

    /**
     * 测试 SQLite 方言使用双引号引用标识符
     */
    @TestCase
    public func testSqliteDialect(): Unit {
        let dialect = SqliteDialect()
        @Assert(dialect.name, "sqlite")
        @Assert(dialect.driver, "sqlite")
        @Assert(dialect.quoteIdentifier("name"), "\"name\"")
        @Assert(dialect.quoteIdentifier("na\"me"), "\"na\"\"me\"")
        @Assert(dialect.pagination(Some(10), Some(5)), "LIMIT 10 OFFSET 5")
        @Assert(dialect.rewrite("select * from t where id = ?"), "select * from t where id = ?")
    }

    /**
     * 测试 MySQL 与 MariaDB 方言使用反引号并生成 LIMIT offset, limit
     */
    @TestCase
    public func testMysqlAndMariadbDialects(): Unit {
        let mysql = MysqlDialect()
        let mariadb = MariadbDialect()
        @Assert(mysql.name, "mysql")
        @Assert(mariadb.name, "mariadb")
        @Assert(mysql.quoteIdentifier("na`me"), "`na``me`")
        @Assert(mariadb.quoteIdentifier("user"), "`user`")
        @Assert(mysql.pagination(Some(10), Some(5)), "LIMIT 5, 10")
        @Assert(mariadb.pagination(Some(10), None), "LIMIT 10")
        @Assert(mariadb.pagination(None, Some(5)), "LIMIT ${Int64.Max} OFFSET 5")
        @Assert(mysql.pagination(None, None), "")
    }

    /**
     * 测试 PostgreSQL 方言的编号占位符与标识符引用
     */
    @TestCase
    public func testPostgresDialect(): Unit {
        let dialect = PostgresDialect()
        @Assert(dialect.name, "postgres")
        @Assert(dialect.driver, "postgres")
        @Assert(dialect.placeholder(0), "$1")
        @Assert(dialect.placeholder(1), "$2")
        @Assert(dialect.quoteIdentifier("na\"me"), "\"na\"\"me\"")
        let stmt = SqlStmt([
            Clause.Select([Expr.Column("id")]),
            Clause.From("user"),
            Clause.Where([
                Expr.Eq(Expr.Column("id"), Expr.Value(SqlValue.Value(Int64(1)))),
                Expr.Eq(Expr.Column("name"), Expr.Value(SqlValue.Value("Tom")))
            ]),
            Clause.Limit(5),
            Clause.Offset(2)
        ])
        @Assert(stmt.sql(dialect),
            "SELECT \"id\" FROM \"user\" WHERE \"id\" = $1 AND \"name\" = $2 LIMIT 5 OFFSET 2")
        @Assert(stmt.params(dialect).size, 2)
    }

    /**
     * 测试通过 Options 打开数据库并配置连接池
     */
    @TestCase
    public func testOpenWithOptions(): Unit {
        FakeDriver.reset()
        let options = Options(user: "u", password: "p", maxPoolSize: 3, maxIdleSize: 2,
            connectionTimeout: Duration.second * 2, idleTimeout: Duration.minute * 2,
            maxLifeTime: Duration.minute * 3, keepaliveTime: Duration.second * 45)
        let db = Database.open("${TEST_DIALECT}://localhost/testdb", options)
        @Assert(db.options.user, "u")
        @Assert(db.options.maxPoolSize, 3)
        @Assert(hasOption(SqlOption.Username, "u"))
        @Assert(hasOption(SqlOption.Password, "p"))
        @Assert(hasOption(SqlOption.ConnectionTimeout, "2000"))
        db.close()

        let pool = PooledDatasource(FakeDatasource())
        options.apply(pool)
        @Assert(pool.maxSize, 3)
        @Assert(pool.maxIdleSize, 2)
        @Assert(pool.idleTimeout, Duration.minute * 2)
        @Assert(pool.maxLifeTime, Duration.minute * 3)
        @Assert(pool.keepaliveTime, Duration.second * 45)
        pool.close()
    }

    /**
     * 测试 Options 中的认证参数覆盖驱动参数中的同名配置
     */
    @TestCase
    public func testOptionsOverrideParams(): Unit {
        FakeDriver.reset()
        let options = Options(user: "new")
        let db = Database.open("custom://localhost/testdb",
            [(SqlOption.Driver, TEST_DIALECT), (SqlOption.Username, "old")], options)
        @Assert(countOption(SqlOption.Username), 1)
        @Assert(hasOption(SqlOption.Username, "new"))
        @Assert(!hasOption(SqlOption.Username, "old"))
        db.close()
    }
}
