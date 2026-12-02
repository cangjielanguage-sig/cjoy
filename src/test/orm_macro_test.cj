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
import cjoy.orm.macros.*
import cjoy.orm.entity.*
import cjoy.orm.sql.SqlValue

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
        entity.bind(Column("id"), Int64(7))
        entity.bind(Column("nickname"), "Tom")
        @Assert(entity.id, 7)
        @Assert(entity.name, "Tom")
        match (entity.value(Column("nickname"))) {
            case SqlValue.Value(v) => @Assert((v as String).getOrThrow(), "Tom")
            case SqlValue.Null => @Assert(false, true)
        }
        match (entity.value(Column("unknown"))) {
            case SqlValue.Null => ()
            case _ => @Assert(false, true)
        }
        var person = MacroPerson.newInstance()
        person.bind(Column("person_id"), Int64(9))
        @Assert(person.id, 9)
    }

    @TestCase
    public func testMapper(): Unit {
        let row = MacroUserRow.newInstance()
        row.bind(Column("nickname"), "Alice")
        row.bind(Column("age"), Int64(20))
        row.bind(Column("unknown"), "nobody")
        @Assert(row.name, "Alice")
        @Assert(row.age, 20)
        @Assert(row.ignored, "")
    }
}
