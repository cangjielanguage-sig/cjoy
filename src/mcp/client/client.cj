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

import std.sync.AtomicBool
import cjoy.mcp.api.*
import cjoy.jsonrpc.*
import cjoy.log.macros.*

@JoyCreateLogger("cjoy.mcp.client")

/**
 * 创建基于 SSE 传输的 MCP 客户端
 *
 * @param url MCP SSE 端点地址
 * @param features 客户端配置
 * @param verify 是否验证 TLS 证书，默认验证
 * @return MCP 客户端实例
 */
public func createMcpSseClient(url: String, features!: McpClientFeatures = McpClientFeatures(), verify!: Bool = true): McpClient {
    let transport = McpSseClientTransport(url, verify: verify)
    DefaultMcpClient(features, transport)
}

/**
 * 创建基于 Streamable HTTP 传输的 MCP 客户端
 *
 * @param url MCP Streamable HTTP 端点地址
 * @param features 客户端配置
 * @return MCP 客户端实例
 */
public func createMcpStreamableClient(url: String, features!: McpClientFeatures = McpClientFeatures()): McpClient {
    let transport = McpStreamableClientTransport(url)
    DefaultMcpClient(features, transport)
}

/**
 * MCP 客户端的可选配置
 */
public class McpClientFeatures {
    /** 客户端支持的协议版本列表（默认：最新协议版本） */
    public var protocolVesions: Array<String> = [McpConsts.LASTEST_PROTOCOL_VERSION]
    /** 请求超时时间（默认：30 秒） */
    public var requestTimeout = Duration.second * 30
    /** 客户端实现信息（默认：cjoy 1.0） */
    public var clientInfo: Implementation = Implementation(name: "cjoy", version: "1.0")
    /** 客户端能力声明（默认：空能力集） */
    public var clientCapabilities: ClientCapabilities = ClientCapabilities()
}

class DefaultMcpClient <: McpClient {
    private let _features: McpClientFeatures
    private let _transport: McpClientTransport
    private let _session: McpClientSession
    private let _initialized: AtomicBool = AtomicBool(false)
    private var _serverCapabilities: ?ServerCapabilities = None
    private var _serverInfo: ?Implementation = None
    private var _serverInstructions: ?String = None
    private var _isClosed: Bool = false

    init(features: McpClientFeatures, transport: McpClientTransport) {
        _features = features
        _transport = transport
        _session = DefaultMcpClientSession(transport, features.requestTimeout)
        addNotificationConsumers(_session)
        transport.whenReConnect({
            => doInitialize()
        })
    }

    public prop serverCapabilities: ?ServerCapabilities {
        get() {
            _serverCapabilities
        }
    }

    public prop serverInfo: ?Implementation {
        get() {
            _serverInfo
        }
    }

    private func addNotificationConsumers(session: McpSession) {
        session.addNotificationConsumer(McpConsts.METHOD_NOTIFICATION_TOOLS_LIST_CHANGED, {
            _ => 
        })
    }

    private func checkInitialized() {
        if (!_initialized.load()) {
            throw JSONRPCException(
                JSONRPCError(code: JSONRPCConsts.ERR_INTERNAL_ERROR, message: "server is not initialized"))
        }
    }

    private func checkToolCapbilities() {
        if (_serverCapabilities.isNone() || _serverCapabilities.getOrThrow().tools.isNone()) {
            throw JSONRPCException(
                JSONRPCError(code: JSONRPCConsts.ERR_INTERNAL_ERROR, message: "server not provide tool capbilities"))
        }
    }

    public func ping(): Unit {
        checkInitialized()
        let _ = _session.sendRequest<String>(McpConsts.METHOD_PING, "")
    }

    public func initialize(): InitializeResult {
        _session.connect()
        doInitialize()
    }

    private func doInitialize(): InitializeResult {
        let request = InitializeRequest(capabilities: _features.clientCapabilities, clientInfo: _features.clientInfo)
        // 从客户端支持列表中选出最高的协议版本发起协商，而不是始终使用服务器默认值
        let supported = McpConsts.supportedProtocolVersions()
        var bestIndex = -1
        var preferredVersion = McpConsts.LASTEST_PROTOCOL_VERSION
        for (version in _features.protocolVesions) {
            for (i in 0..supported.size) {
                if (supported[i] == version && i > bestIndex) {
                    bestIndex = i
                    preferredVersion = version
                }
            }
        }
        if (bestIndex >= 0) {
            request.protocolVersion = preferredVersion
        }
        let result: InitializeResult = _session.sendRequest(McpConsts.METHOD_INITIALIZE, request)
        // 后续请求需携带协商后的协议版本，而不是固定的默认值
        if (let Some(streamable) <- (_transport as McpStreamableClientTransport)) {
            streamable.setProtocolVersion(result.protocolVersion)
        }
        _serverCapabilities = result.capabilities
        _serverInfo = result.serverInfo
        _serverInstructions = result.instructions
        @JoyLogInfo(
            "[MCP]initialize server response with protocol:${result.protocolVersion}, capabilities:${_serverCapabilities}, info:${_serverInfo}, instructions:${_serverInstructions}"
        )

        if (!_features.protocolVesions.contains(result.protocolVersion)) {
            let msg = "[MCP]unsupported protocal version[${result.protocolVersion}] from server"
            @JoyLogInfo(msg)
            throw JSONRPCException(JSONRPCError(code: JSONRPCConsts.ERR_INVALID_PARAMS, message: msg))
        }

        _session.sendNotification(McpConsts.METHOD_NOTIFICATION_INITIALIZED)
        _initialized.store(true)
        @JoyLogInfo("[MCP]client initialized")
        result
    }

    public func listTools(cursor: ?String): ListToolsResult {
        checkInitialized()
        checkToolCapbilities()
        let result: ListToolsResult = _session.sendRequest(
            McpConsts.METHOD_TOOLS_LIST,
            PaginatedRequest(cursor: cursor)
        )
        @JoyLogInfo("[MCP]list tool result:${result}")
        result
    }

    public func callTool(request: CallToolRequest): CallToolResult {
        checkInitialized()
        checkToolCapbilities()
        @JoyLogInfo("[MCP]call tool request:${request}")
        let result: CallToolResult = _session.sendRequest(McpConsts.METHOD_TOOLS_CALL, request)
        @JoyLogInfo("[MCP]call tool result:${result}")
        result
    }

    public func listResources(cursor: ?String): ListResourcesResult {
        checkInitialized()
        let result: ListResourcesResult = _session.sendRequest(McpConsts.METHOD_RESOURCES_LIST,
            PaginatedRequest(cursor: cursor))
        @JoyLogInfo("[MCP]list resource result:${result}")
        result
    }

    public func listResourceTemplates(cursor: ?String): ListResourceTemplatesResult {
        checkInitialized()
        let result: ListResourceTemplatesResult = _session.sendRequest(McpConsts.METHOD_RESOURCES_TEMPLATES_LIST,
            PaginatedRequest(cursor: cursor))
        @JoyLogInfo("[MCP]list resource template result:${result}")
        result
    }

    public func readResource(request: ReadResourceRequest): ReadResourceResult {
        checkInitialized()
        @JoyLogInfo("[MCP]read resource request:${request}")
        let result: ReadResourceResult = _session.sendRequest(McpConsts.METHOD_RESOURCES_READ, request)
        @JoyLogInfo("[MCP]read resource result:${result}")
        result
    }

    public func listPrompts(cursor: ?String): ListPromptResult {
        checkInitialized()
        let result: ListPromptResult = _session.sendRequest(McpConsts.METHOD_PROMPTS_LIST,
            PaginatedRequest(cursor: cursor))
        @JoyLogInfo("[MCP]list prompt result:${result}")
        result
    }

    public func getPrompt(request: GetPromptRequest): GetPromptResult {
        checkInitialized()
        @JoyLogInfo("[MCP]get prompt request:${request}")
        let result: GetPromptResult = _session.sendRequest(McpConsts.METHOD_PROMPTS_GET, request)
        @JoyLogInfo("[MCP]get prompt result:${result}")
        result
    }

    public func close(): Unit {
        if (_isClosed) {
            return
        }
        _session.close()
        _isClosed = true
    }

    public func isClosed(): Bool {
        _isClosed
    }
}
