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
import cjoy.utils.ast.ClassGenentor

// 生成 ResultMapper 的 bind 方法；结构体需要 mut 修饰
private func mapperBindFunc(binds: Tokens, isClass: Bool): Tokens {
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

/** @Mapper 宏的展开入口，生成 ResultMapper 接口实现。 */
func parseMapper(input: Tokens): Tokens {
    let (decl, pos) = parseDeclFragment(input)
    let classGen = ClassGenentor("Mapper", decl)
    let fields = ormFields(classGen.variables)
    let binds = bindArms(fields)
    let bind = mapperBindFunc(binds, classGen.isClass)
    let funcs = quote(
        public static func newInstance(): $(decl.identifier) { $(decl.identifier)() }
        $bind
    )
    let supper = quote(ResultMapper<$(decl.identifier)>)
    let tokens = classGen.genTokens(supper, funcs)
    OrmFieldCache.clear()
    tokens + Token(TokenKind.NL) + input[pos..]
}
