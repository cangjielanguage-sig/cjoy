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

import std.database.sql.{PooledDatasource, SqlException, SqlOption}
import std.unittest.testmacro.*
import cjoy.orm.sql.{Database, Options, SqlValue}

@Test
public class DatabaseTestCaseSuit {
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
