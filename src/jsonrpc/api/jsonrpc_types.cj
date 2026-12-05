/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.jsonrpc.api

import cjoy.json.*
import cjoy.json.macros.*

/**
 * JSON-RPC 消息的基类
 */
public abstract class BaseMessage <: ToString & JsonSerializable {
    /**
     * 将消息序列化为 JSON 字符串
     *
     * @return JSON 字符串
     */
    public func toString(): String {
        JsonTool.toJson(this)
    }
}

/**
 * JSON-RPC 基础消息类
 */
public abstract class JSONRPCMessage <: BaseMessage {}

/**
 * JSON-RPC 请求消息
 */
@Json
public class JSONRPCRequest <: JSONRPCMessage {
    /** JSON-RPC 协议版本（默认：2.0） */
    public var jsonrpc: String = JSONRPCConsts.JSON_RPC_VERSION
    /** 请求标识符 */
    public var id: Any = Option<Any>.None
    /** 请求方法名 */
    public var method: String = ""
    /** 请求参数（原始 JSON） */
    @JsonField[raw = true]
    public var params: Any = Option<Any>.None
}

/**
 * JSON-RPC 错误消息
 */
@Json
public class JSONRPCError <: BaseMessage {
    /** 错误代码 */
    public var code: Int = 0
    /** 错误消息 */
    public var message: ?String = None
    /** 错误的附加数据 */
    public var data: Any = Option<Any>.None
}

/**
 * JSON-RPC 响应消息
 */
@Json
public class JSONRPCResponse <: JSONRPCMessage {
    /** JSON-RPC 协议版本（默认：2.0） */
    public var jsonrpc: String = JSONRPCConsts.JSON_RPC_VERSION
    /** 对应的请求标识符 */
    public var id: Any = Option<Any>.None
    /** 请求结果（原始 JSON） */
    @JsonField[raw = true]
    public var result: Any = Option<Any>.None
    /** 错误信息（成功时为 None） */
    public var error: ?JSONRPCError = None
}

/**
 * JSON-RPC 通知消息（无响应的通知消息）
 */
@Json
public class JSONRPCNotification <: JSONRPCMessage {
    /** JSON-RPC 协议版本（默认：2.0） */
    public var jsonrpc: String = JSONRPCConsts.JSON_RPC_VERSION
    /** 通知方法名 */
    public var method: String = ""
    /** 通知参数（原始 JSON） */
    @JsonField[raw = true]
    public var params: Any = Option<Any>.None
}

/**
 * JSON-RPC 异常类，用于表示 JSON-RPC 错误
 */
public class JSONRPCException <: Exception {
    /** 关联的 JSON-RPC 错误对象 */
    public let error: JSONRPCError

    /**
     * 创建 JSON-RPC 异常
     *
     * @param error JSON-RPC 错误对象
     */
    public init(error: JSONRPCError) {
        super(error.message ?? "")
        this.error = error
    }
}

/**
 * JSON-RPC 协议常量集合
 */
public struct JSONRPCConsts {
    /** JSON-RPC 协议版本（2.0） */
    public static const JSON_RPC_VERSION: String = "2.0"

    /** 解析错误 */
    public static const ERR_PARSE_ERROR: Int = -32700
    /** 无效请求 */
    public static const ERR_INVALID_REQUEST: Int = -32600
    /** 方法未找到 */
    public static const ERR_METHOD_NOT_FOUND: Int = -32601
    /** 无效参数 */
    public static const ERR_INVALID_PARAMS: Int = -32602
    /** 服务器内部错误 */
    public static const ERR_INTERNAL_ERROR: Int = -32603
}
