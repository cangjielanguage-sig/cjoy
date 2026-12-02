/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

macro package cjoy.orm.macros

import std.ast.*
import std.collection.ArrayList
import cjoy.utils.ast.{ClassGenentor, parserAttrs}
import cjoy.utils.{MapToString, MapListGetFunc}

/** @Table 注解类的元信息。 */
class TableClassInfo {
    let classId: Token
    let tableName: String
    let schema: String
    let fields: ArrayList<OrmFieldGen>
    let isClass: Bool

    init(attr: ?Tokens, classId: Token, vars: ArrayList<VarDecl>, isClass: Bool) {
        this.classId = classId
        this.isClass = isClass
        var name = classId.value.toAsciiLower()
        var sc = ""
        if (let Some(tokens) <- attr) {
            let map: MapToString = parserAttrs(tokens, validKeys: ["name", "schema"], macroName: "Table")
            let n = map.getString("name") ?? ""
            if (n != "") {
                name = n
            }
            sc = map.getString("schema") ?? ""
        }
        this.tableName = name
        this.schema = sc
        this.fields = ormFields(vars)
    }

    /** 生成 value 方法。 */
    func valueFunc(): Tokens {
        let vals = valueArms(fields)
        quote(
            public func value(column: Column): SqlValue {
                match (column.name) {
                    $vals
                    case _ => SqlValue.Null
                }
            }
        )
    }

    /** 生成 bind 方法；结构体需要 mut 修饰以允许修改字段。 */
    func bindFunc(): Tokens {
        let binds = bindArms(fields)
        if (isClass) {
            quote(
                public func bind(col: Column, result: QueryResult): Unit {
                    match (col.name) {
                        $binds
                        case _ => ()
                    }
                }
            )
        } else {
            quote(
                public mut func bind(col: Column, result: QueryResult): Unit {
                    match (col.name) {
                        $binds
                        case _ => ()
                    }
                }
            )
        }
    }

    /** 生成 setId 方法；结构体需要 mut 修饰以允许修改字段。 */
    func setIdFunc(): Tokens {
        let arms = setIdArms(fields)
        if (isClass) {
            quote(
                public func setId(column: Column, value: Any): Unit {
                    match (column.name) {
                        $arms
                        case _ => ()
                    }
                }
            )
        } else {
            quote(
                public mut func setId(column: Column, value: Any): Unit {
                    match (column.name) {
                        $arms
                        case _ => ()
                    }
                }
            )
        }
    }

    /** 生成 TableEntity 接口所需的全部方法与静态列访问属性。 */
    func genFuncs(): Tokens {
        let cols = columnIds(fields)
        let keys = columnIds(fields, primaryOnly: true)
        let staticCols = staticColumns(fields)
        let value = valueFunc()
        let bind = bindFunc()
        let setId = setIdFunc()
        quote(
            $staticCols
            public static func getTableName(): String { $(tableName) }
            public static func getSchema(): String { $(schema) }
            public static func getPrimaryKeys(): Array<Column> { $keys }
            public static func getColumns(): Array<Column> { $cols }
            public static func newInstance(): $(classId) { $(classId)() }
            $value
            $bind
            $setId
        )
    }
}

/** @Table 宏的展开入口。 */
func parseTable(attr: ?Tokens, input: Tokens): Tokens {
    let (decl, pos) = parseDeclFragment(input)
    let classGen = ClassGenentor("Table", decl)
    let info = TableClassInfo(attr, decl.identifier, classGen.variables, classGen.isClass)
    let supper = quote(TableEntity<$(decl.identifier)>)
    let tokens = classGen.genTokens(supper, info.genFuncs())
    OrmFieldCache.clear()
    tokens + Token(TokenKind.NL) + input[pos..]
}
