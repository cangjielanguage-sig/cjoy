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
import cjoy.orm.macros.*
import cjoy.orm.entity.*
import cjoy.orm.sql.{ColumnNameType, Database, Session}

// @Mapper 宏作用于类：生成 ResultMapper 实现
@Mapper
public class MappedRow {
    @TableField[name = "nick_name"]
    var name: String = ""
    var amount: Int64 = 0
}

// @Table 宏作用于结构体：生成 mut 的 bind/setId
@Table[name = "struct_user"]
public struct StructUser {
    @PrimaryKey[idgen = "seq_id"]
    var id: Int64 = 0
    var userName: String = ""
}

// @Mapper 宏作用于结构体
@Mapper
public struct StructRow {
    @TableField[name = "user_name"]
    var name: String = ""
}

// 可空主键 + 生成器回填
@Table[name = "nullable_key"]
public class NullableKeyEntity {
    @PrimaryKey[idgen = "seq_id"]
    var id: ?Int64 = None
    var name: String = ""
}

// schema 与主键自定义列名
@Table[name = "schema_user", schema = "app"]
public class SchemaUser {
    @PrimaryKey[name = "user_id"]
    var id: Int64 = 0
    @TableField[name = "user_name"]
    var name: String = ""
}

// 驱动不支持绑定的主键类型，hasId 应视为已赋值
class UnsupportedKeyEntity <: TableEntity<UnsupportedKeyEntity> {
    public var id: UInt64 = 0

    public static func getTableName(): String { "unsupported_key" }
    public static func getSchema(): String { "" }
    public static func getPrimaryKeys(): Array<Column> {
        [Column("id", primaryKey: true, idGenerator: "seq_id")]
    }
    public static func getColumns(): Array<Column> {
        [Column("id", primaryKey: true, idGenerator: "seq_id")]
    }
    public static func newInstance(): UnsupportedKeyEntity { UnsupportedKeyEntity() }
    public func value(column: Column): Any { id }
}

@Test
public class OrmCompletenessTestCaseSuit {
    /** 测试 @Mapper 宏为类生成 ResultMapper */
    @TestCase
    public func testMapperMacroOnClass(): Unit {
        FakeQueryResult.row = ["Nick", Int64(99)]
        FakeQueryResult.names = ["nick_name", "amount"]
        let row = MappedRow.newInstance()
        row.bind(Column("nick_name"), FakeQueryResult())
        row.bind(Column("amount"), FakeQueryResult())
        @Assert(row.name, "Nick")
        @Assert(row.amount, 99)
        restoreFakeRows()
    }

    /** 测试 @Table 与 @Mapper 宏作用于结构体时的 mut 方法 */
    @TestCase
    public func testMacrosOnStruct(): Unit {
        @Assert(StructUser.ID.name, "id")
        @Assert(StructUser.ID.idGenerator, "seq_id")
        @Assert(StructUser.USER_NAME.name, "userName")
        @Assert(StructUser.getColumns().size, 2)
        @Assert(StructUser.getPrimaryKeys().size, 1)
        var user = StructUser()
        user.setId(StructUser.ID, Int64(5))
        @Assert(user.id, 5)
        FakeQueryResult.row = [Int64(8), "Anna"]
        FakeQueryResult.names = ["id", "user_name"]
        var row = StructRow.newInstance()
        row.bind(Column("user_name"), FakeQueryResult())
        @Assert(row.name, "Anna")
        restoreFakeRows()
    }

    /** 测试可空主键的未赋值判断与生成器回填 */
    @TestCase
    public func testNullablePrimaryKey(): Unit {
        IdGenerators.remove("seq_id")
        IdGenerators.register("seq_id", SequenceIdGenerator())
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let empty = NullableKeyEntity()
        @Assert(empty.hasId(NullableKeyEntity.ID), false)
        let saved = InsertSpec<NullableKeyEntity>(session).save(empty)
        @Assert(saved.id.isSome())
        @Assert(FakeDriver.lastSql, "INSERT INTO \"nullable_key\" (\"id\", \"name\") VALUES (?, ?)")
        let (_, generated) = FakeDriver.bound[0]
        @Assert(generated is Int64)
        empty.setId(NullableKeyEntity.ID, Int64(42))
        @Assert(empty.id == Some(42))
        session.close()
        db.close()
        IdGenerators.remove("seq_id")
    }

    /** 测试 schema 与主键自定义列名参与 SQL 生成 */
    @TestCase
    public func testSchemaAndPrimaryKeyName(): Unit {
        @Assert(SchemaUser.getSchema(), "app")
        @Assert(SchemaUser.ID.name, "user_id")
        @Assert(SchemaUser.NAME.name, "user_name")
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        QuerySpec<SchemaUser>(session).all()
        @Assert(FakeDriver.lastSql,
            "SELECT \"user_id\", \"user_name\" FROM \"app\".\"schema_user\"")
        session.close()
        db.close()
    }

    /** 测试条件 lambda 内的分页/排序/行锁不影响外层查询 */
    @TestCase
    public func testLambdaTailIsolation(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let expected = "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" WHERE (\"id\" = ?)"
        QuerySpec<UserEntity>(session)
            .and({ q => q.eq(Column("id"), Int64(1)).limit(9).orderByAsc(Column("age")).forUpdate() })
            .all()
        @Assert(FakeDriver.lastSql, expected)
        FakeDriver.reset()
        QuerySpec<UserEntity>(session)
            .or({ q => q.eq(Column("id"), Int64(1)).offset(3).forShare() })
            .all()
        @Assert(FakeDriver.lastSql,
            "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" WHERE (\"id\" = ?)")
        session.close()
        db.close()
    }

    /** 测试 having 与 JOIN lambda 内的尾子句设置被隔离 */
    @TestCase
    public func testHavingAndJoinIsolation(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        QuerySpec<UserEntity>(session)
            .groupBy([Column("id")])
            .having({ h => h.gt(Column("age"), Int64(18)).limit(3).forShare() })
            .all()
        @Assert(FakeDriver.lastSql,
            "SELECT \"id\", \"user_name\", \"age\" FROM \"user\" GROUP BY \"id\" HAVING \"age\" > ?")
        FakeDriver.reset()
        QueryMapperSpec<UserEntity, UserOrderRow>(session)
            .join("order") { j =>
                j.eq(Column("id"), Column("user_id", table: "order")).limit(4).forUpdate()
            }
            .all()
        @Assert(!FakeDriver.lastSql.contains("LIMIT"))
        @Assert(!FakeDriver.lastSql.contains("FOR UPDATE"))
        session.close()
        db.close()
    }

    /** 测试 QueryMapperSpec 的各类 JOIN 关键字 */
    @TestCase
    public func testQueryMapperJoinTypes(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let on = { q: QueryMapperSpec<UserEntity, UserOrderRow> =>
            q.eq(Column("id"), Column("user_id", table: "order"))
        }
        QueryMapperSpec<UserEntity, UserOrderRow>(session).innerJoin("order", on).all()
        @Assert(FakeDriver.lastSql.contains("INNER JOIN \"order\""))
        QueryMapperSpec<UserEntity, UserOrderRow>(session).leftJoin("order", on).all()
        @Assert(FakeDriver.lastSql.contains("LEFT JOIN \"order\""))
        QueryMapperSpec<UserEntity, UserOrderRow>(session).rightJoin("order", on).all()
        @Assert(FakeDriver.lastSql.contains("RIGHT JOIN \"order\""))
        QueryMapperSpec<UserEntity, UserOrderRow>(session).fullJoin("order", on).all()
        @Assert(FakeDriver.lastSql.contains("FULL JOIN \"order\""))
        QueryMapperSpec<UserEntity, UserOrderRow>(session).crossJoin("order", { q => q }).all()
        @Assert(FakeDriver.lastSql.contains("CROSS JOIN \"order\""))
        session.close()
        db.close()
    }

    /** 测试驱动不支持类型的主键被视为已赋值，不触发生成器 */
    @TestCase
    public func testUnsupportedIdTypeHasValue(): Unit {
        let entity = UnsupportedKeyEntity()
        @Assert(entity.hasId(Column("id")), true)
    }

    // 还原测试夹具的默认结果集，避免影响其它测试套件
    private func restoreFakeRows(): Unit {
        FakeQueryResult.row = [Int64(1), "Tom", Int64(20)]
        FakeQueryResult.names = ["id", "user_name", "age"]
        FakeQueryResult.nulls = []
    }
}
