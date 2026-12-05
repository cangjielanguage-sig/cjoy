/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

macro package cjoy.schedule.macros

import std.ast.*
import cjoy.utils.{MapToString, MapListGetFunc}
import cjoy.utils.ast.parserAttrs

/**
 * @Scheduled 宏的函数信息，负责解析属性并生成任务注册令牌或上下文消息令牌。
 */
class FuncInfo {
    // 宏名称，用于错误信息
    let macroName: String

    // 定时任务函数声明
    let decl: FuncDecl

    // 任务名称，为空时使用函数名
    var name: String = ""
    // Cron 表达式
    var cron: String = ""

    /**
     * 创建函数信息
     *
     * @param macroName 宏名称
     * @param decl 定时任务函数声明
     */
    init(macroName: String, decl: FuncDecl) {
        this.macroName = macroName
        this.decl = decl
    }

    /**
     * 解析宏属性并更新任务名称和 Cron 表达式
     *
     * @param attr 宏属性令牌
     */
    func parseAttr(attr: Tokens): Unit {
        let map: MapToString = parserAttrs(attr, validKeys: ["name", "cron"], macroName: macroName)
        this.name = map.getString("name") ?? ""
        this.cron = map.getString("cron") ?? ""
    }

    /**
     * 获取任务名称，未配置时使用函数名
     *
     * @return 任务名称
     */
    func getName(): String {
        if (name.isEmpty()) {
            return decl.identifier.value
        }
        name
    }

    /**
     * 生成向全局定时任务表注册任务的令牌
     *
     * @return 注册语句令牌
     */
    func genTokens(): Tokens {
        quote(
            let _: Unit = Crontab.INSTANCE.addJobIfAbsent($(getName()), $cron, $(decl.identifier))
        )
    }

    /**
     * 将任务信息写入宏上下文，供 Controller/Component 收集
     *
     * @return 空令牌
     */
    func sendMessage(): Tokens {
        setItem("schedule.name", getName())
        setItem("schedule.cron", cron)
        setItem("schedule.funcName", decl.identifier.toTokens())
        Tokens()
    }
}

/**
 * 解析 @Scheduled 宏，生成任务注册令牌或上下文消息令牌
 *
 * @param macroName 宏名称，用于错误信息
 * @param attr 宏属性令牌
 * @param input 宏输入令牌，应为函数声明
 * @return 任务注册令牌；在 Controller/Component 内部时返回设置上下文消息的令牌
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
