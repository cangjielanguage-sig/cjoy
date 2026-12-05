/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

macro package cjoy.validation.macros

import std.ast.*

func parseNestedValid(input: Tokens): Unit {
    let errMsg = "@NestedValid macro only using for the func parameter or the var field of struct or class"
    try {
        let varDecl: Decl = parseDecl(input)
        assertParentContext("Valid")
        match (varDecl) {
            case vd: VarDecl =>
                // 携带声明类型，避免把字段名误当成类型来判断是否为 Any
                let typeName = vd.declType.toTokens().toString()
                FieldInfoCache.setNestedValid(vd.identifier, false, typeName: typeName)
            case _ => diagReport(DiagReportLevel.ERROR, input, errMsg, "")
        }
    } catch (_: Exception) {
        try {
            let funcParam = FuncParam(input)
            assertParentContext("Validated")
            FieldInfoCache.setNestedValid(funcParam.identifier, true)
        } catch (ex: Exception) {
            ex.printStackTrace()
            diagReport(DiagReportLevel.ERROR, input, errMsg, "")
        }
    }
}
