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
import std.collection.HashMap
import cjoy.utils.ast.parserAttrs
import cjoy.utils.{MapToString, MapListGetFunc}

/** 单个字段的 ORM 映射信息，由字段宏填充、类宏消费。 */
class OrmFieldInfo {
    let originName: String
    var columnName: String = ""
    var exist: Bool = true
    var select: Bool = true
    var nullable: Bool = false
    var primaryKey: Bool = false
    var idGen: String = ""

    init(name: String) {
        this.originName = name
    }

    /** 返回映射到数据库的列名，未指定时使用字段名。 */
    func name(): String {
        if (columnName != "") {
            return columnName
        }
        originName
    }

    /** 解析 TableField 宏属性。 */
    func parseTableField(attr: Tokens): Unit {
        let map: MapToString = parserAttrs(attr,
            validKeys: ["name", "exist", "select", "nullable"], macroName: "TableField")
        let n = map.getString("name") ?? ""
        if (n != "") {
            this.columnName = n
        }
        this.exist = boolAttr(map, "exist", true)
        this.select = boolAttr(map, "select", true)
        this.nullable = boolAttr(map, "nullable", false)
    }

    /** 解析 PrimaryKey 宏属性，并把字段标记为主键。 */
    func parsePrimaryKey(attr: ?Tokens): Unit {
        this.primaryKey = true
        if (let Some(tokens) <- attr) {
            let map: MapToString = parserAttrs(tokens, validKeys: ["name", "idgen"], macroName: "PrimaryKey")
            let n = map.getString("name") ?? ""
            if (n != "" && this.columnName == "") {
                this.columnName = n
            }
            this.idGen = map.getString("idgen") ?? ""
        }
    }
}

// 同时支持 exist = false 与 exist = "false" 两种写法
private func boolAttr(map: MapToString, key: String, def: Bool): Bool {
    if (let Some(b) <- map.getBool(key)) {
        return b
    }
    if (let Some(s) <- map.getString(key)) {
        if (s == "true") {
            return true
        }
        if (s == "false") {
            return false
        }
    }
    def
}

/** 字段映射信息缓存，类宏展开结束后清空。 */
class OrmFieldCache {
    static let INFOS: HashMap<String, OrmFieldInfo> = HashMap()

    // 以字段声明的源码位置作为 key，避免不同类中同名字段互相覆盖
    private static func cacheKey(vd: VarDecl): String {
        let pos = vd.identifier.pos
        if (pos.isEmpty()) {
            vd.identifier.value
        } else {
            "${pos.fileID}:${pos.line}:${pos.column}:${vd.identifier.value}"
        }
    }

    public static func clear(): Unit {
        INFOS.clear()
    }

    public static func add(vd: VarDecl, info: OrmFieldInfo): Unit {
        INFOS.add(cacheKey(vd), info)
    }

    public static func getOrCreate(vd: VarDecl): OrmFieldInfo {
        INFOS.get(cacheKey(vd)) ?? OrmFieldInfo(vd.identifier.value)
    }
}

// 校验注解目标是成员变量，并返回该变量
private func fieldDecl(input: Tokens): ?VarDecl {
    let decl: Decl = parseDecl(input)
    match (decl) {
        case vd: VarDecl => Some(vd)
        case _ =>
            diagReport(DiagReportLevel.ERROR, input,
                "ORM field macro only using for the var field of struct or class", "")
            None
    }
}

/** TableField 宏的解析入口。 */
func parseTableField(attr: Tokens, input: Tokens): Unit {
    if (let Some(vd) <- fieldDecl(input)) {
        let info = OrmFieldCache.getOrCreate(vd)
        info.parseTableField(attr)
        OrmFieldCache.add(vd, info)
    }
}

/** PrimaryKey 宏的解析入口。 */
func parsePrimaryKey(attr: ?Tokens, input: Tokens): Unit {
    if (let Some(vd) <- fieldDecl(input)) {
        let info = OrmFieldCache.getOrCreate(vd)
        info.parsePrimaryKey(attr)
        OrmFieldCache.add(vd, info)
    }
}
