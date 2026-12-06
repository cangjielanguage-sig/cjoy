/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

public package cjoy.mcp.client

import std.time.DateTime
import std.io.ByteBuffer
import std.collection.HashMap
import std.sync.AtomicBool
import stdx.encoding.url.URL
import cjoy.mcp.api.*
import cjoy.jsonrpc.*
import cjoy.log.macros.*
import cjoy.httpx.{JoySSEventStream, JoySimpleHttpClient}

class McpSseClientTransport <: McpClientTransport {
    private let _url: String
    private let _baseUrl: String
    // 由调用方决定是否跳过 TLS 校验，默认开启校验
    private let _verify: Bool
    private var _lastInitTime: DateTime
    private var _endpoint: String = ""
    private var _consumer: ?(ByteBuffer) -> Unit = None
    private var _callback: ?() -> Unit = None
    private var _sseStream: ?JoySSEventStream = None
    private var _connected = AtomicBool(false)

    private var _isClosed: Bool = false

    prop seeStream: JoySSEventStream {
        get() {
            _sseStream.getOrThrow()
        }
    }

    init(url: String, verify!: Bool = true) {
        _url = url
        _verify = verify
        _lastInitTime = DateTime.now()
        var u = URL.parse(url)
        u = u.replace(path: "")
        _baseUrl = u.toString()
        @JoyLogInfo("[MCP]http sse base url: ${_baseUrl}")
    }

    public func connect(consumer: (ByteBuffer) -> Unit): Unit {
        _consumer = consumer
        doConnect()
    }

    public func whenReConnect(callback: () -> Unit): Unit {
        _callback = callback
    }

    private func doConnect() {
        if (_connected.load()) {
            return
        }
        _lastInitTime = DateTime.now()
        _sseStream = JoySimpleHttpClient.sseConnect(_url, verify: _verify)
        let seeStream_ = this.seeStream
        match (seeStream_.next()) {
            case Some(evt) =>
                if (evt.event != McpConsts.EVENT_ENDPOINT) {
                    throw JSONRPCException(
                        JSONRPCError(code: JSONRPCConsts.ERR_INTERNAL_ERROR, message: "invalid endpoint event ${evt}"))
                }
                _endpoint = evt.data
            case None =>
                throw JSONRPCException(
                    JSONRPCError(code: JSONRPCConsts.ERR_INTERNAL_ERROR, message: "sse stream closed before endpoint event"))
        }
        _connected.store(true)

        // 接收 SSE 消息并交给消费者处理
        let consumer_ = _consumer.getOrThrow()
        let connected_ = _connected
        spawn {
            while (let Some(evt) <- seeStream_.next()) {
                if (evt.event != McpConsts.EVENT_MESSAGE) {
                    @JoyLogError("[MCP]invliad message event ${evt}")
                    break
                }
                let buffer = ByteBuffer()
                unsafe { buffer.write(evt.data.rawData()) }
                consumer_(buffer)
            }
            @JoyLogInfo("[MCP]http sse stream is close")
            connected_.store(false)
        }
    }

    private func checkConnected() {
        if (!_connected.load()) {
            _sseStream?.close()
            doConnect()
            _callback?()
        }
    }

    public func send(message: ByteBuffer): Unit {
        checkConnected()
        let header = HashMap<String, String>([("Content-Type", "application/json")])
        let resp: Option<String> = JoySimpleHttpClient.post("${_baseUrl}${_endpoint}", message.bytes(), header: header,
            verify: _verify)
        if (let Some(v) <- resp) {
            if (v != "") {
                @JoyLogInfo("[MCP]http request response ${v}")
            }
        }
    }

    public func close(): Unit {
        if (_isClosed) {
            return
        }
        _sseStream?.close()
        _isClosed = true
    }

    public func isClosed(): Bool {
        _isClosed
    }
}
