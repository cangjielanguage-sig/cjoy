# ORM

---

## 概述

CJoy ORM 基于仓颉标准库的 `std.database.sql` 构建，提供数据库连接池、方言适配、SQL 构建、实体映射、链式 Spec 与事务等能力。

整体分层如下：

| 层次 | 主要类型 | 说明 |
|------|----------|------|
| 连接层 | `Database`、`Options`、`Session` | 管理连接池、方言与会话 |
| 方言层 | `Dialect`、`BasicDialect`、内置方言 | 处理占位符、标识符引用与分页语法差异 |
| SQL 构建层 | `Clause`、`Expr`、`SqlStmt` | 类型安全地拼装 SQL 与绑定参数 |
| 实体层 | `TableEntity`、`ResultMapper`、`Column` | 描述表结构与结果映射 |
| Spec 层 | `QuerySpec`、`InsertSpec`、`UpdateSpec`、`RemoveSpec`、`QueryMapperSpec` | 链式构造 CRUD 语句 |
| 宏层 | `@Table`、`@TableField`、`@PrimaryKey`、`@Mapper` | 自动生成实体映射代码 |

相关源码：[src/orm](../../src/orm)。

---

## 一、快速开始

### 1.1 添加依赖与导入

ORM 功能随 cjoy 一起提供，按需导入：

```cangjie
import cjoy.orm.*
import cjoy.orm.macros.*
```

`cjoy.orm.*` 已重新导出 `cjoy.orm.sql`、`cjoy.orm.dialect` 与 `cjoy.orm.entity` 子包。如果想让生成代码只依赖宏包，单独导入 `cjoy.orm.macros.*` 也可以，宏包已转出所需的运行时类型。

### 1.2 方言注册

内置方言在导入 `cjoy.orm.dialect` 时自动注册，无需手动调用：

| 方言名称 | 类名 | 占位符 | 标识符引用 | 分页语法 |
|----------|------|--------|------------|----------|
| `sqlite` | `SqliteDialect` | `?` | `"name"` | `LIMIT n OFFSET m` |
| `postgres` | `PostgresDialect` | `$1`、`$2` ... | `"name"` | `LIMIT n OFFSET m` |
| `mysql` | `MysqlDialect` | `?` | `` `name` `` | `LIMIT m, n` |
| `mariadb` | `MariadbDialect` | `?` | `` `name` `` | `LIMIT m, n` |

自定义方言可继承 `BasicDialect` 并注册：

```cangjie
class OracleDialect <: BasicDialect {
    public init() {
        super("oracle", driver: "oracle")
    }

    public override func pagination(limit: ?Int64, offset: ?Int64): String {
        match (limit) {
            case Some(count) =>
                let skip = match (offset) {
                    case Some(value) => value
                    case None => 0
                }
                "OFFSET ${skip} ROWS FETCH NEXT ${count} ROWS ONLY"
            case None => ""
        }
    }
}

Database.registerDialect(OracleDialect())
```

注册中心按名称匹配：优先取连接参数中的 `driver`，否则取 URL 的协议部分（如 `mysql://...` 对应 `mysql`）。

### 1.3 打开数据库与执行 SQL

```cangjie
let db = Database.open("sqlite://localhost/testdb")
let session = db.openSession()

// 原生 SQL，参数直接传入，() 表示 NULL
let rows = session.query("select id, name from user where age > ?", [Int64(18)])
while (rows.next()) {
    let id = rows.get<Int64>(0)
}
rows.close()

session.close()
db.close()
```

要点：

- `Database.open` 支持 `url`、`url + params`、`url + options`、`url + params + options` 四种重载。
- 打开时会先探测连接可用性：获取连接失败会记录 ERROR 日志、关闭连接池并抛出异常，只有连接成功才返回 `Database`。
- `Options` 中的用户名/密码会覆盖 `params` 中的同名配置；只配置其中一项时，会丢弃另一项的旧值，避免新旧凭据混用。
- 会话不是线程安全的；查询结果应在会话关闭前使用完毕。
- 结果集用完后应调用 `close()`，它会同时释放关联的预编译语句。

### 1.4 连接配置

```cangjie
let options = Options(
    user: "root",
    password: "secret",
    maxPoolSize: 10,
    maxIdleSize: 2,
    connectionTimeout: Duration.second * 30,
    idleTimeout: Duration.minute * 10,
    maxLifeTime: Duration.minute * 30,
    keepaliveTime: Duration.minute,
    columnNameType: ColumnNameType.SnakeCase,
    stripUrlScheme: false
)
let db = Database.open("mysql://localhost:3306/app", options)
```

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| user / password | String | 空字符串 | 认证信息，空字符串表示不设置 |
| maxPoolSize | Int32 | 10 | 连接池最大连接数 |
| maxIdleSize | Int32 | 0 | 最大空闲连接数 |
| connectionTimeout | Duration | 30 秒 | 获取连接超时时间 |
| idleTimeout | Duration | 10 分钟 | 空闲连接超时时间 |
| maxLifeTime | Duration | 30 分钟 | 连接最大存活时间 |
| keepaliveTime | Duration | 1 分钟 | 空闲连接健康检查周期 |
| columnNameType | `ColumnNameType` | `SnakeCase` | SQL 列名风格 |
| stripUrlScheme | Bool | false | 为 true 时先去掉 URL 的 `<协议>://` 前缀再传给驱动 `open`，适用于只接收连接串的驱动（如 `xxx://:memory:` → `:memory:`） |

`ColumnNameType` 可选 `Original`（实体字段名）、`SnakeCase`（`userName` → `user_name`）、`UpperSnakeCase`（`USER_NAME`）。

---

## 二、SQL 构建器

### 2.1 表达式与子句

`SqlStmt` 由 `Clause` 列表构成，表达式中的 `Expr.Value` 会被收集为绑定参数，占位符与分页由方言生成：

```cangjie
let stmt = SqlStmt([
    Clause.Select([Expr.Column("id"), Expr.Column("name")]),
    Clause.From("app.user"),
    Clause.Join("app.order", Expr.Eq(Expr.Column("user.id"), Expr.Column("order.user_id"))),
    Clause.Where([
        Expr.And([
            Expr.Eq(Expr.Column("user.id"), Expr.Value(Int64(1))),
            Expr.Ge(Expr.Column("user.age"), Expr.Value(Int64(18)))
        ])
    ]),
    Clause.OrderBy([Expr.Ordered(Expr.Column("user.id"), OrderDirection.Desc)]),
    Clause.Limit(10),
    Clause.Offset(5)
])

let dialect = db.dialect
let text = stmt.sql(dialect)      // 占位符为当前方言风格
let params = stmt.params(dialect) // 按出现顺序的绑定参数
session.query(stmt)
```

支持的表达式包括：`Column`、`Value`、`Raw`、`Star`、`As`、`Eq/Ne/Lt/Le/Gt/Ge`、`Like`、`Add/Sub`、`In`、`IsNull/IsNotNull`、`Range`、`And/Or/Not`、`Ordered`、`Call`。

> `Expr.Raw` 会原样输出，调用方需自行保证安全；其他表达式的值均通过绑定参数传递。

其他约定：

- 空的 `Expr.In` 渲染为恒假条件 `1 = 0`，不会产生非法的 `IN ()`。
- `Clause.Limit` / `Clause.Offset` 由方言在语句末尾统一渲染。
- `Clause.FromSelect(SqlStmt)` 可以把子查询作为 FROM 源，子查询参数会并入外层语句。

### 2.2 绑定参数类型

绑定参数按运行时类型调用具体的 `Statement.set<T>`；`()` 与 `Option<T>.None` 调用 `setNull`。支持的类型：

| 类别 | 类型 |
|------|------|
| 字符串与二进制 | `String`、`Array<Byte>`、`InputStream`（CLOB/BLOB） |
| 布尔与整数 | `Bool`、`Int8`、`Int16`、`Int32`、`Int64` |
| 浮点 | `Float32`、`Float64` |
| 日期时间 | `DateTime`、`Duration` |
| 高精度数值 | `Decimal` |

对应的可空形式 `?String`、`?Int64`、`?DateTime`、`?Decimal` 等也可直接传入：有值时拆包绑定，无值时写入数据库 NULL。未支持的类型会抛出 `SqlException`，不会退化为 `set<Any>`。

---

## 三、实体定义

### 3.1 宏注解

```cangjie
import cjoy.orm.macros.*

@Table[name = "sys_user", schema = "public"]
public class UserEntity {
    @PrimaryKey[idgen = "seq_id"]
    var id: Int64 = 0

    @TableField[name = "nickname"]
    var name: String = ""

    @TableField[select = false]
    var secret: String = ""

    @TableField[nullable = true]
    var age: ?Int64 = None

    @TableField[exist = false]
    var transientValue: String = ""
}
```

| 宏 | 作用 | 属性 |
|----|------|------|
| `@Table` | 为类/结构体生成 `TableEntity` 实现 | `name`（表名，缺省为类名小写）、`schema`（缺省为空） |
| `@TableField` | 配置字段与列的映射 | `name`（列名）、`exist`（是否映射）、`select`（是否参与默认查询）、`nullable`（是否允许 NULL） |
| `@PrimaryKey` | 标记主键 | `name`（主键列名）、`idgen`（主键生成器名称） |
| `@Mapper` | 为结果类生成 `ResultMapper` 实现 | 字段可用 `@TableField` 指定列名 |

`exist = false` 的字段不参与表映射；`select = false` 的字段不会被默认 `select()` 选中，但仍在插入/更新列中。

`@Table` 还会为每个参与映射的字段生成一个静态 `Column` 快速访问属性，属性名由字段名转换为 UPPER_SNAKE_CASE，例如 `id` → `ID`、`userName` → `USER_NAME`。`getColumns()` 与 `getPrimaryKeys()` 直接返回这些属性对象（同一实例），它们也可在 QuerySpec、UpdateSpec、RemoveSpec、QueryMapperSpec 等 Spec 中直接引用，无需手写 `Column(...)`：

```cangjie
// QuerySpec 查询条件
QuerySpec<UserEntity>(session).eq(UserEntity.ID, Int64(1)).all()

// UpdateSpec 更新内容与条件
UpdateSpec<UserEntity>(session)
    .set(UserEntity.NAME, "Jerry")
    .eq(UserEntity.ID, Int64(1))
    .execute()

// RemoveSpec 条件删除
RemoveSpec<UserEntity>(session).eq(UserEntity.ID, Int64(1)).execute()

// QueryMapperSpec 投影与 JOIN 条件
QueryMapperSpec<UserEntity, UserOrderRow>(session)
    .select([UserEntity.NAME, Column("amount", table: "order")])
    .join("order") { q => q.eq(UserEntity.ID, Column("user_id", table: "order")) }
    .all()
```

结构体同样适用；`exist = false` 的字段不会生成对应属性。

为可空数据库列声明 `?T` 字段并配合 `@TableField[nullable = true]`：查询结果为 NULL 时，生成的 `bind` 会跳过赋值，字段保留默认值 `None`，不会抛类型转换异常。可空主键同样可用 `@PrimaryKey[idgen = "..."]`：主键为 `None` 时触发生成器，回填时按解包后的具体类型写入。

### 3.2 手写实体

不使用宏时，实体实现 `TableEntity<T>` 即可：

```cangjie
class UserEntity <: TableEntity<UserEntity> {
    var id: Int64 = 0
    var name: String = ""

    public static func getTableName(): String { "user" }
    public static func getSchema(): String { "" }
    public static func getPrimaryKeys(): Array<Column> { [Column("id", primaryKey: true)] }
    public static func getColumns(): Array<Column> { [Column("id"), Column("name")] }
    public static func newInstance(): UserEntity { UserEntity() }

    public func value(column: Column): Any {
        match (column.name) {
            case "id" => id
            case "name" => name
            case _ => ()
        }
    }

    public mut func bind(col: Column, result: QueryResult): Unit {
        match (columnIndex(result, col)) {
            case Some(index) =>
                match (col.name) {
                    case "id" => if (let Some(v) <- result.getOrNull<Int64>(index)) { id = v }
                    case "name" => if (let Some(v) <- result.getOrNull<String>(index)) { name = v }
                    case _ => ()
                }
            case None => ()
        }
    }
}
```

`columnIndex` 按列名（含 snake_case 与 UPPER_SNAKE_CASE）找到下标后，用 `getOrNull<字段类型>` 直接读取，避免先取 `Any` 再强转带来的类型不匹配；NULL 时跳过赋值以保留默认值。`@Table` / `@Mapper` 宏生成的 `bind` 即采用这一方式。

`TableEntity` 还提供 `hasId(column)`：默认把 `NULL`、`0`、空串、`false` 以及取值为空的 `?T` 视为“未赋值”，从而触发主键生成器。驱动不支持绑定的类型（如 `UInt`、`BigInt`、`Rune`）视为已赋值，避免生成后仍无法写入。若 `0` 是合法主键，可覆写本方法返回 `true`。

`Column` 的 `table` / `tableAlias` 用于 JOIN 查询中生成限定列名，例如 `Column("id", table: "user")`。

---

## 四、CRUD 操作

### 4.1 查询

```cangjie
let users = QuerySpec<UserEntity>(session)
    .select()                                   // 不调用时也会默认查询全部可查询列
    .eq(Column("id"), Int64(1))
    .and({ q => q.gt(Column("age"), Int64(18)).isNotNull(Column("name")) })
    .or({ q => q.likeRight(Column("name"), "Tom") })
    .orderByDesc(Column("id"))
    .limit(10)
    .offset(0)
    .all()

let first = QuerySpec<UserEntity>(session).orderByAsc(Column("id")).one()
let total = QuerySpec<UserEntity>(session).eq(Column("age"), Int64(20)).count()
```

常用过滤方法：`eq`、`notEq`、`lt/le/gt/ge`、`like`、`likeLeft`、`likeRight` 及对应的 `notLike` 系列、`inValues`、`notIn`、`isNull`、`isNotNull`、`between`、`notBetween`。每个方法都支持 `condition: Bool` 参数，为 `false` 时忽略该条件；还有 `and` / `or` 用于构造组合条件。

`groupBy` / `orderBy` / `limit` / `offset` 支持同样的条件开关；`having` 接收构造条件的 lambda，多次调用会追加条件。`and` / `or` / `having` / `join` 的 lambda 只贡献条件：在其中设置的分组、排序、分页与行锁不会污染外层查询。`one()` 会保留排序等尾子句，只把 LIMIT 设为 1；`count()` 忽略分页与排序，分组查询按分组数统计。

### 4.2 插入与主键生成器

```cangjie
class SequenceIdGenerator <: IdGenerator {
    private var current: Int64 = 0
    public func genId(): Any {
        current += 1
        current
    }
}

IdGenerators.register("seq_id", SequenceIdGenerator())

let saved = InsertSpec<UserEntity>(session).save(UserEntity(name: "Tom"))
let batch = InsertSpec<UserEntity>(session).batchSave([user1, user2])
```

主键生成器按 `@PrimaryKey[idgen = "..."]` 的名称查找；实体已有主键值时不会覆盖。`IdGenerators` 只负责注册与查找（`register` / `get` / `contains` / `remove`），内部使用 `ConcurrentHashMap`，可多线程共享。

### 4.3 更新与删除

```cangjie
// 按实体字段更新，未设置条件时按主键生成 WHERE
UpdateSpec<UserEntity>(session).update(user)

// 手工设置更新内容
UpdateSpec<UserEntity>(session)
    .set(Column("name"), "Jerry")
    .setIncrBy(Column("age"), Int64(1))
    .eq(Column("id"), Int64(1))
    .execute()

// 按主键或条件删除
RemoveSpec<UserEntity>(session).remove(user)
RemoveSpec<UserEntity>(session).batchRemove([user1, user2])
RemoveSpec<UserEntity>(session).eq(Column("id"), Int64(3)).execute()
```

`set` / `setIncrBy` / `setDecrBy` 同样支持 `condition` 参数。`RemoveSpec.execute()` 在没有条件时会抛异常，避免误删全表。

### 4.4 投影与 JOIN 查询

自定义结果类型实现 `ResultMapper<R>`（或用 `@Mapper` 宏生成），即可用 `QueryMapperSpec` 做多表投影：

```cangjie
@Mapper
public class UserOrderRow {
    @TableField[name = "nickname"]
    var name: String = ""
    var amount: Int64 = 0
}

let rows = QueryMapperSpec<UserEntity, UserOrderRow>(session)
    .select([
        Column("name", table: "user"),
        Column("amount", table: "order")
    ])
    .join("order") { q =>
        q.eq(Column("id", table: "user"), Column("user_id", table: "order"))
    }
    .eq(Column("id", table: "user"), Int64(1))
    .all()
```

`join(...)` 生成普通 `JOIN`；如需指定连接类型，可改用 `innerJoin`、`leftJoin`、`rightJoin`、`fullJoin`、`crossJoin`（分别生成 `INNER JOIN`、`LEFT JOIN`、`RIGHT JOIN`、`FULL JOIN`、`CROSS JOIN`）。`crossJoin` 的连接条件可以传空函数。

```cangjie
QueryMapperSpec<UserEntity, UserOrderRow>(session)
    .leftJoin("order") { q =>
        q.eq(UserEntity.ID, Column("user_id", table: "order"))
    }
    .all()
```

`count()` 会把 JOIN 条件一并带入计数语句。

---

## 五、事务

```cangjie
let tx = session.openTransaction()
tx.withTx({ sess =>
    InsertSpec<UserEntity>(sess).save(user)
    UpdateSpec<UserEntity>(sess).set(Column("name"), "Jerry")
        .eq(Column("id"), Int64(1)).execute()
})

// 手工控制：另开一个事务对象
let manualTx = session.openTransaction()
manualTx.begin()
manualTx.commit()   // 或 manualTx.rollback()
manualTx.close()    // 未结束时回滚
```

`withTx` 正常返回时提交，业务函数或提交失败时回滚；清理路径的回滚不会覆盖业务异常。事务对象不可重复开启：事务一旦开启过（即使已提交或回滚），再次 `begin()` 会抛出异常，应在单个会话内使用。

在事务中可用 `forUpdate()` / `forShare()` 为查询加行锁，子句追加在 `LIMIT/OFFSET` 之后：

```cangjie
let locked = QuerySpec<UserEntity>(session).forUpdate()
    .eq(UserEntity.ID, Int64(1)).one()
let shared = QuerySpec<UserEntity>(session).forShare().limit(10).all()
```

行锁由方言决定：通用方言/MySQL/PostgreSQL 生成 `FOR UPDATE` / `FOR SHARE`，MariaDB 的共享锁生成 `LOCK IN SHARE MODE`；SQLite 等不支持行锁的方言会在生成 SQL 时抛出 `SqlException`。

---

## 六、日志与排障

ORM 使用 CJoy 统一日志：

| 级别 | 内容 |
|------|------|
| INFO | 数据库打开（方言/驱动）与连接池关闭 |
| DEBUG | 方言改写后的 prepare SQL 与参数数量、事务 begin/commit/rollback |

日志名为 `cjoy.orm.sql`，把日志级别设为 DEBUG 后可观察实际执行的 SQL：

```text
[ORM] open database, dialect=sqlite, driver=sqlite
[ORM] prepare sql=SELECT "id", "name" FROM "user" WHERE "id" = ?, params=1
```

常见问题：

- **方言未注册**：确认已导入 `cjoy.orm.*`（会触发内置方言注册），或手动调用 `Database.registerDialect`。
- **主键未按预期生成**：检查 `@PrimaryKey[idgen = "..."]` 与 `IdGenerators.register` 的名称是否一致，以及实体 `hasId` 是否把当前值视为“无主键”。
- **NULL 字段绑定异常**：为可空列声明 `?T` 并加 `@TableField[nullable = true]`。

---

## 七、源码参考

- 连接与会话：[src/orm/sql](../../src/orm/sql)
- 方言实现：[src/orm/dialect](../../src/orm/dialect)
- 实体与 Spec：[src/orm/entity](../../src/orm/entity)
- 映射宏：[src/orm/macros](../../src/orm/macros)
- 单元测试：[src/orm/entity_test.cj](../../src/orm/entity_test.cj)、[src/orm/sql_builder_test.cj](../../src/orm/sql_builder_test.cj)
