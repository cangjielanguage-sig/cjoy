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
 * 表示 MCP 资源的注释，包含受众和优先级信息
 */
@Json
public class Annotations <: BaseMessage {
    /**
     * 有权访问此资源的角色列表
     */
    public var audience: ArrayList<Role> = ArrayList()

    /**
     * 资源的优先级（0.0 - 1.0，值越高表示优先级越高）
     */
    public var priority: Float32 = 0.0
}


/**
 * MCP 资源，包含元数据和访问信息
 */
@Json
public class McpResource <: BaseMessage {
    /**
     * 资源的唯一 URI
     */
    public var uri: String = ""

    /**
     * 资源的人类可读名称
     */
    public var name: String = ""

    /**
     * 资源描述
     */
    public var description: ?String = None

    /**
     * 资源内容的 MIME 类型
     */
    public var mimeType: ?String = None

    /**
     * 资源大小（字节）
     */
    public var size: ?Int = None

    /**
     * 资源的注释，包含受众和优先级信息
     */
    public var annotations: ?Annotations = None
}


/**
 * 使用参数创建资源 URI 的模板
 */
@Json
public class ResourceTemplate <: BaseMessage {
    /**
     * 带占位符的 URI 模板（例如：/resource/{id}）
     */
    public var uriTemplate: String = ""

    /**
     * 资源模板的人类可读名称
     */
    public var name: String = ""

    /**
     * 资源模板描述
     */
    public var description: ?String = None

    /**
     * 资源内容的 MIME 类型
     */
    public var mimeType: ?String = None

    /**
     * 资源模板的注释
     */
    public var annotations: ?Annotations = None
}


/**
 * 列出可用 MCP 资源的结果，支持分页
 */
@Json
public class ListResourcesResult <: BaseMessage {
    /**
     * 获取额外资源的下一页游标，如果没有更多资源则为空
     */
    public var nextCursor: ?String = None

    /**
     * 可用资源列表
     */
    public var resources: ArrayList<McpResource> = ArrayList()
}


/**
 * 列出可用资源模板的结果，支持分页
 */
@Json
public class ListResourceTemplatesResult <: BaseMessage {
    /**
     * 获取额外模板的下一页游标，如果没有更多模板则为空
     */
    public var nextCursor: ?String = None

    /**
     * 可用资源模板列表
     */
    public var resourceTemplates: ArrayList<ResourceTemplate> = ArrayList()
}


/**
 * 从 MCP 资源读取内容的请求
 */
@Json
public class ReadResourceRequest <: BaseMessage {
    /**
     * 要读取的资源的 URI
     */
    public var uri: String = ""
}


/**
 * 资源的文本内容
 */
@Json[superClass = ResourceContents]
public class TextResourceContents <: ResourceContents {
    /**
     * 资源的文本内容
     */
    public var text: String = ""
}


/**
 * 资源的二进制内容（base64 编码）
 */
@Json[superClass = ResourceContents]
public class BlobResourceContents <: ResourceContents {
    /**
     * 资源的 base64 编码二进制内容
     */
    public var blob: String = ""
}


/**
 * 读取 MCP 资源的结果
 */
@Json
public class ReadResourceResult <: BaseMessage {
    /**
     * 资源的内容（可以是文本或二进制）
     */
    public var contents: ArrayList<ResourceContents> = ArrayList()
}


/**
 * 内容中的嵌入式资源
 */
@Json[superClass = Content]
public class EmbeddedResource <: Content {
    /**
     * 嵌入式资源内容
     */
    public var resource: ?ResourceContents = None
}

