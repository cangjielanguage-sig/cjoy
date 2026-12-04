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

import std.unittest.testmacro.*
import cjoy.orm.sql.*
import cjoy.orm.dialect.*

// 编号占位符 + MySQL 引用规则的测试方言，便于观察 rewrite 是否跳过引用内容
class NumberedMysqlDialect <: BasicDialect {
    public init() {
        super(TEST_DIALECT, driver: TEST_DRIVER)
    }

    public override func placeholder(index: Int64): String {
        "$${index + 1}"
    }

    public override func quoteRunes(): Array<Rune> {
        [r'\'', r'"', r'`']
    }

    public override func backslashEscapes(): Bool {
        true
    }
}

@Test
public class SqlBuilderTestCaseSuit {
    /**
     * 测试方言占位符改写，字符串字面量中的问号保持不变
     */
    @TestCase
    public func testDialectRewrite(): Unit {
        FakeDriver.reset()
        let db = Database.open("${NUMBERED_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let result = session.query("select '?', ?, ?", [1, 2])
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
                    Expr.Eq(Expr.Column("user.id"), Expr.Value(Int64(1))),
                    Expr.Range(
                        Expr.Column("user.age"),
                        Expr.Value(Int64(18)),
                        Expr.Value(Int64(60))
                    ),
                    Expr.In(Expr.Column("user.status"), [
                        Expr.Value("A"),
                        Expr.Value("B")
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
     * 测试各类型 JOIN 子句渲染
     */
    @TestCase
    public func testBuildTypedJoins(): Unit {
        let dialect = BasicDialect(TEST_DIALECT)
        let on = Expr.Eq(Expr.Column("u.id"), Expr.Column("o.user_id"))
        let cases = [
            (JoinType.Inner, "INNER JOIN"),
            (JoinType.Left, "LEFT JOIN"),
            (JoinType.Right, "RIGHT JOIN"),
            (JoinType.Full, "FULL JOIN"),
            (JoinType.Cross, "CROSS JOIN")
        ]
        for (item in cases) {
            let (kind, keyword) = item
            let stmt = SqlStmt([
                Clause.Select([Expr.Star]),
                Clause.From("u"),
                Clause.TypedJoin("o", on, kind)
            ])
            let tail = match (kind) {
                case JoinType.Cross => ""
                case _ => " ON \"u\".\"id\" = \"o\".\"user_id\""
            }
            @Assert(stmt.sql(dialect), "SELECT * FROM \"u\" ${keyword} \"o\"${tail}")
        }
        // 普通 join 保持兼容：仍渲染为 JOIN
        let plain = SqlStmt([Clause.Select([Expr.Star]), Clause.From("u"), Clause.Join("o", on)])
        @Assert(plain.sql(dialect),
            "SELECT * FROM \"u\" JOIN \"o\" ON \"u\".\"id\" = \"o\".\"user_id\"")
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
                ("name", Expr.Value("Tom")),
                ("age", Expr.Value(Int64(20)))
            ]),
            Clause.Where([Expr.Eq(Expr.Column("id"), Expr.Value(Int64(1)))])
        ])
        @Assert(updateStmt.sql(dialect),
            "UPDATE \"user\" SET \"name\" = ?, \"age\" = ? WHERE \"id\" = ?")
        @Assert(updateStmt.params(dialect).size, 3)

        let insertStmt = SqlStmt([
            Clause.Insert("user"),
            Clause.Columns(["name", "age"]),
            Clause.Values([
                [Expr.Value("A"), Expr.Value(Int64(1))],
                [Expr.Value("B"), Expr.Value(Int64(2))]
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
            Clause.Where([Expr.Eq(Expr.Column("id"), Expr.Value(Int64(9)))])
        ])
        let result = session.query(stmt)
        result.close()
        @Assert(FakeDriver.lastSql, "SELECT \"id\" FROM \"t\" WHERE \"id\" = $1")
        @Assert(FakeDriver.bound.size, 1)

        let updateStmt = SqlStmt([
            Clause.Update("t"),
            Clause.Set([("id", Expr.Value(Int64(10)))])
        ])
        session.update(updateStmt)
        @Assert(FakeDriver.lastSql, "UPDATE \"t\" SET \"id\" = $1")
        @Assert(FakeDriver.bound.size, 2)
        session.close()
        db.close()
    }

    /**
     * 测试 Expr.Value 直接承载任意值，Unit 与 Option.None 均绑定为 NULL
     */
    @TestCase
    public func testValueExprBinding(): Unit {
        let dialect = BasicDialect(TEST_DIALECT)
        let stmt = SqlStmt([
            Clause.Update("t"),
            Clause.Set([
                ("a", Expr.Value(Int64(1))),
                ("b", Expr.Value(())),
                ("c", Expr.Value(Option<Int64>.None)),
                ("d", Expr.Value("Tom"))
            ])
        ])
        @Assert(stmt.sql(dialect), "UPDATE \"t\" SET \"a\" = ?, \"b\" = ?, \"c\" = ?, \"d\" = ?")
        let params = stmt.params(dialect)
        @Assert((params[0] as Int64).getOrThrow(), 1)
        @Assert(params[1] is Unit)
        @Assert((params[2] as ?Int64).getOrThrow().isNone())
        @Assert((params[3] as String).getOrThrow(), "Tom")

        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        session.update(stmt)
        @Assert(FakeDriver.bound.size, 2)
        @Assert(FakeDriver.nullIndexes.size, 2)
        @Assert(FakeDriver.nullIndexes[0], 1)
        @Assert(FakeDriver.nullIndexes[1], 2)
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
     * 测试行锁子句渲染与各方言支持情况
     */
    @TestCase
    public func testRowLockClauses(): Unit {
        // 通用方言支持 FOR UPDATE / FOR SHARE，行锁在分页之后渲染
        let stmt = SqlStmt([
            Clause.Select([Expr.Star]),
            Clause.From("user"),
            Clause.Limit(10),
            Clause.Lock("FOR UPDATE")
        ])
        @Assert(stmt.sql(BasicDialect(TEST_DIALECT)), "SELECT * FROM \"user\" LIMIT 10 FOR UPDATE")
        @Assert(BasicDialect(TEST_DIALECT).lockClause(LockType.Share).getOrThrow(), "FOR SHARE")
        // MySQL/PostgreSQL 使用 FOR SHARE
        @Assert(MysqlDialect().lockClause(LockType.Share).getOrThrow(), "FOR SHARE")
        @Assert(PostgresDialect().lockClause(LockType.Share).getOrThrow(), "FOR SHARE")
        // MariaDB 使用 LOCK IN SHARE MODE
        @Assert(MariadbDialect().lockClause(LockType.Share).getOrThrow(), "LOCK IN SHARE MODE")
        // SQLite 无行级锁
        @Assert(SqliteDialect().lockClause(LockType.Update).isNone())
        @Assert(SqliteDialect().lockClause(LockType.Share).isNone())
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
                Expr.Eq(Expr.Column("id"), Expr.Value(Int64(1))),
                Expr.Eq(Expr.Column("name"), Expr.Value("Tom"))
            ]),
            Clause.Limit(5),
            Clause.Offset(2)
        ])
        @Assert(stmt.sql(dialect),
            "SELECT \"id\" FROM \"user\" WHERE \"id\" = $1 AND \"name\" = $2 LIMIT 5 OFFSET 2")
        @Assert(stmt.params(dialect).size, 2)
    }

    /**
     * 测试空列表 IN 渲染为恒真/恒假条件而不是非法的 IN ()
     */
    @TestCase
    public func testEmptyIn(): Unit {
        let dialect = BasicDialect(TEST_DIALECT)
        let inStmt = SqlStmt([
            Clause.Select([Expr.Column("id")]),
            Clause.From("t"),
            Clause.Where([Expr.In(Expr.Column("id"), [])])
        ])
        @Assert(inStmt.sql(dialect), "SELECT \"id\" FROM \"t\" WHERE 1 = 0")
        @Assert(inStmt.params(dialect).isEmpty())

        let notInStmt = SqlStmt([
            Clause.Select([Expr.Column("id")]),
            Clause.From("t"),
            Clause.Where([Expr.Not(Expr.In(Expr.Column("id"), []))])
        ])
        @Assert(notInStmt.sql(dialect), "SELECT \"id\" FROM \"t\" WHERE NOT (1 = 0)")
    }

    /**
     * 测试子查询 FROM 渲染并把子查询参数并入外层语句
     */
    @TestCase
    public func testFromSelect(): Unit {
        let dialect = BasicDialect(TEST_DIALECT)
        let inner = SqlStmt([
            Clause.Select([Expr.Raw("1")]),
            Clause.From("t"),
            Clause.Where([Expr.Eq(Expr.Column("id"), Expr.Value(Int64(1)))])
        ])
        let outer = SqlStmt([
            Clause.Select([Expr.Call("COUNT", [Expr.Star])]),
            Clause.FromSelect(inner)
        ])
        @Assert(outer.sql(dialect), "SELECT COUNT(*) FROM (SELECT 1 FROM \"t\" WHERE \"id\" = ?) AS \"_c\"")
        @Assert(outer.params(dialect).size, 1)
    }

    /**
     * 测试 BasicDialect 的标识符转义与 MySQL 的引用符/反斜杠处理
     */
    @TestCase
    public func testDialectEscaping(): Unit {
        let basic = BasicDialect(TEST_DIALECT)
        @Assert(basic.quoteIdentifier("na\"me"), "\"na\"\"me\"")
        let dialect = NumberedMysqlDialect()
        @Assert(dialect.rewrite("select `a?b`, 'it\\'s ?', ?"), "select `a?b`, 'it\\'s ?', $1")
    }
}
