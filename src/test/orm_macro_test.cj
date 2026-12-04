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

import std.unittest.testmacro.*
import std.collection.ArrayList
import std.database.sql.{ColumnInfo, QueryResult, SqlDbType}
import cjoy.orm.macros.*
import cjoy.orm.entity.*

// 测试中构造单列结果集，用于直接验证 bind 生成代码
class TestColumnInfo <: ColumnInfo {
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

class TestQueryResult <: QueryResult {
    private let _names: Array<String>
    private let _values: Array<Any>
    private let _isNull: Bool
    private var _nextCalled: Bool = false

    init(name: String, value: Any, isNull!: Bool = false) {
        this._names = [name]
        this._values = [value]
        this._isNull = isNull
    }

    public prop columnInfos: Array<ColumnInfo> {
        get() {
            let infos = ArrayList<ColumnInfo>()
            for (name in _names) {
                infos.add(TestColumnInfo(name))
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
        (_values[index] as T).getOrThrow()
    }

    public func getOrNull<T>(index: Int64): ?T {
        if (_isNull) {
            None
        } else {
            _values[index] as T
        }
    }

    public func isClosed(): Bool {
        false
    }

    public func close(): Unit {
    }
}

// 构造只包含一列的结果集
private func resultOf(name: String, value: Any, isNull!: Bool = false): QueryResult {
    TestQueryResult(name, value, isNull: isNull)
}

// @Table 作用于类，指定表名
@Table[name = "sys_user"]
public class MacroUser {
    @PrimaryKey
    var id: Int = 0

    @TableField[name = "nickname"]
    var name: String = ""

    var age: Int = 0

    @TableField[select = false]
    var secret: String = ""

    @TableField[exist = "false"]
    var transientValue: String = ""
}

// @Table 作用于结构体，指定模式名与主键列名
@Table[name = "person", schema = "public"]
public struct MacroPerson {
    @PrimaryKey[name = "person_id"]
    var id: Int = 0
    var fullName: String = ""
}

// @Mapper 结果映射类
@Mapper
public class MacroUserRow {
    @TableField[name = "nickname"]
    var name: String = ""
    var age: Int = 0

    @TableField[exist = false]
    var ignored: String = ""
}

// 带可空字段的实体，验证 nullable 属性与 NULL 绑定行为
@Table[name = "nullable_user"]
public class NullableUser {
    @PrimaryKey
    var id: Int64 = 0

    @TableField[nullable = true]
    var nickname: String = "default"
}

// 非默认数值类型字段，验证绑定时按字段类型读取结果
@Table[name = "counter_user"]
public class CounterUser {
    var count: Int32 = 0
}

// 可空类型字段，验证 ?Type / Option<Type> 绑定时按内部类型读取结果
@Table[name = "optional_user"]
public class OptionalUser {
    @PrimaryKey
    var id: Int64 = 0

    var nickname: ?String = None

    var score: Option<Int64> = None
}

@Test
public class OrmMacroTestCaseSuit {
    @TestCase
    public func testTableNameAndColumns(): Unit {
        @Assert(MacroUser.getTableName(), "sys_user")
        @Assert(MacroUser.getSchema(), "")
        let columns = MacroUser.getColumns()
        @Assert(columns.size, 4)
        @Assert(columns[0].name, "id")
        @Assert(columns[0].primaryKey, true)
        @Assert(columns[1].name, "nickname")
        @Assert(columns[1].primaryKey, false)
        @Assert(columns[2].name, "age")
        @Assert(columns[3].name, "secret")
        @Assert(columns[3].select, false)
    }

    @TestCase
    public func testPrimaryKeys(): Unit {
        let keys = MacroUser.getPrimaryKeys()
        @Assert(keys.size, 1)
        @Assert(keys[0].name, "id")
        @Assert(keys[0].primaryKey, true)
        @Assert(MacroPerson.getTableName(), "person")
        @Assert(MacroPerson.getSchema(), "public")
        @Assert(MacroPerson.getPrimaryKeys()[0].name, "person_id")
    }

    @TestCase
    public func testValueAndBind(): Unit {
        let entity = MacroUser.newInstance()
        entity.bind(MacroUser.ID, resultOf("id", Int64(7)))
        entity.bind(MacroUser.NAME, resultOf("nickname", "Tom"))
        @Assert(entity.id, 7)
        @Assert(entity.name, "Tom")
        @Assert((entity.value(MacroUser.NAME) as String).getOrThrow(), "Tom")
        match (entity.value(Column("unknown"))) {
            case _: Unit => ()
            case _ => @Assert(false, true)
        }
        var person = MacroPerson.newInstance()
        person.bind(MacroPerson.ID, resultOf("person_id", Int64(9)))
        @Assert(person.id, 9)
        // snake_case 列名也能完成绑定与读取
        person.bind(MacroPerson.FULL_NAME, resultOf("full_name", "Alice"))
        @Assert(person.fullName, "Alice")
        @Assert((person.value(MacroPerson.FULL_NAME) as String).getOrThrow(), "Alice")
    }

    @TestCase
    public func testMapper(): Unit {
        let row = MacroUserRow.newInstance()
        row.bind(Column("nickname"), resultOf("nickname", "Alice"))
        row.bind(Column("age"), resultOf("age", Int64(20)))
        row.bind(Column("unknown"), resultOf("unknown", "nobody"))
        @Assert(row.name, "Alice")
        @Assert(row.age, 20)
        @Assert(row.ignored, "")
    }

    @TestCase
    public func testNullableFieldAndNullBinding(): Unit {
        let columns = NullableUser.getColumns()
        @Assert(columns.size, 2)
        @Assert(columns[0].nullable, false)
        @Assert(columns[1].nullable, true)
        let entity = NullableUser.newInstance()
        entity.bind(NullableUser.NICKNAME, resultOf("nickname", "", isNull: true))
        @Assert(entity.nickname, "default")
        entity.bind(NullableUser.NICKNAME, resultOf("nickname", "Tom"))
        @Assert(entity.nickname, "Tom")
    }

    @TestCase
    public func testBindWithTypedField(): Unit {
        let entity = CounterUser.newInstance()
        entity.bind(CounterUser.COUNT, resultOf("count", Int32(5)))
        @Assert(entity.count, Int32(5))
        entity.bind(CounterUser.COUNT, resultOf("count", Int32(0), isNull: true))
        @Assert(entity.count, Int32(5))
    }

    @TestCase
    public func testBindWithOptionalTypedField(): Unit {
        let entity = OptionalUser.newInstance()
        entity.bind(OptionalUser.NICKNAME, resultOf("nickname", "Tom"))
        @Assert(entity.nickname, Some("Tom"))
        entity.bind(OptionalUser.SCORE, resultOf("score", Int64(9)))
        @Assert(entity.score, Some(Int64(9)))
        // 列为 NULL 时不覆盖已有值
        entity.bind(OptionalUser.SCORE, resultOf("score", Int64(0), isNull: true))
        @Assert(entity.score, Some(Int64(9)))
    }
}
