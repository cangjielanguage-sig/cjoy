/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.mcp.api

import std.collection.{HashMap, ArrayList}
import cjoy.jsonrpc.*
import cjoy.json.*
import cjoy.json.macros.*


/**
 * 表示用于访问控制和权限的角色类型
 */
public type Role = String


/**
 * 支持游标的分页请求基类
 */
@Json
public class PaginatedRequest <: BaseMessage {
    /**
     * 分页游标，指示要获取的下一页
     */
    @JsonField[omitempty = true]
    public var cursor: ?String = None
}


/**
 * 支持下一页游标的分页结果基类
 */
@Json
public class PaginatedResult <: BaseMessage {
    /**
     * 用于获取附加页面的下一页游标，如果没有更多结果则为空
     */
    public var nextCursor: String = ""
}


/**
 * 表示客户端或服务器的实现信息
 */
@Json
public class Implementation <: BaseMessage {
    /**
     * 实现名称
     */
    public var name: String = ""

    /**
     * 实现版本
     */
    public var version: String = ""
}


/**
 * 表示 MCP 客户端支持的 capabilities
 */
@Json
public class ClientCapabilities <: BaseMessage {
    /**
     * 客户端支持的实验性 capabilities
     */
    public var experimental: HashMap<String, String> = HashMap()
}


/**
 * 表示 MCP 服务器支持的工具相关 capabilities
 */
@Json
public class ToolCapability <: BaseMessage {
    /**
     * 指示服务器是否支持工具列表变更通知
     */
    public var listChanged: Bool = false
}


/**
 * 表示 MCP 服务器支持的资源相关 capabilities
 */
@Json
public class ResourceCapability <: BaseMessage {
    /**
     * 指示服务器是否支持资源订阅
     */
    public var subscribe: Bool = false

    /**
     * 指示服务器是否支持资源列表变更通知
     */
    public var listChanged: Bool = false
}


/**
 * 表示 MCP 服务器支持的提示词相关 capabilities
 */
@Json
public class PromptsCapability <: BaseMessage {
    /**
     * 指示服务器是否支持提示词列表变更通知
     */
    public var listChanged: Bool = false
}


/**
 * 表示 MCP 服务器支持的所有 capabilities
 */
@Json
public class ServerCapabilities <: BaseMessage {
    /**
     * 服务器支持的工具 capabilities
     */
    public var tools: ?ToolCapability = None

    /**
     * 服务器支持的资源 capabilities
     */
    public var resources: ?ResourceCapability = None

    /**
     * 服务器支持的提示词 capabilities
     */
    public var prompts: ?PromptsCapability = None
}


/**
 * 初始化 MCP 会话的请求
 */
@Json
public class InitializeRequest <: BaseMessage {
    /**
     * 客户端请求的 MCP 协议版本
     */
    public var protocolVersion: String = McpConsts.LASTEST_PROTOCOL_VERSION

    /**
     * 客户端支持的 capabilities
     */
    public var capabilities: ?ClientCapabilities = None

    /**
     * 客户端实现的详细信息
     */
    public var clientInfo: ?Implementation = None
}


/**
 * MCP 会话初始化的结果
 */
@Json
public class InitializeResult <: BaseMessage {
    /**
     * 服务器支持的 MCP 协议版本
     */
    public var protocolVersion: String = McpConsts.LASTEST_PROTOCOL_VERSION

    /**
     * 服务器支持的 capabilities
     */
    public var capabilities: ?ServerCapabilities = None

    /**
     * 服务器实现的详细信息
     */
    public var serverInfo: ?Implementation = None

    /**
     * 使用服务器的说明或指南
     */
    public var instructions: ?String = None
}


/**
 * MCP 中所有内容类型的基类（文本、图像、音频、资源）
 */
@Json[subTypeField = "type", subTypes = { "text": "TextContent", "image": "ImageContent", "audio": "AudioContent", "resource": "EmbeddedResource" }]
public open class Content <: BaseMessage {
    /**
     * 内容类型（文本、图像、音频或资源）
     */
    @JsonField[name = "type"]
    public var type_: String = ""
}


/**
 * 表示工具结果和提示的文本内容
 */
@Json[superClass = Content]
public class TextContent <: Content {
    /**
     * 文本内容
     */
    public var text: String = ""
}


/**
 * 表示使用 base64 编码数据的图像内容
 */
@Json[superClass = Content]
public class ImageContent <: Content {
    /**
     * Base64 编码的图像数据
     */
    public var data: String = ""

    /**
     * 图像的 MIME 类型（例如：image/png, image/jpeg）
     */
    public var mimeType: String = ""
}


/**
 * 表示使用 base64 编码数据的音频内容
 */
@Json[superClass = Content]
public class AudioContent <: Content {
    /**
     * Base64 编码的音频数据
     */
    public var data: String = ""

    /**
     * 音频的 MIME 类型（例如：audio/mp3, audio/wav）
     */
    public var mimeType: String = ""
}


/**
 * 资源内容类型的基类（文本或二进制）
 */
@Json[subTypeAs = true, subTypes = { "text": "TextResourceContents", "blob": "BlobResourceContents" }]
public open class ResourceContents <: BaseMessage {
    /**
     * 资源的 URI
     */
    public var uri: String = ""

    /**
     * 资源内容的 MIME 类型
     */
    public var mimeType: String = ""
}


/**
 * MCP 协议常量集合
 *
 * 集中定义协议版本、角色、请求头、方法名与 SSE 事件名等常量。
 */
public struct McpConsts {
    /** 协议版本 2025-03-26 */
    public static const PROTOCOL_VERSION_20250326 = "2025-03-26"
    /** 协议版本 2025-06-18 */
    public static const PROTOCOL_VERSION_20250618 = "2025-06-18"
    /** 协议版本 2025-11-25 */
    public static const PROTOCOL_VERSION_20251125 = "2025-11-25"
    /** 当前使用的最新协议版本 */
    public static const LASTEST_PROTOCOL_VERSION = PROTOCOL_VERSION_20251125

    /**
     * 获取支持的全部协议版本
     *
     * @return 协议版本数组
     */
    public static func supportedProtocolVersions(): Array<String> {
        [
            PROTOCOL_VERSION_20250326,
            PROTOCOL_VERSION_20250618,
            PROTOCOL_VERSION_20251125
        ]
    }

    /** 用户角色 */
    public static const ROLE_USER = "user"
    /** 助手角色 */
    public static const ROLE_ASSISTANT = "assistant"

    /** 协议版本请求头名称 */
    public static const HEADER_PROTOCOL_VERSION = "Mcp-Protocol-Version"

    /** 初始化方法名 */
    public static const METHOD_INITIALIZE = "initialize"
    /** 初始化完成通知方法名 */
    public static const METHOD_NOTIFICATION_INITIALIZED = "notifications/initialized"
    /** ping 方法名 */
    public static const METHOD_PING = "ping"
    /** 工具列表方法名 */
    public static const METHOD_TOOLS_LIST = "tools/list"
    /** 工具调用方法名 */
    public static const METHOD_TOOLS_CALL = "tools/call"
    /** 工具列表变更通知方法名 */
    public static const METHOD_NOTIFICATION_TOOLS_LIST_CHANGED = "notifications/tools/list_changed"
    /** 资源列表方法名 */
    public static const METHOD_RESOURCES_LIST = "resources/list"
    /** 资源模板列表方法名 */
    public static const METHOD_RESOURCES_TEMPLATES_LIST = "resources/templates/list"
    /** 资源读取方法名 */
    public static const METHOD_RESOURCES_READ = "resources/read"
    /** 资源列表变更通知方法名 */
    public static const METHOD_NOTIFICATION_RESOURCES_LIST_CHANGED = "notifications/resources/list_changed"
    /** 提示列表方法名 */
    public static const METHOD_PROMPTS_LIST = "prompts/list"
    /** 提示获取方法名 */
    public static const METHOD_PROMPTS_GET = "prompts/get"
    /** 提示列表变更通知方法名 */
    public static const METHOD_NOTIFICATION_PROMPTS_LIST_CHANGED = "notifications/prompts/list_changed"

    /** 消息事件名 */
    public static const EVENT_MESSAGE = "message"
    /** 端点事件名 */
    public static const EVENT_ENDPOINT = "endpoint"

    /** 会话 ID 请求头名称 */
    public static const HEADER_MCP_SESSION_ID = "mcp-session-id"
    /** 最后事件 ID 请求头名称 */
    public static const HEADER_LAST_EVENT_ID = "last-event-id"
}

