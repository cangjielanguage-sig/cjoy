/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

macro package cjoy.eventbus.macros

import std.ast.*
import cjoy.utils.ast.parserAttrs
import cjoy.utils.{MapToString, MapListGetFunc}

private class FuncInfo {
    let macroName: String

    let decl: FuncDecl

    var name: String = ""
    var pattern: String = ""
    var priority: Int = 0

    /**
     * 创建函数订阅信息。
     *
     * @param macroName 使用此解析器的宏名称
     * @param decl 订阅者函数声明
     */
    init(macroName: String, decl: FuncDecl) {
        this.macroName = macroName
        this.decl = decl
    }

    func parseAttr(attr: Tokens): Unit {
        let map: MapToString = parserAttrs(attr, validKeys: ["name", "pattern", "priority"], macroName: macroName)
        this.name = map.getString("name") ?? ""
        this.pattern = map.getString("pattern") ?? ""
        this.priority = map.getInt("priority") ?? 0
    }

    func getName(): String {
        if (name.isEmpty()) {
            return decl.identifier.value
        }
        name
    }

    func genTokens(): Tokens {
        quote(
            let _: Unit = LocalEventBus.INSTANCE.onEvent($pattern, $(getName()), $(decl.identifier), $priority)
        )
    }

    func sendMessage(): Tokens {
        setItem("eventbus.name", getName())
        setItem("eventbus.pattern", pattern)
        setItem("eventbus.priority", priority)
        setItem("eventbus.funcName", decl.identifier.toTokens())
        Tokens()
    }
}

/**
 * 解析订阅者函数声明并生成注册令牌或上下文消息令牌
 *
 * @param macroName 宏名称，用于错误信息
 * @param attr 宏属性令牌
 * @param input 宏输入令牌，应为函数声明
 * @return 注册订阅者的令牌；在 Controller/Component 内部时返回设置上下文消息的令牌
 */
func parseFunc(macroName: String, attr: Tokens, input: Tokens): Tokens {
    let decl = parseDecl(input)
    if (!(decl is FuncDecl)) {
        diagReport(DiagReportLevel.ERROR, input, "@${macroName} macro only using for func", "")
        return Tokens()
    }

    let funcInfo = FuncInfo(macroName, (decl as FuncDecl).getOrThrow())
    funcInfo.parseAttr(attr)
    let tokens = if (insideParentContext("Controller") || insideParentContext("Component")) {
        funcInfo.sendMessage()
    } else {
        funcInfo.genTokens()
    }
    tokens
}
