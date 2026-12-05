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

import std.ast.Tokens

/**
 * 注册一个定时任务
 *
 * @attribute name 任务名称，默认使用函数名
 * @attribute cron Cron 表达式
 * @param attr 宏属性令牌
 * @param input 函数声明令牌
 * @return 原函数声明及任务注册令牌
 */
public macro Scheduled(attr: Tokens, input: Tokens): Tokens {
    input + parseFunc("Scheduled", attr, input)
}
