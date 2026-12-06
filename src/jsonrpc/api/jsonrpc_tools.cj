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

import std.io.ByteBuffer
import stdx.encoding.json.stream.{JsonDeserializable, JsonSerializable, JsonReader, JsonWriter, JsonToken}
import cjoy.log.macros.*

@JoyCreateLogger("cjoy.jsonrpc.api")

/**
 * JSON-RPC 消息的序列化与反序列化工具类
 */
public class JSONRPCTool {
    /**
     * 将 JSON 对象序列化为字节缓冲区
     *
     * @param obj 可序列化为 JSON 的对象
     * @return 字节缓冲区
     */
    public static func serialize(obj: JsonSerializable): ByteBuffer {
        let buffer = ByteBuffer()
        let writer = JsonWriter(buffer)
        writer.writeValue(obj)
        writer.flush()
        buffer
    }

    /**
     * 将参数反序列化为 T 类型对象
     *
     * @param params 参数数据
     * @return T 类型的对象
     */
    public static func deserializeParams<T>(params: Any): T where T <: JsonDeserializable<T> {
        let data = (params as Array<Byte>) ?? Array<Byte>()
        let buffer = ByteBuffer()
        buffer.write(data)
        T.fromJson(JsonReader(buffer))
    }

    /**
     * 将字节数组反序列化为 JSON-RPC 消息
     *
     * @param content JSON-RPC 消息字节
     * @return JSON-RPC 消息
     */
    public static func deserialize(content: Array<Byte>): JSONRPCMessage {
        let buffer = ByteBuffer()
        buffer.write(content)
        deserialize(buffer)
    }

    /**
     * 将字节缓冲区反序列化为 JSON-RPC 消息
     *
     * @param buffer 字节缓冲区
     * @return JSON-RPC 消息
     * @throws JSONRPCException 如果消息无效
     */
    public static func deserialize(buffer: ByteBuffer): JSONRPCMessage {
        let reader = JsonReader(buffer)
        @JoyLogDebug("[JSONRPC] deserializing json: ${String.fromUtf8(buffer.bytes())}")

        var id: ?JsonSerializable = None
        var method: String = ""
        var params: Any = Option<Any>.None
        var result: Any = Option<Any>.None
        var error: ?JSONRPCError = None

        while (let Some(v) <- reader.peek()) {
            match (v) {
                case BeginObject =>
                    reader.startObject()
                    while (reader.peek() != EndObject) {
                        let name = reader.readName()
                        match (name) {
                            case "jsonrpc" => checkVersion(reader)
                            case "id" => id = readId(reader)
                            case "method" => method = reader.readValue<String>()
                            case "params" => params = reader.readValueBytes()
                            case "result" => result = reader.readValueBytes()
                            case "error" => error = reader.readValue<Option<JSONRPCError>>()
                            case _ => reader.skip()
                        }
                    }
                    reader.endObject()
                    break
                case _ => throw JSONRPCException(
                    JSONRPCError(code: JSONRPCConsts.ERR_PARSE_ERROR, message: "not start json object"))
            }
        }

        // JSON-RPC 2.0：result 与 error 不得同时出现，且不得与 method 同时出现
        let hasResult = result is Array<Byte>
        if (hasResult && error.isSome() || method != "" && (hasResult || error.isSome())) {
            throw JSONRPCException(JSONRPCError(
                code: JSONRPCConsts.ERR_INVALID_REQUEST, message: "result and error must not both exist"))
        }

        if (id.isSome() && method != "") {
            return JSONRPCRequest(id: id.getOrThrow(), method: method, params: params)
        } else if (id.isSome() && (hasResult || error.isSome())) {
            return JSONRPCResponse(id: id.getOrThrow(), result: result, error: error)
        } else if (id.isNone() && method != "") {
            return JSONRPCNotification(method: method, params: params)
        }

        throw JSONRPCException(JSONRPCError(code: JSONRPCConsts.ERR_PARSE_ERROR, message: "invalid JSON RPC message"))
    }
}

/**
 * 校验 JSON-RPC 版本字段
 *
 * @param reader JSON 读取器
 * @throws JSONRPCException 版本不匹配时抛出
 */
private func checkVersion(reader: JsonReader): Unit {
    let jsonrpc = reader.readValue<String>()
    if (jsonrpc != JSONRPCConsts.JSON_RPC_VERSION) {
        throw JSONRPCException(JSONRPCError(code: JSONRPCConsts.ERR_INVALID_PARAMS, message: "rpc version is invalid"))
    }
}

/**
 * 读取 JSON-RPC 消息 ID（仅支持字符串或数字）
 *
 * @param reader JSON 读取器
 * @return 消息 ID
 * @throws JSONRPCException ID 类型非法或读取失败时抛出
 */
private func readId(reader: JsonReader): JsonSerializable {
    if (let Some(next) <- reader.peek()) {
        return match (next) {
            case JsonString => reader.readValue<String>()
            case JsonNumber => reader.readValue<Int64>()
            case _ => throw JSONRPCException(
                JSONRPCError(code: JSONRPCConsts.ERR_INVALID_PARAMS, message: "id type is invalid"))
        }
    } else {
        throw JSONRPCException(JSONRPCError(code: JSONRPCConsts.ERR_PARSE_ERROR, message: "id type is invalid"))
    }
}
