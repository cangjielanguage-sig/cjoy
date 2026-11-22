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
 * MCP 工具的注释，包含额外信息和提示
 */
@Json
public class ToolAnnotations <: BaseMessage {
    /**
     * 工具的显示标题
     */
    public var title: String = ""

    /**
     * 指示工具是否应被视为只读（无副作用）
     */
    public var readOnlyHint: Bool = false

    /**
     * 指示工具是否可能导致破坏性操作
     */
    public var destructiveHint: Bool = false

    /**
     * 指示工具是否是幂等的（多次调用产生相同结果）
     */
    public var idempotentHint: Bool = false

    /**
     * 指示工具是否与开放世界（外部系统）交互
     */
    public var openWorldHint: Bool = true
}


/**
 * MCP 工具，包含元数据和模式信息
 */
@Json
public class McpTool <: BaseMessage {
    /**
     * 工具的唯一名称
     */
    public var name: String = ""

    /**
     * 工具功能的人类可读描述
     */
    public var description: String = ""

    /**
     * 用于验证工具输入参数的 JSON 模式
     */
    public var inputSchema: Any = Option<Any>.None

    /**
     * 工具的额外注释和提示
     */
    public var annotations: ?ToolAnnotations = None
}


/**
 * 列出可用 MCP 工具的结果，支持分页
 */
@Json
public class ListToolsResult <: BaseMessage {
    /**
     * 获取额外工具的下一页游标，如果没有更多工具则为空
     */
    public var nextCursor: ?String = None

    /**
     * 可用工具列表
     */
    public var tools: ArrayList<McpTool> = ArrayList()
}


/**
 * 使用特定参数调用 MCP 工具的请求
 */
@Json
public class CallToolRequest <: BaseMessage {
    /**
     * 要调用的工具名称
     */
    public var name: String = ""

    /**
     * 传递给工具的参数（JSON 序列化）
     */
    @JsonField[omitempty = true, raw = true]
    public var arguments: Any = Option<Any>.None
}


/**
 * 调用 MCP 工具的结果
 */
@Json
public class CallToolResult <: BaseMessage {
    /**
     * 指示工具执行期间是否发生错误
     */
    public var isError: Bool = false

    /**
     * 工具返回的内容（可以包含文本、图像、音频或资源）
     */
    public var content: ArrayList<Content> = ArrayList()
}

