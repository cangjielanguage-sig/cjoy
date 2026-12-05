/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

macro package cjoy.json.macros

import std.ast.*

/**
 * Json 宏用于注解类或结构体，使其对象可以被序列化和反序列化。
 *
 * @param input 类或结构体声明令牌
 * @return 添加了序列化、反序列化和 schema 方法的声明令牌
 */
public macro Json(input: Tokens): Tokens {
    JsonClassInfo.parse(None, input)
}

/**
 * Json 宏用于注解类或结构体，使其对象可以被序列化和反序列化。
 *
 * @attribute description: 类或结构体的描述
 * @param attr 宏属性令牌
 * @param input 类或结构体声明令牌
 * @return 添加了序列化、反序列化和 schema 方法的声明令牌
 */
public macro Json(attr: Tokens, input: Tokens): Tokens {
    JsonClassInfo.parse(attr, input)
}

/**
 * JsonField 宏用于注解类或结构体的字段。
 *
 * @attribute name: JSON 键的新名称
 * @attribute omitempty: 值为 true/false，是否忽略空字符串或 Option.None
 * @attribute ignore: 值为 true/false，是否忽略该字段
 * @attribute timeformat: 日期时间字段的格式
 * @attribute raw: 值为 true/false，反序列化为原始字节数组
 * @attribute description: 字段的描述
 * @attribute required: 值为 true/false，JSON schema 中是否必需
 * @attribute schema: 字段的完整 schema
 * @param attr 宏属性令牌
 * @param input 字段声明令牌
 * @return 原字段声明令牌
 */
public macro JsonField(attr: Tokens, input: Tokens): Tokens {
    JsonFieldInfo.parse(attr, input)
    input
}

/**
 * 将字面量转换为 JsonSerializable 对象，然后可以使用 JsonTool.toJson(obj) 将其序列化为 JSON 字符串。
 *
 * @param input 字面量令牌
 * @return 构造 JsonSerializable 对象的表达式令牌
 */
public macro ToJson(input: Tokens): Tokens {
    parseTojson(input)
}