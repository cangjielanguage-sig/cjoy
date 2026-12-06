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

import std.io.ByteBuffer
import std.unittest.testmacro.*
import cjoy.mcp.api.*
import cjoy.jsonrpc.*


/**
 * 返回不含 capabilities 的初始化结果的测试传输
 */
class NoCapabilitiesTransport <: McpClientTransport {
    private var _consumer: ?(ByteBuffer) -> Unit = None

    public func connect(consumer: (ByteBuffer) -> Unit): Unit {
        _consumer = consumer
    }

    public func whenReConnect(callback: () -> Unit): Unit {}

    public func send(message: ByteBuffer): Unit {
        let incoming = JSONRPCTool.deserialize(message)
        if (let Some(req) <- (incoming as JSONRPCRequest)) {
            if (req.method == McpConsts.METHOD_INITIALIZE) {
                let result = InitializeResult(protocolVersion: McpConsts.LASTEST_PROTOCOL_VERSION,
                    capabilities: None, serverInfo: Implementation(name: "fake", version: "1"))
                let resp = JSONRPCResponse(id: req.id, result: result)
                _consumer.getOrThrow()(JSONRPCTool.serialize(resp))
            }
        }
    }

    public func close(): Unit {}

    public func isClosed(): Bool {
        false
    }
}

/**
 * 验证 MCP 客户端逻辑修复
 */
@Test
public class McpClientRegressionTestCaseSuit {
    /**
     * SSE data 行必须使用精确前缀切分，不能按字符集 trimStart
     */
    @TestCase
    public func testSseDataParsingKeepsRepeatedPrefixCharacters() {
        let messages = parseSseDataLines("data:datadog\n\n")
        @Assert(messages.size, 1)
        @Assert(messages[0], "datadog")
    }

    /**
     * 多条 data 行仍以换行符合并，且只移除冒号后的一个空格
     */
    @TestCase
    public func testSseDataParsingMergesMultipleLines() {
        let messages = parseSseDataLines("data:one\ndata: two\n\ndata:three\n\n")
        @Assert(messages.size, 2)
        @Assert(messages[0], "one\ntwo")
        @Assert(messages[1], "three")
    }

    /**
     * CRLF 行尾的事件应被正确解析
     */
    @TestCase
    public func testSseDataParsingWithCrlfLineEndings() {
        let messages = parseSseDataLines("data:one\r\ndata: two\r\n\r\ndata:three\r\n\r\n")
        @Assert(messages.size, 2)
        @Assert(messages[0], "one\ntwo")
        @Assert(messages[1], "three")
    }

    /**
     * 协议版本默认最新，且可由协商结果更新
     */
    @TestCase
    public func testProtocolVersionCanBeUpdatedFromNegotiation() {
        let transport = McpStreamableClientTransport("http://127.0.0.1:1/mcp")
        @Assert(transport.protocolVersion, McpConsts.LASTEST_PROTOCOL_VERSION)
        transport.setProtocolVersion(McpConsts.PROTOCOL_VERSION_20250326)
        @Assert(transport.protocolVersion, McpConsts.PROTOCOL_VERSION_20250326)
        transport.close()
    }

    /**
     * 服务器未返回 capabilities 时，listTools 必须抛出预期错误
     */
    @TestCase
    public func testListToolsThrowsWhenCapabilitiesAreAbsent() {
        let client = DefaultMcpClient(McpClientFeatures(), NoCapabilitiesTransport())
        let result = client.initialize()
        @Assert(result.protocolVersion, McpConsts.LASTEST_PROTOCOL_VERSION)

        var thrown = false
        try {
            let _ = client.listTools()
        } catch (ex: JSONRPCException) {
            thrown = true
            @Assert(ex.error.code, JSONRPCConsts.ERR_INTERNAL_ERROR)
        }
        @Assert(thrown, true)
        client.close()
    }

    /**
     * JSON-RPC 响应中 result 与 error 不得同时存在
     */
    @TestCase
    public func testRejectResponseWithBothResultAndError() {
        assertInvalidRequest(#"{"jsonrpc":"2.0","id":1,"result":1,"error":{"code":-1,"message":"bad"}}"#)
    }

    /**
     * JSON-RPC 请求不得携带 result 或 error
     */
    @TestCase
    public func testRejectRequestWithResultOrError() {
        assertInvalidRequest(#"{"jsonrpc":"2.0","id":1,"method":"foo","result":1}"#)
        assertInvalidRequest(#"{"jsonrpc":"2.0","id":1,"method":"foo","error":{"code":-1,"message":"bad"}}"#)
    }

    /**
     * JSON-RPC 通知不得携带 result 或 error
     */
    @TestCase
    public func testRejectNotificationWithResultOrError() {
        assertInvalidRequest(#"{"jsonrpc":"2.0","method":"foo","result":1}"#)
        assertInvalidRequest(#"{"jsonrpc":"2.0","method":"foo","error":{"code":-1,"message":"bad"}}"#)
    }

    /**
     * 断言给定的 JSON-RPC 消息因 INVALID_REQUEST 被拒绝
     */
    private func assertInvalidRequest(json: String): Unit {
        let buffer = ByteBuffer()
        unsafe { buffer.write(json.rawData()) }
        var thrown = false
        try {
            JSONRPCTool.deserialize(buffer)
        } catch (ex: JSONRPCException) {
            thrown = true
            @Assert(ex.error.code, JSONRPCConsts.ERR_INVALID_REQUEST)
        }
        @Assert(thrown, true)
    }

}
