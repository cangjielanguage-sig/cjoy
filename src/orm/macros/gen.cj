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
import cjoy.utils.ast.joinTokens

/** 由成员变量与映射信息生成相关代码片段。 */
class OrmFieldGen {
    public let info: OrmFieldInfo
    private let varId: Token
    private let varType: TypeNode

    init(vd: VarDecl, info: OrmFieldInfo) {
        this.varId = vd.identifier
        this.varType = vd.declType
        this.info = info
    }

    /** 生成列定义，如 Column("nickname", select: true, primaryKey: false)。 */
    func columnTokens(): Tokens {
        quote(Column($(info.name()), select: $(info.select), primaryKey: $(info.primaryKey)))
    }

    /** 生成 value 方法中的匹配分支。 */
    func valueArm(): Tokens {
        quote(case $(info.name()) => SqlValue.Value($(varId)))
    }

    /** 生成 bind 方法中的匹配分支。 */
    func bindArm(): Tokens {
        quote(case $(info.name()) => $(varId) = (value as $(varType)).getOrThrow())
    }
}

// 收集参与表映射的字段，exist = false 的字段被忽略
func ormFields(vars: ArrayList<VarDecl>): ArrayList<OrmFieldGen> {
    let result = ArrayList<OrmFieldGen>()
    for (vd in vars) {
        let info = OrmFieldCache.getOrCreate(vd)
        if (info.exist) {
            result.add(OrmFieldGen(vd, info))
        }
    }
    result
}

// 把每个字段生成的片段用分隔符连接起来
private func joinFieldTokens(items: ArrayList<Tokens>, separator: TokenKind): Tokens {
    joinTokens(items, Token(separator))
}

/** 生成 getColumns/getPrimaryKeys 使用的列数组。 */
func columnArray(fields: ArrayList<OrmFieldGen>, primaryOnly!: Bool = false): Tokens {
    let items = ArrayList<Tokens>()
    for (f in fields) {
        if (!primaryOnly || f.info.primaryKey) {
            items.add(f.columnTokens())
        }
    }
    quote([$(joinFieldTokens(items, TokenKind.COMMA))])
}

/** 生成 value 方法的匹配分支列表。 */
func valueArms(fields: ArrayList<OrmFieldGen>): Tokens {
    let items = ArrayList<Tokens>()
    for (f in fields) {
        items.add(f.valueArm())
    }
    joinFieldTokens(items, TokenKind.NL)
}

/** 生成 bind 方法的匹配分支列表。 */
func bindArms(fields: ArrayList<OrmFieldGen>): Tokens {
    let items = ArrayList<Tokens>()
    for (f in fields) {
        items.add(f.bindArm())
    }
    joinFieldTokens(items, TokenKind.NL)
}
