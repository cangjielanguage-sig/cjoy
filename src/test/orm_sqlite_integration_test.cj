/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.test

import std.database.sql.SqlException
import std.unittest.testmacro.*
import cjoy.orm.sql.{Clause, Database, Expr, Options, Session, SqlStmt}
import cjoy.orm.dialect.SqliteDialect
import cjoy.orm.entity.*
import cjoy.orm.macros.*
import sqlite_driver.*

// 所有集成测试共用的内存库 URL 与配置：strip scheme 后驱动得到 ":memory:"，
// 单连接保证同一会话内的建表与查询共享状态。
private const INTEGRATION_URL: String = "sqlite://:memory:"

private func integrationOptions(): Options {
    Options(stripUrlScheme: true, maxPoolSize: 1)
}

// 集成测试实体：宏生成 TableEntity 实现，列名自动映射为 snake_case。
@Table[name = "integration_user"]
private class IntegrationUser {
    @PrimaryKey
    var id: Int64 = 0

    var userName: String = ""

    @TableField[nullable = true]
    var age: ?Int64 = None

    @TableField[select = false]
    var secret: String = ""
}

// 投影结果：宏生成 ResultMapper 实现，单表部分列与多表 JOIN 共用。
@Mapper
private class UserNameRow {
    var userName: String = ""
    var amount: Int64 = 0
}

// 为实体静态列绑定表名，满足 JOIN 查询中的限定列名需求。
private func tableColumn(col: Column, table: String): Column {
    Column(col.name, table: table, tableAlias: col.tableAlias, select: col.select,
        primaryKey: col.primaryKey, nullable: col.nullable, idGenerator: col.idGenerator)
}

// 递增主键生成器（注册名与实体列 idGenerator 对应）。
private class SqliteSeqIdGenerator <: IdGenerator {
    private var current: Int64 = 1000

    public func genId(): Any {
        current += 1
        current
    }
}

// 带主键生成器的集成测试实体，id 由 sqlite 专用生成器回填。
@Table[name = "integration_user"]
private class SqliteGeneratedUser {
    @PrimaryKey[idgen = "sqlite_seq"]
    var id: Int64 = 0

    var userName: String = ""
}

@Test
public class SqliteIntegrationTestCaseSuit {
    // 每个用例新建独立内存库并建表，避免用例之间共享状态。
    private func newSession(): (Database, Session) {
        let db = Database.open(INTEGRATION_URL, integrationOptions())
        let session = db.openSession()
        session.update("""
            CREATE TABLE integration_user (
                id INTEGER PRIMARY KEY,
                user_name TEXT NOT NULL,
                age INTEGER,
                secret TEXT
            )
        """)
        (db, session)
    }

    private func closeAll(db: Database, session: Session): Unit {
        session.close()
        db.close()
    }

    // 插入三条固定数据：Alice/30、Bob/20、Carol/NULL
    private func seed(session: Session): Unit {
        session.update("INSERT INTO integration_user (id, user_name, age, secret) VALUES (?, ?, ?, ?)",
            [Int64(1), "Alice", Int64(30), "s1"])
        session.update("INSERT INTO integration_user (id, user_name, age, secret) VALUES (?, ?, ?, ?)",
            [Int64(2), "Bob", Int64(20), "s2"])
        session.update("INSERT INTO integration_user (id, user_name, secret) VALUES (?, ?, ?)",
            [Int64(3), "Carol", "s3"])
    }

    /**
     * 测试 sqlite 方言注册、URL scheme 剥离与真实内存库连接。
     */
    @TestCase
    public func testOpenWithSqliteDriver(): Unit {
        @Assert(Database.getDialect("sqlite").isSome())
        let dialect = Database.getDialect("sqlite").getOrThrow()
        @Assert(dialect.name, "sqlite")
        @Assert(dialect.driver, "sqlite")
        @Assert(dialect.quoteIdentifier("t"), "\"t\"")
        let db = Database.open(INTEGRATION_URL, integrationOptions())
        @Assert(db.url, INTEGRATION_URL)
        @Assert(!db.isClosed())
        @Assert(!db.dialect.name.isEmpty())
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
     * 测试 Session 的原始查询、参数绑定、绑定数校验和 NULL 读取。
     */
    @TestCase
    public func testSessionQueryAndParams(): Unit {
        let (db, session) = newSession()
        try {
            seed(session)
            let result = session.query("SELECT user_name FROM integration_user WHERE id = ?", [Int64(2)])
            try {
                @Assert(result.next())
                @Assert(result.get<String>(0), "Bob")
                @Assert(!result.next())
            } finally {
                result.close()
            }
            let nullResult = session.query("SELECT age FROM integration_user WHERE id = ?", [Int64(3)])
            try {
                @Assert(nullResult.next())
                @Assert(nullResult.getOrNull<Int64>(0).isNone())
            } finally {
                nullResult.close()
            }
            try {
                session.query("SELECT user_name FROM integration_user WHERE id = ?", [])
                @Assert(false)
            } catch (e: SqlException) {
                @Assert(e.message.contains("placeholders"))
            }
        } finally {
            closeAll(db, session)
        }
    }

    /**
     * 测试 Session 更新、DDL 受影响行数为零、重复关闭会话。
     */
    @TestCase
    public func testSessionUpdate(): Unit {
        let (db, session) = newSession()
        try {
            let updated = session.update("UPDATE integration_user SET user_name = ? WHERE id = ?",
                ["Alice2", Int64(1)])
            @Assert(updated.rowCount, 0)
            @Assert(updated.lastInsertId, 0)
            let inserted = session.update("INSERT INTO integration_user (id, user_name) VALUES (?, ?)",
                [Int64(9), "Dave"])
            @Assert(inserted.rowCount, 1)
            @Assert(inserted.lastInsertId, 9)
            session.close()
            @Assert(session.isClosed())
            try {
                session.query("SELECT 1")
                @Assert(false)
            } catch (e: SqlException) {
                @Assert(e.message.contains("closed"))
            }
        } finally {
            db.close()
        }
    }

    /**
     * 测试实体 save/batchSave 落库、查询、NULL 值与 select=false 列。
     */
    @TestCase
    public func testEntityInsertAndQuery(): Unit {
        let (db, session) = newSession()
        try {
            let saved = InsertSpec<IntegrationUser>(session).save(
                IntegrationUser(id: 1, userName: "Alice", age: Some(30), secret: "top-secret"))
            @Assert(saved.id, 1)
            let batch = InsertSpec<IntegrationUser>(session).batchSave([
                IntegrationUser(id: 2, userName: "Bob", age: Some(20), secret: "s2"),
                IntegrationUser(id: 3, userName: "Carol", secret: "s3")
            ])
            @Assert(batch.size, 2)
            @Assert(InsertSpec<IntegrationUser>(session).batchSave([]).isEmpty())
            let all = QuerySpec<IntegrationUser>(session).orderByAsc(IntegrationUser.ID).all()
            @Assert(all.size, 3)
            @Assert(all[0].userName, "Alice")
            @Assert(all[0].age, Some(Int64(30)))
            @Assert(all[0].secret.isEmpty())
            @Assert(all[2].age.isNone())
            let one = QuerySpec<IntegrationUser>(session).eq(IntegrationUser.USER_NAME, "Bob").one()
            @Assert(one.isSome())
            @Assert(one.getOrThrow().userName, "Bob")
            @Assert(QuerySpec<IntegrationUser>(session).eq(IntegrationUser.USER_NAME, "Nobody").one().isNone())
            @Assert(QuerySpec<IntegrationUser>(session).count(), 3)
        } finally {
            closeAll(db, session)
        }
    }

    /**
     * 测试过滤条件（比较、LIKE、IN、NULL、BETWEEN、组合条件、条件开关）在真实 SQL 上生效。
     */
    @TestCase
    public func testEntityFilters(): Unit {
        let (db, session) = newSession()
        try {
            seed(session)
            let names = { entities: Array<IntegrationUser> =>
                entities.map { u: IntegrationUser => u.userName }
            }
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .gt(IntegrationUser.AGE, Int64(25)).orderByAsc(IntegrationUser.ID).all()), ["Alice"])
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .likeRight(IntegrationUser.USER_NAME, "A").all()), ["Alice"])
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .likeLeft(IntegrationUser.USER_NAME, "ob").all()), ["Bob"])
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .notLike(IntegrationUser.USER_NAME, "%o%").orderByAsc(IntegrationUser.ID).all()), ["Alice"])
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .inValues(IntegrationUser.USER_NAME, ["Alice", "Carol"]).orderByAsc(IntegrationUser.ID).all()),
                ["Alice", "Carol"])
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .notIn(IntegrationUser.USER_NAME, ["Alice", "Carol"]).all()), ["Bob"])
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .isNull(IntegrationUser.AGE).all()), ["Carol"])
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .isNotNull(IntegrationUser.AGE).orderByAsc(IntegrationUser.ID).all()), ["Alice", "Bob"])
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .between(IntegrationUser.AGE, Int64(20), Int64(30)).orderByAsc(IntegrationUser.ID).all()),
                ["Alice", "Bob"])
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .notBetween(IntegrationUser.AGE, Int64(20), Int64(30)).all()).isEmpty())
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .and({ q => q.ge(IntegrationUser.AGE, Int64(20)).le(IntegrationUser.AGE, Int64(30)) })
                .orderByAsc(IntegrationUser.ID).all()), ["Alice", "Bob"])
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .or({ q => q.eq(IntegrationUser.USER_NAME, "Alice").eq(IntegrationUser.USER_NAME, "Carol") })
                .orderByAsc(IntegrationUser.ID).all()), ["Alice", "Carol"])
            @Assert(names(QuerySpec<IntegrationUser>(session)
                .eq(IntegrationUser.USER_NAME, "Nobody", condition: false)
                .orderByAsc(IntegrationUser.ID).all()), ["Alice", "Bob", "Carol"])
        } finally {
            closeAll(db, session)
        }
    }

    /**
     * 测试排序、分页、分组、HAVING 与 count 忽略分页的行为。
     */
    @TestCase
    public func testOrderGroupHavingAndPaging(): Unit {
        let (db, session) = newSession()
        try {
            seed(session)
            let desc = QuerySpec<IntegrationUser>(session)
                .orderByDesc(IntegrationUser.ID).limit(2).offset(1).all()
            @Assert(desc.size, 2)
            @Assert(desc[0].id, 2)
            @Assert(desc[1].id, 1)
            @Assert(QuerySpec<IntegrationUser>(session).limit(1).offset(2).count(), 3)
            let byAge = QuerySpec<IntegrationUser>(session)
                .select([IntegrationUser.AGE])
                .groupBy([IntegrationUser.AGE])
                .having({ q => q.gt(IntegrationUser.AGE, Int64(0)) })
                .orderByAsc(IntegrationUser.AGE)
                .all()
            @Assert(byAge.size, 2)
            @Assert(byAge[0].age, Some(Int64(20)))
            @Assert(QuerySpec<IntegrationUser>(session)
                .groupBy([IntegrationUser.AGE]).count(), 3)
            @Assert(QuerySpec<IntegrationUser>(session)
                .select([IntegrationUser.ID]).all().size, 3)
        } finally {
            closeAll(db, session)
        }
    }

    /**
     * 测试 UpdateSpec 更新实体、手工设置、自增自减与条件开关。
     */
    @TestCase
    public func testUpdateSpec(): Unit {
        let (db, session) = newSession()
        try {
            seed(session)
            let entity = IntegrationUser(id: 1, userName: "Changed", age: Some(31), secret: "new")
            @Assert(UpdateSpec<IntegrationUser>(session).update(entity), 1)
            let reloaded = QuerySpec<IntegrationUser>(session).eq(IntegrationUser.ID, Int64(1)).one().getOrThrow()
            @Assert(reloaded.userName, "Changed")
            @Assert(reloaded.age, Some(Int64(31)))
            @Assert(reloaded.secret.isEmpty())
            @Assert(UpdateSpec<IntegrationUser>(session)
                .set(IntegrationUser.USER_NAME, "OnlyBob")
                .setIncrBy(IntegrationUser.AGE, Int64(5))
                .eq(IntegrationUser.ID, Int64(2))
                .execute(), 1)
            let bob = QuerySpec<IntegrationUser>(session).eq(IntegrationUser.ID, Int64(2)).one().getOrThrow()
            @Assert(bob.userName, "OnlyBob")
            @Assert(bob.age, Some(Int64(25)))
            @Assert(UpdateSpec<IntegrationUser>(session)
                .setDecrBy(IntegrationUser.AGE, Int64(3))
                .eq(IntegrationUser.ID, Int64(2))
                .execute(), 1)
            @Assert(QuerySpec<IntegrationUser>(session).eq(IntegrationUser.ID, Int64(2)).one().getOrThrow().age,
                Some(Int64(22)))
            @Assert(QuerySpec<IntegrationUser>(session)
                .eq(IntegrationUser.USER_NAME, "Noop", condition: false)
                .eq(IntegrationUser.ID, Int64(3)).one().isSome())
            try {
                UpdateSpec<IntegrationUser>(session).eq(IntegrationUser.ID, Int64(1)).execute()
                @Assert(false)
            } catch (e: SqlException) {
                @Assert(e.message.contains("No columns"))
            }
        } finally {
            closeAll(db, session)
        }
    }

    /**
     * 测试 RemoveSpec 按实体、批量、条件删除与空条件保护。
     */
    @TestCase
    public func testRemoveSpec(): Unit {
        let (db, session) = newSession()
        try {
            seed(session)
            @Assert(RemoveSpec<IntegrationUser>(session).remove(IntegrationUser(id: 1)), 1)
            @Assert(RemoveSpec<IntegrationUser>(session).batchRemove([
                IntegrationUser(id: 2), IntegrationUser(id: 3)
            ]), 2)
            @Assert(QuerySpec<IntegrationUser>(session).count(), 0)
            @Assert(RemoveSpec<IntegrationUser>(session).batchRemove([]), 0)
            seed(session)
            @Assert(RemoveSpec<IntegrationUser>(session)
                .eq(IntegrationUser.USER_NAME, "Bob").execute(), 1)
            try {
                RemoveSpec<IntegrationUser>(session).execute()
                @Assert(false)
            } catch (e: SqlException) {
                @Assert(e.message.contains("at least one condition"))
            }
        } finally {
            closeAll(db, session)
        }
    }

    /**
     * 测试 QueryMapperSpec 单表投影、真实 JOIN 与 count。
     */
    @TestCase
    public func testQueryMapperAndJoin(): Unit {
        let (db, session) = newSession()
        try {
            seed(session)
            session.update("CREATE TABLE integration_order (id INTEGER PRIMARY KEY, user_id INTEGER, amount INTEGER)")
            session.update("INSERT INTO integration_order (id, user_id, amount) VALUES (?, ?, ?)",
                [Int64(1), Int64(1), Int64(100)])
            session.update("INSERT INTO integration_order (id, user_id, amount) VALUES (?, ?, ?)",
                [Int64(2), Int64(1), Int64(200)])
            session.update("INSERT INTO integration_order (id, user_id, amount) VALUES (?, ?, ?)",
                [Int64(3), Int64(2), Int64(50)])
            let rows = QueryMapperSpec<IntegrationUser, UserNameRow>(session)
                .select([tableColumn(IntegrationUser.USER_NAME, "integration_user"), Column("amount", table: "integration_order")])
                .join("integration_order") { q =>
                    q.eq(tableColumn(IntegrationUser.ID, "integration_user"), Column("user_id", table: "integration_order"))
                }
                .eq(tableColumn(IntegrationUser.ID, "integration_user"), Int64(1))
                .orderByAsc(Column("amount", table: "integration_order"))
                .all()
            @Assert(rows.size, 2)
            @Assert(rows[0].userName, "Alice")
            @Assert(rows[0].amount, 100)
            @Assert(rows[1].amount, 200)
            @Assert(QueryMapperSpec<IntegrationUser, UserNameRow>(session)
                .join("integration_order") { q =>
                    q.eq(tableColumn(IntegrationUser.ID, "integration_user"), Column("user_id", table: "integration_order"))
                }
                .count(), 3)
            let projection = QueryMapperSpec<IntegrationUser, UserNameRow>(session)
                .select([IntegrationUser.USER_NAME])
                .eq(IntegrationUser.ID, Int64(3))
                .one()
            @Assert(projection.isSome())
            @Assert(projection.getOrThrow().userName, "Carol")
        } finally {
            closeAll(db, session)
        }
    }

    /**
     * 测试各类 JOIN 在真实 sqlite 上的语义（内连接、左外连接、交叉连接）。
     */
    @TestCase
    public func testTypedJoins(): Unit {
        let (db, session) = newSession()
        try {
            seed(session)
            session.update("CREATE TABLE integration_order (id INTEGER PRIMARY KEY, user_id INTEGER, amount INTEGER)")
            session.update("INSERT INTO integration_order (id, user_id, amount) VALUES (?, ?, ?)",
                [Int64(1), Int64(1), Int64(100)])
            // INNER JOIN：仅有订单的 Alice 出现（orderBy 需限定表名避免歧义）
            let inner = QueryMapperSpec<IntegrationUser, UserNameRow>(session)
                .select([tableColumn(IntegrationUser.USER_NAME, "integration_user")])
                .innerJoin("integration_order") { q =>
                    q.eq(tableColumn(IntegrationUser.ID, "integration_user"), Column("user_id", table: "integration_order"))
                }
                .orderByAsc(tableColumn(IntegrationUser.ID, "integration_user")).all().map<String> { r => r.userName }
            @Assert(inner, ["Alice"])
            // LEFT JOIN：所有用户都出现，无订单的用户 amount 为 NULL（映射为 0）
            let left = QueryMapperSpec<IntegrationUser, UserNameRow>(session)
                .select([tableColumn(IntegrationUser.USER_NAME, "integration_user"), Column("amount", table: "integration_order")])
                .leftJoin("integration_order") { q =>
                    q.eq(tableColumn(IntegrationUser.ID, "integration_user"), Column("user_id", table: "integration_order"))
                }
                .orderByAsc(tableColumn(IntegrationUser.ID, "integration_user")).all()
            @Assert(left.size, 3)
            @Assert(left.map<String> { r => r.userName }, ["Alice", "Bob", "Carol"])
            @Assert(left[0].amount, 100)
            @Assert(left[2].amount, 0)  // Carol 无订单，NULL 保留默认值 0
            // CROSS JOIN：笛卡尔积（3 用户 × 1 订单）
            let cross = QueryMapperSpec<IntegrationUser, UserNameRow>(session)
                .crossJoin("integration_order") { _ => QueryMapperSpec<IntegrationUser, UserNameRow>(session) }
                .count()
            @Assert(cross, 3)
        } finally {
            closeAll(db, session)
        }
    }

    /**
     * 测试 withTx 提交、异常回滚与手工事务 begin/commit/rollback。
     */
    @TestCase
    public func testTransactions(): Unit {
        let (db, session) = newSession()
        try {
            let tx = session.openTransaction()
            @Assert(tx.isClosed())
            let value = tx.withTx<Int64>({ sess =>
                sess.update("INSERT INTO integration_user (id, user_name) VALUES (?, ?)", [Int64(10), "TxCommitted"])
                42
            })
            @Assert(value, 42)
            @Assert(tx.isClosed())
            @Assert(QuerySpec<IntegrationUser>(session).eq(IntegrationUser.ID, Int64(10)).one().isSome())
            try {
                session.openTransaction().withTx<Unit>({ sess =>
                    sess.update("INSERT INTO integration_user (id, user_name) VALUES (?, ?)", [Int64(11), "TxRolledBack"])
                    throw Exception("business failure")
                })
                @Assert(false)
            } catch (e: Exception) {
                @Assert(e.message.contains("business failure"))
            }
            @Assert(QuerySpec<IntegrationUser>(session).eq(IntegrationUser.ID, Int64(11)).one().isNone())
            let manual = session.openTransaction()
            manual.begin()
            @Assert(!manual.isClosed())
            session.update("INSERT INTO integration_user (id, user_name) VALUES (?, ?)", [Int64(12), "ManualCommit"])
            manual.commit()
            @Assert(manual.isClosed())
            @Assert(QuerySpec<IntegrationUser>(session).eq(IntegrationUser.ID, Int64(12)).one().isSome())
            let rollbackTx = session.openTransaction()
            rollbackTx.begin()
            session.update("INSERT INTO integration_user (id, user_name) VALUES (?, ?)", [Int64(13), "ManualRollback"])
            rollbackTx.rollback()
            @Assert(QuerySpec<IntegrationUser>(session).eq(IntegrationUser.ID, Int64(13)).one().isNone())
            let closeTx = session.openTransaction()
            closeTx.begin()
            session.update("INSERT INTO integration_user (id, user_name) VALUES (?, ?)", [Int64(14), "CloseRollback"])
            closeTx.close()
            @Assert(closeTx.isClosed())
            @Assert(QuerySpec<IntegrationUser>(session).eq(IntegrationUser.ID, Int64(14)).one().isNone())
            try {
                rollbackTx.rollback()
                @Assert(false)
            } catch (e: SqlException) {
                @Assert(e.message.contains("not active"))
            }
        } finally {
            closeAll(db, session)
        }
    }

    /**
     * 测试主键生成器回填与原始 SqlStmt 构建在真实 sqlite 上生效。
     */
    @TestCase
    public func testIdGeneratorAndSqlStmt(): Unit {
        let (db, session) = newSession()
        try {
            IdGenerators.register("sqlite_seq", SqliteSeqIdGenerator())
            let saved = InsertSpec<SqliteGeneratedUser>(session).save(SqliteGeneratedUser(userName: "Generated"))
            @Assert(saved.id, 1001)
            @Assert(QuerySpec<SqliteGeneratedUser>(session).eq(SqliteGeneratedUser.ID, Int64(1001)).one().isSome())
            let stmt = SqlStmt([
                Clause.Select([Expr.Column("user_name")]),
                Clause.From("integration_user"),
                Clause.Where([Expr.Eq(Expr.Column("user_name"), Expr.Value("Generated"))])
            ])
            let result = session.query(stmt)
            try {
                @Assert(result.next())
                @Assert(result.get<String>(0), "Generated")
            } finally {
                result.close()
            }
        } finally {
            closeAll(db, session)
            IdGenerators.remove("sqlite_seq")
        }
    }
}
