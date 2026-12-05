/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

macro package cjoy.ioc.macros

import std.ast.*
import cjoy.utils.{MapToString, MapListGetFunc}
import cjoy.utils.ast.parserAttrs

/**
 * 解析 @Autowired 宏参数，记录依赖的 Bean 名称到宏上下文
 *
 * @param attr 宏属性令牌，可为空
 * @param input 宏输入令牌，应为构造函数参数
 */
func parseAutowired(attr: ?Tokens, input: Tokens): Unit {
    if (!insideParentContext("Controller") && !insideParentContext("Component")) {
        diagReport(DiagReportLevel.ERROR, input, "@Autowired macro must be wrappered by @Controller or @Component", "")
        return
    }
    try {
        let funcParam = FuncParam(input)
        let paramName = funcParam.identifier
        if (attr.isSome()) {
            let map: MapToString = parserAttrs(attr.getOrThrow(), validKeys: ["name"], macroName: "Autowired")
            setItem(paramName.value + ".name", map.getString("name") ?? "")
        }
    } catch (ex: Exception) {
        diagReport(DiagReportLevel.ERROR, input, "@Autowired macro only using for init function parameter", "")
    }
}
