/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights resvered.
 */

package examples.orm

// sqlite_driver 在导入时自动注册 "sqlite" 驱动；cjoy.orm.* 会触发内置方言注册。
import sqlite_driver.*
import cjoy.orm.*
import cjoy.orm.macros.*

// 用户实体：宏生成 TableEntity 实现，列名自动映射为 snake_case。
// select = false 的 password 列不参与默认查询，但仍参与 INSERT/UPDATE。
@Table[name = "example_user"]
public class UserEntity {
    @PrimaryKey
    var id: Int64 = 0

    var userName: String = ""

    @TableField[nullable = true]
    var age: ?Int64 = None

    @TableField[select = false]
    var password: String = ""
}

// 主键生成器：按 @PrimaryKey[idgen] 的名称注册，实体没有主键时自动回填。
class SequenceIdGenerator <: IdGenerator {
    private var current: Int64 = 1000

    public func genId(): Any {
        current += 1
        current
    }
}

// 使用生成主键的订单实体。
@Table[name = "example_order"]
public class OrderEntity {
    @PrimaryKey[idgen = "example_seq"]
    var id: Int64 = 0

    var userId: Int64 = 0

    var amount: Int64 = 0
}

// JOIN 投影结果：@Mapper 宏生成 ResultMapper 实现。
@Mapper
public class UserOrderRow {
    var userName: String = ""
    var amount: Int64 = 0
}

// 用原生 SQL 建表。
func createTables(session: Session): Unit {
    session.update("""
        CREATE TABLE example_user (
            id INTEGER PRIMARY KEY,
            user_name TEXT NOT NULL,
            age INTEGER,
            password TEXT
        )
    """)
    session.update("""
        CREATE TABLE example_order (
            id INTEGER PRIMARY KEY,
            user_id INTEGER NOT NULL,
            amount INTEGER NOT NULL
        )
    """)
}

// 原生查询：参数绑定、NULL 读取与结果集关闭。
func queryWithSql(session: Session): Unit {
    session.update("INSERT INTO example_user (id, user_name, age, password) VALUES (?, ?, ?, ?)",
        [Int64(1), "Alice", Int64(30), "secret"])
    session.update("INSERT INTO example_user (id, user_name, password) VALUES (?, ?, ?)",
        [Int64(2), "Bob", "secret"])
    let result = session.query("SELECT user_name, age FROM example_user WHERE id = ? OR id = ? ORDER BY id",
        [Int64(1), Int64(2)])
    try {
        while (result.next()) {
            let name = result.get<String>(0)
            let age = result.getOrNull<Int64>(1)
            println("SQL 查询: name=${name}, age=${age}")
        }
    } finally {
        result.close()
    }
}

// 实体 CRUD：save/batchSave、条件查询、更新与删除。
func crudWithEntities(session: Session): Unit {
    let alice = InsertSpec<UserEntity>(session).save(UserEntity(
        id: 1, userName: "Alice", age: Some(Int64(30)), password: "secret"))
    println("保存用户: id=${alice.id}")
    let batch = InsertSpec<UserEntity>(session).batchSave([
        UserEntity(id: 2, userName: "Bob", age: Some(Int64(20)), password: "secret"),
        UserEntity(id: 3, userName: "Carol", password: "secret")])
    println("批量保存: ${batch.size} 条")

    // 使用宏生成的静态列，避免手写 Column("userName")。
    let users = QuerySpec<UserEntity>(session)
        .gt(UserEntity.AGE, Int64(18))
        .orderByAsc(UserEntity.ID).all()
    for (user in users) {
        println("查询用户: id=${user.id}, name=${user.userName}, age=${user.age}")
    }
    println("用户总数: ${QuerySpec<UserEntity>(session).count()}")

    UpdateSpec<UserEntity>(session)
        .set(UserEntity.AGE, Int64(31))
        .eq(UserEntity.ID, Int64(1)).execute()
    let incr = UpdateSpec<UserEntity>(session)
        .setIncrBy(UserEntity.AGE, Int64(1))
        .eq(UserEntity.ID, Int64(1)).execute()
    println("更新行数: ${incr}")
    println("删除 Carol: ${RemoveSpec<UserEntity>(session).eq(UserEntity.ID, Int64(3)).execute()} 行")
}

// 主键生成器：实体未设置主键时自动回填。
func generatedId(session: Session): Unit {
    IdGenerators.register("example_seq", SequenceIdGenerator())
    let order = InsertSpec<OrderEntity>(session).save(OrderEntity(userId: 1, amount: 99))
    println("生成主键: order.id=${order.id}")
    IdGenerators.remove("example_seq")
}

// 投影与 JOIN：静态列带表名生成限定列，非实体表可用 Column(..., table: ...)。
func joinQuery(session: Session): Unit {
    // join 为普通 JOIN；也可用 innerJoin/leftJoin/rightJoin/fullJoin/crossJoin 指定类型
    let rows = QueryMapperSpec<UserEntity, UserOrderRow>(session)
        .select([tableColumn(UserEntity.USER_NAME, "example_user"),
            Column("amount", table: "example_order")])
        .leftJoin("example_order") { q =>
            q.eq(tableColumn(UserEntity.ID, "example_user"), Column("user_id", table: "example_order"))
        }
        .orderByAsc(Column("amount", table: "example_order")).all()
    for (row in rows) {
        println("JOIN 结果: ${row.userName} 消费 ${row.amount}")
    }
}

// 为实体静态列绑定表名，满足 JOIN 查询中的限定列名需求。
func tableColumn(col: Column, table: String): Column {
    Column(col.name, table: table, tableAlias: col.tableAlias, select: col.select,
        primaryKey: col.primaryKey, nullable: col.nullable, idGenerator: col.idGenerator)
}

// 事务：withTx 正常返回时提交，抛异常时回滚。
func transactions(session: Session): Unit {
    session.openTransaction().withTx<Unit>({ sess =>
        sess.update("INSERT INTO example_user (id, user_name) VALUES (?, ?)", [Int64(10), "Committed"])
    })
    println("事务提交: ${QuerySpec<UserEntity>(session).eq(UserEntity.ID, Int64(10)).one().isSome()}")
    try {
        session.openTransaction().withTx<Unit>({ sess =>
            sess.update("INSERT INTO example_user (id, user_name) VALUES (?, ?)", [Int64(11), "RolledBack"])
            throw Exception("business failure")
        })
    } catch (e: Exception) {
        println("事务回滚: ${e.message}")
    }
    println("回滚后存在: ${QuerySpec<UserEntity>(session).eq(UserEntity.ID, Int64(11)).one().isSome()}")
    // 事务中可用 QuerySpec.forUpdate()/forShare() 加行锁；SQLite 不支持行锁会抛 SqlException，
    // 故此处仅作说明。MySQL/PostgreSQL 生成 FOR UPDATE/FOR SHARE，MariaDB 共享锁为 LOCK IN SHARE MODE。
}

main(): Int64 {
    // 内存库：stripUrlScheme 后驱动得到 ":memory:"，maxPoolSize=1 让建表与查询共享连接。
    let db = Database.open("sqlite://:memory:", Options(stripUrlScheme: true, maxPoolSize: 1))
    let session = db.openSession()
    try {
        createTables(session)
        queryWithSql(session)
        session.update("DELETE FROM example_user")
        session.update("DELETE FROM example_order")
        crudWithEntities(session)
        generatedId(session)
        session.update("INSERT INTO example_order (user_id, amount) VALUES (?, ?)", [Int64(1), Int64(100)])
        joinQuery(session)
        transactions(session)
    } finally {
        session.close()
        db.close()
    }
    return 0
}
