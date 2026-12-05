/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.utils.ast

import std.ast.*
import std.collection.{ArrayList, HashMap}
import std.convert.Parsable
import cjoy.utils.{ListToString, MapToString}

/**
 * 用于将令牌解析为结构化值的访问者模式接口
 *
 * @param T 从每个访问者方法返回的值的类型
 */
protected interface TokenVisitor<T> {
    /**
     * 数组解析开始时调用
     *
     * @return 数组值的容器
     */
    func onArrayBegin(): T

    /**
     * 为每个数组项调用
     *
     * @param list 数组容器
     * @param value 项值
     */
    func onArrayItem(list: T, value: T): Unit

    /**
     * 数组解析结束时调用
     *
     * @param list 数组容器
     */
    func onArrayEnd(list: T): Unit

    /**
     * 对象解析开始时调用
     *
     * @return 对象键值对的容器
     */
    func onObjBegin(): T

    /**
     * 为每个对象键值对调用
     *
     * @param map 对象容器
     * @param key 键
     * @param value 值
     */
    func onObjItem(map: T, key: String, value: T): Unit

    /**
     * 对象解析结束时调用
     *
     * @param map 对象容器
     */
    func onObjEnd(map: T): Unit

    /**
     * 为每个原子值调用
     *
     * @param value 值令牌
     * @return 转换后的值
     */
    func onValue(value: Token): T
}

/**
 * 将令牌转换为 ToString 值的默认访问者实现
 */
protected class TokenStrValueVisitor <: TokenVisitor<ToString> {
    public func onArrayBegin(): ToString {
        ListToString()
    }

    public func onArrayItem(list: ToString, value: ToString): Unit {
        let l: ListToString = (list as ListToString).getOrThrow()
        l.add(value)
    }

    public func onArrayEnd(_: ToString): Unit {
    }

    public func onObjBegin(): ToString {
        MapToString()
    }

    public func onObjItem(map: ToString, key: String, value: ToString): Unit {
        let m: MapToString = (map as MapToString).getOrThrow()
        if (m.contains(key)) {
            throw Exception("duplicated key in map, key: ${key}")
        }
        m.add(key, value)
    }

    public func onObjEnd(_: ToString): Unit {
    }

    public func onValue(value: Token): ToString {
        match (value.kind) {
            case IDENTIFIER | STRING_LITERAL | MULTILINE_STRING | MULTILINE_RAW_STRING => value.value
            case INTEGER_LITERAL => Int64.parse(value.value)
            case FLOAT_LITERAL => Float64.parse(value.value)
            case BOOL_LITERAL => Bool.parse(value.value)
            // MUL 作为通配符用于 @PathParam[name = *] 等，保持空串标记语义
            case MUL => ""
            case _ => throw Exception("invalid macro attribute value token: ${value.value}")
        }
    }
}

/**
 * 使用访问者模式构建值的通用令牌解析器
 *
 * @param T 解析结果类型
 */
protected open class TokenParser<T> {
    let _tokens: Tokens
    let _visitor: TokenVisitor<T>

    protected var _pos: Int64
    protected var _currToken: Token
    protected var _depth = 0

    /**
     * 创建新的令牌解析器
     *
     * @param visitor 用于构建解析值的访问者
     * @param tokens 要解析的令牌
     * @param pos 令牌中的起始位置，默认为 0
     */
    public init(visitor: TokenVisitor<T>, tokens: Tokens, pos!: Int64 = 0) {
        _visitor = visitor
        _tokens = tokens
        _pos = pos
        _currToken = if (tokens.size == 0) {
            Token(TokenKind.ILLEGAL)
        } else {
            tokens[pos]
        }
    }

    /**
     * 断言当前令牌为指定类型
     *
     * @param kind 期望的令牌类型
     * @throws Exception 如果当前令牌类型不匹配
     */
    func assertToken(kind: TokenKind) {
        if (_currToken.kind != kind) {
            _currToken.dump()
            throw Exception(
                "fail to assertToken the current token kind. expecting: ${kind}, real: ${_currToken.kind}, pos: ${_pos}"
            )
        }
    }

    /**
     * 移动到下一个令牌，可选跳过换行令牌
     *
     * @param skipNL 为 true 时跳过换行令牌，默认为 true
     */
    func next(skipNL!: Bool = true) {
        do {
            _pos += 1
        } while (_pos < _tokens.size && skipNL && _tokens[_pos].kind == TokenKind.NL)

        _currToken = if (_pos < _tokens.size) {
            _tokens[_pos]
        } else {
            Token(TokenKind.ILLEGAL)
        }
    }

    /**
     * 断言当前令牌类型并移动到下一个令牌
     *
     * @param kind 要跳过的令牌类型
     */
    func skip(kind: TokenKind) {
        assertToken(kind)
        next()
    }

    /**
     * 跳过所有换行令牌
     */
    func skipNLs() {
        while (_pos < _tokens.size && _currToken.kind == TokenKind.NL) {
            _pos += 1
            _currToken = if (_pos < _tokens.size) {
                _tokens[_pos]
            } else {
                Token(TokenKind.ILLEGAL)
            }
        }
    }

    /**
     * 解析当前令牌为结构化值
     *
     * @param parseValue 为 true 时按原子值解析，默认为 false
     * @return 解析结果
     */
    public func parse(parseValue!: Bool = false): T {
        skipNLs()
        if (!parseValue && _currToken.kind == TokenKind.IDENTIFIER) {
            return parseAttr()
        } else if (_currToken.kind == TokenKind.LSQUARE) {
            return parseArray()
        } else if (_currToken.kind == TokenKind.LCURL) {
            return parseMap()
        } else if (parseValue && isValueToken()) {
            return _visitor.onValue(_currToken)
        }
        _currToken.dump()
        throw Exception("unknown token ${_currToken.value} in parsing")
    }

    /**
     * 检查当前令牌是否为值令牌
     *
     * @return 当前令牌是标识符、字面量等值时返回 true
     */
    func isValueToken() {
        match (_currToken.kind) {
            case TokenKind.IDENTIFIER | TokenKind.INTEGER_LITERAL | TokenKind.FLOAT_LITERAL | TokenKind.STRING_LITERAL
                | TokenKind.MULTILINE_STRING | TokenKind.MULTILINE_RAW_STRING | TokenKind.BOOL_LITERAL | TokenKind.MUL => true
            case _ => false
        }
    }

    /**
     * 检查并跳过赋值或冒号令牌
     *
     * @throws Exception 如果当前令牌既不是 ASSIGN 也不是 COLON
     */
    func checkMidToken() {
        if (_currToken.kind == TokenKind.ASSIGN || _currToken.kind == TokenKind.COLON) {
            next() // '=' or ':'
        } else {
            _currToken.dump()
            throw Exception("fail to parse, expecting: '=' or ':', real: ${_currToken.value}")
        }
    }

    /**
     * 解析键值对属性（name = value 形式）
     *
     * @return 解析得到的属性映射
     */
    func parseAttr(): T {
        let map = _visitor.onObjBegin()
        while (_pos < _tokens.size) {
            match (_currToken.kind) {
                case TokenKind.IDENTIFIER =>
                    let key = _currToken.value
                    next()

                    checkMidToken()

                    let value = parse(parseValue: true)
                    _visitor.onObjItem(map, key, value)
                    next()
                case TokenKind.COMMA => next() // ','
                case TokenKind.ILLEGAL => break
                case _ =>
                    _currToken.dump()
                    throw Exception("unknown token ${_currToken.value} in parsing")
            }
        }
        _visitor.onObjEnd(map)
        map
    }

    /**
     * 解析数组令牌 [item1, item2, ...]
     *
     * @return 解析得到的数组值
     */
    func parseArray(): T {
        skip(TokenKind.LSQUARE)
        _depth += 1
        let depth = _depth

        let arr = _visitor.onArrayBegin()
        while (_pos < _tokens.size) {
            match (_currToken.kind) {
                case TokenKind.COMMA => next() // ','
                case TokenKind.RSQUARE =>
                    if (_depth == depth) {
                        break
                    }
                case _ =>
                    let value = parse(parseValue: true)
                    _visitor.onArrayItem(arr, value)
                    next()
            }
        }
        _depth -= 1
        assertToken(TokenKind.RSQUARE)
        _visitor.onArrayEnd(arr)
        arr
    }

    /**
     * 解析映射令牌 {key: value, ...}
     *
     * @return 解析得到的映射值
     */
    func parseMap(): T {
        skip(TokenKind.LCURL)
        _depth += 1
        let depth = _depth

        let map = _visitor.onObjBegin()
        while (_pos < _tokens.size) {
            match (_currToken.kind) {
                case TokenKind.IDENTIFIER | TokenKind.STRING_LITERAL =>
                    let key = _currToken.value
                    next()

                    checkMidToken()

                    let value = parse(parseValue: true)
                    _visitor.onObjItem(map, key, value)
                    next()
                case TokenKind.COMMA => next() // ','
                case TokenKind.RCURL =>
                    if (_depth == depth) {
                        break
                    }
                case _ =>
                    _currToken.dump()
                    throw Exception("unknown token ${_currToken.value} in parsing")
            }
        }

        _depth -= 1
        assertToken(TokenKind.RCURL)
        _visitor.onObjEnd(map)
        map
    }
}
