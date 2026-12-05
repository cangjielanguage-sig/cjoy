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
import cjoy.utils.snakeCase

// 生成匹配分支，当 snake_case 名与原名不同时同时匹配两种写法
private func nameArms(name: String, body: Tokens): Tokens {
    let snake = snakeCase(name)
    if (snake == name) {
        quote(case $(name) => $body)
    } else {
        quote(
            case $(name) => $body
            case $(snake) => $body
        )
    }
}

/**
 * 取出字段类型中的实际值类型：?Type 与 Option<Type> 都展开为 Type。
 * getOrNull<T> 的 T 必须是数据库驱动认识的具体类型，不能直接传 Option。
 */
private func valueTypeOf(varType: TypeNode): Tokens {
    match (varType) {
        case x: PrefixType => valueTypeOf(x.baseType)
        case x: RefType =>
            if (x.identifier.value == "Option" && x.typeArguments.size > 0) {
                valueTypeOf(x.typeArguments[0])
            } else {
                varType.toTokens()
            }
        case _ => varType.toTokens()
    }
}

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
        quote(Column($(info.name()), select: $(info.select), primaryKey: $(info.primaryKey),
            nullable: $(info.nullable), idGenerator: $(info.idGen)))
    }

    /** 把变量名转换为 UPPER_SNAKE_CASE，用作静态列访问属性名。 */
    func columnId(): String {
        snakeCase(varId.value).toAsciiUpper()
    }

    /** 返回静态列访问属性名的标识符 Token。 */
    func staticIdToken(): Token {
        Token(TokenKind.IDENTIFIER, columnId())
    }

    /** 生成静态列快速访问属性，如 public static let ID: Column = Column("id", ...)。 */
    func staticColumnTokens(): Tokens {
        let id = staticIdToken()
        let col = columnTokens()
        quote(public static let $id: Column = $col)
    }

    /** 生成 value 方法中的匹配分支，兼容 snake_case 列名。 */
    func valueArm(): Tokens {
        nameArms(info.name(), quote($(varId)))
    }

    /** 生成 bind 方法中的匹配分支，按字段类型读取结果；列为 NULL 时跳过赋值以保留默认值。 */
    func bindArm(): Tokens {
        let valueType = valueTypeOf(varType)
        let body = quote(
            match (columnIndex(result, col)) {
                case Some(index) =>
                    match (result.getOrNull<$(valueType)>(index)) {
                        case Some(v) => $(varId) = v
                        case None => ()
                    }
                case None => ()
            }
        )
        nameArms(info.name(), body)
    }

    /** 生成 setId 方法中的匹配分支；可空字段按解包后的具体类型回填。 */
    func setIdArm(): Tokens {
        let valueType = valueTypeOf(varType)
        let body = quote($(varId) = (value as $(valueType)).getOrThrow())
        nameArms(info.name(), body)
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

/** 生成每个字段对应的静态列快速访问属性。 */
func staticColumns(fields: ArrayList<OrmFieldGen>): Tokens {
    let items = ArrayList<Tokens>()
    for (f in fields) {
        items.add(f.staticColumnTokens())
    }
    joinFieldTokens(items, TokenKind.NL)
}

/** 生成 getColumns/getPrimaryKeys 使用的列数组，元素直接引用静态列属性。 */
func columnIds(fields: ArrayList<OrmFieldGen>, primaryOnly!: Bool = false): Tokens {
    let items = ArrayList<Tokens>()
    for (f in fields) {
        if (!primaryOnly || f.info.primaryKey) {
            let id = f.staticIdToken()
            items.add(quote($id))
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

/** 生成 setId 方法的匹配分支列表。 */
func setIdArms(fields: ArrayList<OrmFieldGen>): Tokens {
    let items = ArrayList<Tokens>()
    for (f in fields) {
        items.add(f.setIdArm())
    }
    joinFieldTokens(items, TokenKind.NL)
}
