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
import cjoy.utils.ast.*

/**
 * 将字面量令牌转换为构造 JsonSerializable 对象表达式的 TokenVisitor。
 */
class JsonTokenVisitor <: TokenVisitor<Tokens> {
    /**
     * 数组开始，生成 ArrayList 构造表达式的起始令牌
     *
     * @return 数组构造表达式起始令牌
     */
    public func onArrayBegin(): Tokens {
        let t = quote(ArrayList<JsonSerializable>)
        Tokens().append(t).append(Token(TokenKind.LPAREN)).append(Token(TokenKind.LSQUARE))
    }

    /**
     * 向数组构造表达式追加一个元素
     *
     * @param list 数组构造表达式令牌
     * @param value 元素表达式令牌
     */
    public func onArrayItem(list: Tokens, value: Tokens): Unit {
        if (list.size > 1 && list[list.size - 1].kind != TokenKind.LSQUARE) {
            list.append(Token(TokenKind.COMMA))
        }
        list.append(value)
    }

    /**
     * 数组结束，补全构造表达式的闭合令牌
     *
     * @param list 数组构造表达式令牌
     */
    public func onArrayEnd(list: Tokens): Unit {
        list.append(Token(TokenKind.RSQUARE)).append(Token(TokenKind.RPAREN))
    }

    /**
     * 对象开始，生成 HashMap 构造表达式的起始令牌
     *
     * @return 对象构造表达式起始令牌
     */
    public func onObjBegin(): Tokens {
        let t = quote(HashMap<String, JsonSerializable>)
        Tokens().append(t).append(Token(TokenKind.LPAREN)).append(Token(TokenKind.LSQUARE))
    }

    /**
     * 向对象构造表达式追加一个键值对
     *
     * @param map 对象构造表达式令牌
     * @param key 键名
     * @param value 值表达式令牌
     */
    public func onObjItem(map: Tokens, key: String, value: Tokens): Unit {
        if (map.size > 1 && map[map.size - 1].kind != TokenKind.LSQUARE) {
            map.append(Token(TokenKind.COMMA))
        }
        map.append(Token(TokenKind.LPAREN))
        map.append(Token(TokenKind.STRING_LITERAL, key)).append(Token(TokenKind.COMMA)).append(value)
        map.append(Token(TokenKind.RPAREN))
    }

    /**
     * 对象结束，补全构造表达式的闭合令牌
     *
     * @param map 对象构造表达式令牌
     */
    public func onObjEnd(map: Tokens): Unit {
        map.append(Token(TokenKind.RSQUARE)).append(Token(TokenKind.RPAREN))
    }

    /**
     * 生成字面量值的表达式令牌
     *
     * @param value 字面量令牌
     * @return 值表达式令牌
     */
    public func onValue(value: Token): Tokens {
        Tokens().append(value)
    }
}

/**
 * 将字面量令牌解析为构造 JsonSerializable 对象的表达式令牌
 *
 * @param input 字面量令牌
 * @return 构造表达式令牌
 */
func parseTojson(input: Tokens): Tokens {
    let visitor = JsonTokenVisitor()
    let parser = TokenParser(visitor, input)
    let res = parser.parse()
    res
}
