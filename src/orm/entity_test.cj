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
import std.database.sql.{QueryResult, SqlException}
import cjoy.orm.macros.*
import cjoy.orm.sql.{BasicDialect, ColumnNameType, Database, LockType, Options}
import cjoy.orm.entity.*

// 不支持行锁的测试方言：复用 FakeDriver，仅覆盖 lockClause 返回 None 的场景
class NoLockDialect <: BasicDialect {
    public init() {
        super("no-lock-test", driver: TEST_DRIVER)
    }

    public override func lockClause(kind: LockType): ?String {
        None
    }
}

// 测试用实体
class UserEntity <: TableEntity<UserEntity> {
    public var id: Int64 = 0
    public var userName: String = ""
    public var age: Int64 = 0

    public init(id!: Int64 = 0, userName!: String = "", age!: Int64 = 0) {
        this.id = id
        this.userName = userName
        this.age = age
    }

    public static func getTableName(): String {
        "user"
    }

    public static func getSchema(): String {
        ""
    }

    public static func getPrimaryKeys(): Array<Column> {
        [Column("id", primaryKey: true)]
    }

    public static func getColumns(): Array<Column> {
        [Column("id"), Column("userName"), Column("age", nullable: true)]
    }

    public static func newInstance(): UserEntity {
        UserEntity()
    }

    public func value(column: Column): Any {
        match (column.name) {
            case "id" => id
            case "userName" => userName
            case "age" => age
            case _ => ()
        }
    }

    public func bind(col: Column, result: QueryResult): Unit {
        match (col.name) {
            case "id" | "i_d" => id = (columnValue(result, col) as Int64).getOrThrow()
            case "userName" | "user_name" => userName = (columnValue(result, col) as String).getOrThrow()
            case "age" => age = (columnValue(result, col) as Int64).getOrThrow()
            case _ => ()
        }
    }
}

// 多表投影结果，自身作为映射器
class UserOrderRow <: ResultMapper<UserOrderRow> {
    public var userName: String = ""
    public var amount: Int64 = 0

    public static func newInstance(): UserOrderRow {
        UserOrderRow()
    }

    public func bind(col: Column, result: QueryResult): Unit {
        match (col.name) {
            case "userName" | "user_name" => userName = (columnValue(result, col) as String).getOrThrow()
            case "amount" => amount = (columnValue(result, col) as Int64).getOrThrow()
            case _ => ()
        }
    }
}

// 带主键生成器的实体
@Table[name = "generated_user"]
public class GeneratedUser {
    @PrimaryKey[idgen = "seq_id"]
    var id: Int64 = 0
    var name: String = ""
}

@Table[name = "string_key_user"]
public class StringKeyUser {
    @PrimaryKey[idgen = "str_id"]
    var id: String = ""
    var name: String = ""
}

// 验证宏生成的静态列访问属性命名与列信息
@Table[name = "static_column_user"]
public class StaticColumnUser {
    @PrimaryKey
    var id: Int64 = 0
    var userName: String = ""
    @TableField[name = "nick_name", select: false]
    var nickName: String = ""
    @TableField[exist = false]
    var ignored: String = ""
}

// 主键 0 为合法值的实体，通过覆写 hasId 禁止生成器覆盖
class CustomIdEntity <: TableEntity<CustomIdEntity> {
    public var id: Int64 = 0

    public static func getTableName(): String {
        "custom_id"
    }

    public static func getSchema(): String {
        ""
    }

    public static func getPrimaryKeys(): Array<Column> {
        [Column("id", primaryKey: true, idGenerator: "seq_id")]
    }

    public static func getColumns(): Array<Column> {
        [Column("id", primaryKey: true, idGenerator: "seq_id")]
    }

    public static func newInstance(): CustomIdEntity {
        CustomIdEntity()
    }

    public func value(column: Column): Any {
        id
    }

    public func setId(column: Column, value: Any): Unit {
        id = (value as Int64).getOrThrow()
    }

    public func hasId(column: Column): Bool {
        true
    }
}

// value 返回 NULL 的实体，验证默认 hasId 把 NULL 视为未赋值
class NullValueEntity <: TableEntity<NullValueEntity> {
    public static func getTableName(): String {
        "null_value"
    }

    public static func getSchema(): String {
        ""
    }

    public static func getPrimaryKeys(): Array<Column> {
        [Column("id", primaryKey: true)]
    }

    public static func getColumns(): Array<Column> {
        [Column("id", primaryKey: true)]
    }

    public static func newInstance(): NullValueEntity {
        NullValueEntity()
    }
}

// 测试用主键生成器
class SequenceIdGenerator <: IdGenerator {
    private var current: Int64 = 100

    public func genId(): Any {
        current += 1
        current
    }
}

class PrefixIdGenerator <: IdGenerator {
    private var current: Int64 = 0

    public func genId(): Any {
        current += 1
        "U${current}"
    }
}

@Test
public class EntityTestCaseSuit {
    /**
     * 测试比较与模糊匹配条件
     */
    @TestCase
    public func testFilterMethods(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        QuerySpec<UserEntity>(session)
            .lt(Column("age"), Int64(30))
            .le(Column("age"), Int64(40))
            .gt(Column("id"), Int64(0))
            .ge(Column("id"), Int64(1))
            .like(Column("userName"), "%om%")
            .likeLeft(Column("userName"), "om")
            .likeRight(Column("userName"), "To")
            .all()
        @Assert(FakeDriver.lastSql,
            "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" " +
            "WHERE \"age\" < ? AND \"age\" <= ? AND \"id\" > ? AND \"id\" >= ? " +
            "AND \"user_name\" LIKE ? AND \"user_name\" LIKE ? AND \"user_name\" LIKE ?")
        @Assert(FakeDriver.bound.size, 7)
        let (_, fifthValue) = FakeDriver.bound[4]
        let fifth = (fifthValue as String).getOrThrow()
        @Assert(fifth, "%om%")
        let (_, sixthValue) = FakeDriver.bound[5]
        let sixth = (sixthValue as String).getOrThrow()
        @Assert(sixth, "%om")
        let (_, seventhValue) = FakeDriver.bound[6]
        let seventh = (seventhValue as String).getOrThrow()
        @Assert(seventh, "To%")
        session.close()
        db.close()
    }

    /**
     * 测试 NOT LIKE 系列条件与条件开关
     */
    @TestCase
    public func testNotLikeMethods(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        QuerySpec<UserEntity>(session)
            .notLike(Column("userName"), "%om%")
            .notLikeLeft(Column("userName"), "om")
            .notLikeRight(Column("userName"), "To")
            .notLike(Column("age"), "ignored", condition: false)
            .all()
        @Assert(FakeDriver.lastSql,
            "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" " +
            "WHERE NOT (\"user_name\" LIKE ?) AND NOT (\"user_name\" LIKE ?) " +
            "AND NOT (\"user_name\" LIKE ?)")
        @Assert(FakeDriver.bound.size, 3)
        let (_, firstValue) = FakeDriver.bound[0]
        let (_, secondValue) = FakeDriver.bound[1]
        let (_, thirdValue) = FakeDriver.bound[2]
        @Assert((firstValue as String).getOrThrow(), "%om%")
        @Assert((secondValue as String).getOrThrow(), "%om")
        @Assert((thirdValue as String).getOrThrow(), "To%")
        session.close()
        db.close()
    }

    /**
     * 测试 Column 的名称转换
     */
    @TestCase
    public func testColumnNames(): Unit {
        @Assert(Column("userName").snakeCaseName, "user_name")
        @Assert(Column("userName").constCaseName, "USER_NAME")
        @Assert(Column("HTTPServerId").snakeCaseName, "http_server_id")
        @Assert(Column("user_name").constCaseName, "USER_NAME")
        @Assert(Column("user-id").snakeCaseName, "user_id")
        @Assert(Column("age").select, true)
        @Assert(Column("age").primaryKey, false)
        @Assert(Column("id", primaryKey: true).primaryKey, true)
        let optionalColumn = Column("age", select: false, nullable: true)
        @Assert(optionalColumn.nullable, true)
    }

    /**
     * 测试 @Table 生成的静态列快速访问属性
     */
    @TestCase
    public func testStaticColumnAccessors(): Unit {
        @Assert(StaticColumnUser.ID.name, "id")
        @Assert(StaticColumnUser.ID.primaryKey, true)
        @Assert(StaticColumnUser.USER_NAME.name, "userName")
        @Assert(StaticColumnUser.USER_NAME.constCaseName, "USER_NAME")
        @Assert(StaticColumnUser.NICK_NAME.name, "nick_name")
        @Assert(StaticColumnUser.NICK_NAME.select, false)
        @Assert(GeneratedUser.ID.idGenerator, "seq_id")
        @Assert(GeneratedUser.NAME.name, "name")
        @Assert(refEq(StaticColumnUser.getColumns()[0], StaticColumnUser.ID), true)
        @Assert(refEq(StaticColumnUser.getColumns()[1], StaticColumnUser.USER_NAME), true)
        @Assert(refEq(StaticColumnUser.getPrimaryKeys()[0], StaticColumnUser.ID), true)
    }

    /**
     * 测试按列名从结果集读取值，兼容不同命名风格
     */
    @TestCase
    public func testColumnValueByName(): Unit {
        FakeQueryResult.row = [Int64(42)]
        FakeQueryResult.names = ["user_name"]
        let result = FakeQueryResult()
        @Assert((columnValue(result, Column("userName")) as Int64).getOrThrow(), Int64(42))
        FakeQueryResult.names = ["USER_NAME"]
        @Assert((columnValue(result, Column("userName")) as Int64).getOrThrow(), Int64(42))
        FakeQueryResult.row = [Int64(1), "Tom", Int64(20)]
        FakeQueryResult.names = ["id", "user_name", "age"]
    }

    /**
     * 测试 QuerySpec 的链式条件与结果绑定
     */
    @TestCase
    public func testQuerySpec(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let users = QuerySpec<UserEntity>(session).select()
            .eq(Column("id"), Int64(1))
            .and({ qs => qs.eq(Column("userName"), "Tom").notIn(Column("age"), [Int64(10), Int64(20)]) })
            .or({ qs => qs.eq(Column("id"), Int64(2)) })
            .all()
        @Assert(users.size, 1)
        @Assert(users[0].id, 1)
        @Assert(users[0].userName, "Tom")
        @Assert(FakeDriver.lastSql,
            "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" " +
            "WHERE \"id\" = ? AND (\"user_name\" = ? AND NOT (\"age\" IN (?, ?))) " +
            "AND (\"id\" = ?)")
        session.close()
        db.close()
    }

    /**
     * 测试行锁方法在 SQL 末尾追加 FOR UPDATE / FOR SHARE
     */
    @TestCase
    public func testQueryRowLocks(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let rows = QuerySpec<UserEntity>(session).forUpdate().eq(Column("id"), Int64(1)).all()
        @Assert(rows.size, 1)
        @Assert(FakeDriver.lastSql, "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" WHERE \"id\" = ? FOR UPDATE")
        QuerySpec<UserEntity>(session).forShare().limit(5).all()
        @Assert(FakeDriver.lastSql, "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" LIMIT 5 FOR SHARE")
        let mapper = QueryMapperSpec<UserEntity, UserOrderRow>(session).forUpdate().eq(Column("id"), Int64(1)).all()
        @Assert(mapper.size, 1)
        @Assert(FakeDriver.lastSql, "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" WHERE \"id\" = ? FOR UPDATE")
        session.close()
        db.close()
    }

    /**
     * 测试不支持行锁的方言在调用 forUpdate 时抛出 SqlException
     */
    @TestCase
    public func testUnsupportedRowLock(): Unit {
        Database.registerDialect(NoLockDialect())
        let db = Database.open("no-lock-test://:memory:")
        let session = db.openSession()
        try {
            QuerySpec<UserEntity>(session).forUpdate().all()
            @Assert(false, true)
        } catch (e: SqlException) {
            @Assert(e.message.contains("does not support row locks"))
        }
        session.close()
        db.close()
        Database.deregisterDialect("no-lock-test")
    }

    /**
     * 测试 QuerySpec.one 生成 LIMIT 1
     */
    @TestCase
    public func testQuerySpecOne(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let user = QuerySpec<UserEntity>(session).one()
        @Assert(user.isSome())
        @Assert(user.getOrThrow().age, 20)
        @Assert(FakeDriver.lastSql, "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" LIMIT 1")
        session.close()
        db.close()
    }

    /**
     * 测试 QuerySpec.count
     */
    @TestCase
    public func testQuerySpecCount(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        @Assert(QuerySpec<UserEntity>(session).eq(Column("id"), Int64(1)).count(), 1)
        @Assert(FakeDriver.lastSql, "SELECT COUNT(*) FROM \"user\" WHERE \"id\" = ?")
        session.close()
        db.close()
    }

    /**
     * 测试 InsertSpec 单条与批量插入
     */
    @TestCase
    public func testInsertSpec(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let saved = InsertSpec<UserEntity>(session).save(UserEntity(id: 1, userName: "Tom", age: 20))
        @Assert(saved.id, 1)
        @Assert(FakeDriver.lastSql,
            "INSERT INTO \"user\" (\"id\", \"user_name\", \"age\") VALUES (?, ?, ?)")
        @Assert(FakeDriver.bound.size, 3)

        FakeDriver.reset()
        let rows = [UserEntity(id: 1, userName: "Tom", age: 20), UserEntity(id: 2, userName: "Jerry", age: 18)]
        let savedRows = InsertSpec<UserEntity>(session).batchSave(rows)
        @Assert(savedRows.size, 2)
        @Assert(savedRows[1].id, 2)
        @Assert(FakeDriver.lastSql,
            "INSERT INTO \"user\" (\"id\", \"user_name\", \"age\") VALUES (?, ?, ?), (?, ?, ?)")
        @Assert(FakeDriver.bound.size, 6)
        session.close()
        db.close()
    }

    /**
     * 测试主键生成器注册与回填
     */
    @TestCase
    public func testInsertIdGeneration(): Unit {
        IdGenerators.remove("seq_id")
        IdGenerators.remove("str_id")
        IdGenerators.register("seq_id", SequenceIdGenerator())
        IdGenerators.register("str_id", PrefixIdGenerator())
        @Assert(IdGenerators.contains("seq_id"), true)
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let user = GeneratedUser()
        let saved = InsertSpec<GeneratedUser>(session).save(user)
        @Assert(saved.id, 101)
        @Assert(user.id, 101)
        @Assert(FakeDriver.lastSql,
            "INSERT INTO \"generated_user\" (\"id\", \"name\") VALUES (?, ?)")
        let (_, generatedId) = FakeDriver.bound[0]
        @Assert((generatedId as Int64).getOrThrow(), Int64(101))
        user.id = 5
        FakeDriver.reset()
        InsertSpec<GeneratedUser>(session).save(user)
        @Assert(user.id, 5)
        let (_, explicitId) = FakeDriver.bound[0]
        @Assert((explicitId as Int64).getOrThrow(), Int64(5))
        let keyed = [StringKeyUser(), StringKeyUser()]
        FakeDriver.reset()
        let savedKeyed = InsertSpec<StringKeyUser>(session).batchSave(keyed)
        @Assert(savedKeyed.size, 2)
        @Assert(savedKeyed[0].id, "U1")
        @Assert(savedKeyed[1].id, "U2")
        @Assert(keyed[0].id, "U1")
        @Assert(keyed[1].id, "U2")
        @Assert(FakeDriver.lastSql,
            "INSERT INTO \"string_key_user\" (\"id\", \"name\") VALUES (?, ?), (?, ?)")
        let (_, firstId) = FakeDriver.bound[0]
        let (_, secondId) = FakeDriver.bound[2]
        @Assert((firstId as String).getOrThrow(), "U1")
        @Assert((secondId as String).getOrThrow(), "U2")
        IdGenerators.remove("seq_id")
        @Assert(IdGenerators.contains("seq_id"), false)
        session.close()
        db.close()
        IdGenerators.remove("seq_id")
        IdGenerators.remove("str_id")
    }

    /**
     * 测试 UpdateSpec 按实体更新与手工设置
     */
    @TestCase
    public func testUpdateSpec(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let entity = UserEntity(id: 1, userName: "Tom", age: 20)
        @Assert(UpdateSpec<UserEntity>(session).update(entity), 1)
        @Assert(FakeDriver.lastSql,
            "UPDATE \"user\" SET \"user_name\" = ?, \"age\" = ? WHERE \"id\" = ?")

        FakeDriver.reset()
        @Assert(UpdateSpec<UserEntity>(session)
            .set(Column("userName"), "Jerry")
            .eq(Column("id"), Int64(1))
            .execute(), 1)
        @Assert(FakeDriver.lastSql, "UPDATE \"user\" SET \"user_name\" = ? WHERE \"id\" = ?")
        session.close()
        db.close()
    }

    /**
     * 测试自增与自减赋值
     */
    @TestCase
    public func testSetIncrByDecrBy(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        @Assert(UpdateSpec<UserEntity>(session)
            .setIncrBy(Column("age"), Int64(1))
            .setDecrBy(Column("id"), Int64(2))
            .setDecrBy(Column("userName"), "ignored", condition: false)
            .eq(Column("id"), Int64(1))
            .execute(), 1)
        @Assert(FakeDriver.lastSql,
            "UPDATE \"user\" SET \"age\" = \"age\" + ?, \"id\" = \"id\" - ? WHERE \"id\" = ?")
        @Assert(FakeDriver.bound.size, 3)
        let (_, first) = FakeDriver.bound[0]
        let (_, second) = FakeDriver.bound[1]
        @Assert((first as Int64).getOrThrow(), Int64(1))
        @Assert((second as Int64).getOrThrow(), Int64(2))
        session.close()
        db.close()
    }

    /**
     * 测试 UpdateSpec 批量 set 重载
     */
    @TestCase
    public func testUpdateSpecSetArray(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let items: Array<(Column, Any)> = [
            (Column("userName"), "Jerry"),
            (Column("age"), Int64(21))
        ]
        @Assert(UpdateSpec<UserEntity>(session)
            .set(items)
            .eq(Column("id"), Int64(1))
            .execute(), 1)
        @Assert(FakeDriver.lastSql,
            "UPDATE \"user\" SET \"user_name\" = ?, \"age\" = ? WHERE \"id\" = ?")
        @Assert(FakeDriver.bound.size, 3)
        session.close()
        db.close()
    }

    /**
     * 测试 RemoveSpec 单条、批量与条件删除
     */
    @TestCase
    public func testRemoveSpec(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let one = UserEntity(id: 1, userName: "Tom", age: 20)
        @Assert(RemoveSpec<UserEntity>(session).remove(one), 1)
        @Assert(FakeDriver.lastSql, "DELETE FROM \"user\" WHERE \"id\" = ?")

        FakeDriver.reset()
        let two = UserEntity(id: 2, userName: "Jerry", age: 18)
        RemoveSpec<UserEntity>(session).batchRemove([one, two])
        @Assert(FakeDriver.lastSql, "DELETE FROM \"user\" WHERE ((\"id\" = ?) OR (\"id\" = ?))")

        FakeDriver.reset()
        RemoveSpec<UserEntity>(session).eq(Column("id"), Int64(3)).execute()
        @Assert(FakeDriver.lastSql, "DELETE FROM \"user\" WHERE \"id\" = ?")
        session.close()
        db.close()
    }

    /**
     * 测试 QueryMapperSpec 多表投影查询
     */
    @TestCase
    public func testQueryMapperSpec(): Unit {
        FakeDriver.reset()
        FakeQueryResult.row = ["Tom", Int64(99)]
        FakeQueryResult.names = ["user_name", "amount"]
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let rows = QueryMapperSpec<UserEntity, UserOrderRow>(session)
            .select([
                Column("userName", table: "user"),
                Column("amount", table: "order")
            ])
            .join("order") { j =>
                j.eq(Column("id", table: "user"), Column("user_id", table: "order"))
            }
            .eq(Column("id", table: "user"), Int64(1))
            .all()
        @Assert(rows.size, 1)
        @Assert(rows[0].userName, "Tom")
        @Assert(rows[0].amount, 99)
        @Assert(FakeDriver.lastSql,
            "SELECT \"user\".\"user_name\", \"order\".\"amount\" FROM \"user\" " +
            "JOIN \"order\" ON \"user\".\"id\" = \"order\".\"user_id\" " +
            "WHERE \"user\".\"id\" = ?")
        FakeQueryResult.row = [Int64(1), "Tom", Int64(20)]
        FakeQueryResult.names = ["id", "user_name", "age"]
        session.close()
        db.close()
    }

    /**
     * 测试 QueryMapperSpec.count
     */
    @TestCase
    public func testQueryMapperSpecCount(): Unit {
        FakeDriver.reset()
        FakeQueryResult.row = [Int64(7)]
        FakeQueryResult.names = ["value"]
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        @Assert(QueryMapperSpec<UserEntity, UserOrderRow>(session)
            .join("order") { j =>
                j.eq(Column("id", table: "user"), Column("user_id", table: "order"))
            }
            .count(), 7)
        @Assert(FakeDriver.lastSql,
            "SELECT COUNT(*) FROM \"user\" " +
            "JOIN \"order\" ON \"user\".\"id\" = \"order\".\"user_id\"")
        FakeQueryResult.row = [Int64(1), "Tom", Int64(20)]
        FakeQueryResult.names = ["id", "user_name", "age"]
        session.close()
        db.close()
    }

    /**
     * 测试条件化分组、排序与分页，以及 notBetween
     */
    @TestCase
    public func testConditionalTailClauses(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        QuerySpec<UserEntity>(session)
            .notBetween(Column("age"), Int64(10), Int64(60))
            .groupBy([Column("id")], condition: false)
            .orderByAsc(Column("id"))
            .orderByDesc(Column("userName"), condition: false)
            .limit(10, condition: false)
            .offset(5, condition: false)
            .all()
        @Assert(FakeDriver.lastSql,
            "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" " +
            "WHERE NOT (\"age\" BETWEEN ? AND ?) ORDER BY \"id\" ASC")

        FakeDriver.reset()
        QuerySpec<UserEntity>(session)
            .groupBy([Column("id")])
            .orderByDesc(Column("id"))
            .limit(2)
            .offset(1)
            .all()
        @Assert(FakeDriver.lastSql,
            "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" " +
            "GROUP BY \"id\" ORDER BY \"id\" DESC LIMIT 2 OFFSET 1")
        session.close()
        db.close()
    }

    /**
     * 测试列名风格为原始字段名
     */
    @TestCase
    public func testColumnNameTypeOriginal(): Unit {
        FakeDriver.reset()
        let options = Options(columnNameType: ColumnNameType.Original)
        let db = Database.open("${TEST_DIALECT}://localhost/testdb", options)
        let session = db.openSession()
        QuerySpec<UserEntity>(session).select().eq(Column("userName"), "Tom").all()
        @Assert(FakeDriver.lastSql,
            "SELECT \"id\", \"userName\", \"age\" FROM \"user\" WHERE \"userName\" = ?")
        session.close()
        db.close()
    }

    /**
     * 测试列名风格为 UPPER_SNAKE_CASE
     */
    @TestCase
    public func testColumnNameTypeUpper(): Unit {
        FakeDriver.reset()
        let options = Options(columnNameType: ColumnNameType.UpperSnakeCase)
        let db = Database.open("${TEST_DIALECT}://localhost/testdb", options)
        let session = db.openSession()
        QuerySpec<UserEntity>(session).select().eq(Column("userName"), "Tom").all()
        @Assert(FakeDriver.lastSql,
            "SELECT \"ID\", \"USER_NAME\", \"AGE\" FROM \"user\" WHERE \"USER_NAME\" = ?")

        FakeDriver.reset()
        InsertSpec<UserEntity>(session).save(UserEntity(id: 1, userName: "Tom", age: 20))
        @Assert(FakeDriver.lastSql,
            "INSERT INTO \"user\" (\"ID\", \"USER_NAME\", \"AGE\") VALUES (?, ?, ?)")
        session.close()
        db.close()
    }

    /**
     * 测试 one() 保留排序等尾子句
     */
    @TestCase
    public func testQuerySpecOneWithOrder(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let user = QuerySpec<UserEntity>(session).orderByDesc(Column("id")).one()
        @Assert(user.isSome())
        @Assert(FakeDriver.lastSql,
            "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" ORDER BY \"id\" DESC LIMIT 1")
        session.close()
        db.close()
    }

    /**
     * 测试分组 count 统计分组数而不是第一组行数
     */
    @TestCase
    public func testGroupedCount(): Unit {
        FakeDriver.reset()
        FakeQueryResult.row = [Int64(2)]
        FakeQueryResult.names = ["value"]
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let count = QuerySpec<UserEntity>(session)
            .groupBy([Column("userName")])
            .having({ h => h.gt(Column("age"), Int64(18)) })
            .count()
        @Assert(count, 2)
        @Assert(FakeDriver.lastSql,
            "SELECT COUNT(*) FROM (SELECT 1 FROM \"user\" GROUP BY \"user_name\" " +
            "HAVING \"age\" > ?) AS \"_c\"")
        @Assert(FakeDriver.bound.size, 1)
        FakeQueryResult.row = [Int64(1), "Tom", Int64(20)]
        FakeQueryResult.names = ["id", "user_name", "age"]
        session.close()
        db.close()
    }

    /**
     * 测试 having 多次调用会追加，且 lambda 内的排序设置被忽略
     */
    @TestCase
    public func testHavingAppends(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        QuerySpec<UserEntity>(session)
            .groupBy([Column("id")])
            .having({ h => h.gt(Column("age"), Int64(10)).orderByAsc(Column("userName")) })
            .having({ h => h.lt(Column("age"), Int64(60)) })
            .all()
        @Assert(FakeDriver.lastSql,
            "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" GROUP BY \"id\" " +
            "HAVING \"age\" > ? AND \"age\" < ?")
        @Assert(FakeDriver.bound.size, 2)
        session.close()
        db.close()
    }

    /**
     * 测试空列表 IN 与 NOT IN 生成恒假/恒真条件
     */
    @TestCase
    public func testEmptyInValues(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        QuerySpec<UserEntity>(session).inValues(Column("id"), []).all()
        @Assert(FakeDriver.lastSql, "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" WHERE 1 = 0")
        FakeDriver.reset()
        QuerySpec<UserEntity>(session).notIn(Column("id"), []).all()
        @Assert(FakeDriver.lastSql,
            "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" WHERE NOT (1 = 0)")
        session.close()
        db.close()
    }

    /**
     * 测试 columnValueOrNull 区分 NULL 与缺失列
     */
    @TestCase
    public func testColumnValueOrNull(): Unit {
        FakeQueryResult.row = [Int64(42)]
        FakeQueryResult.names = ["user_name"]
        FakeQueryResult.nulls = [0]
        let result = FakeQueryResult()
        @Assert(columnValueOrNull(result, Column("userName")).isNone())
        FakeQueryResult.nulls = []
        @Assert((columnValueOrNull(result, Column("userName")).getOrThrow() as Int64).getOrThrow(), 42)
        @Assert(columnValueOrNull(result, Column("missing")).isNone())
        FakeQueryResult.row = [Int64(1), "Tom", Int64(20)]
        FakeQueryResult.names = ["id", "user_name", "age"]
    }

    /**
     * 测试宏生成的 bind 遇到 NULL 时保留字段默认值
     */
    @TestCase
    public func testNullColumnBinding(): Unit {
        FakeDriver.reset()
        FakeQueryResult.row = [Int64(1), "Tom"]
        FakeQueryResult.names = ["id", "name"]
        FakeQueryResult.nulls = [1]
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let users = QuerySpec<GeneratedUser>(session).select().all()
        @Assert(users.size, 1)
        @Assert(users[0].id, 1)
        @Assert(users[0].name, "")
        FakeQueryResult.nulls = []
        FakeQueryResult.row = [Int64(1), "Tom", Int64(20)]
        FakeQueryResult.names = ["id", "user_name", "age"]
        session.close()
        db.close()
    }

    /**
     * 测试 value 返回 NULL 时默认 hasId 视为未赋值
     */
    @TestCase
    public func testNullValueHasNoId(): Unit {
        let entity = NullValueEntity()
        @Assert(entity.value(Column("id")) is Unit)
        @Assert(entity.hasId(Column("id")), false)
    }

    /**
     * 测试实体可覆写 hasId 保留合法的 0 主键
     */
    @TestCase
    public func testHasIdOverride(): Unit {
        IdGenerators.remove("seq_id")
        IdGenerators.register("seq_id", SequenceIdGenerator())
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let saved = InsertSpec<CustomIdEntity>(session).save(CustomIdEntity())
        @Assert(saved.id, 0)
        @Assert(FakeDriver.bound.size, 1)
        let (_, boundValue) = FakeDriver.bound[0]
        @Assert((boundValue as Int64).getOrThrow(), 0)
        session.close()
        db.close()
        IdGenerators.remove("seq_id")
    }
}
