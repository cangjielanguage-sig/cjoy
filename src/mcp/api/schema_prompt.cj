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
 * MCP 提示的单个参数
 */
@Json
public class PromptArgument <: BaseMessage {
    /**
     * 参数名称
     */
    public var name: String = ""

    /**
     * 参数用途的描述
     */
    public var description: String = ""

    /**
     * 指示此参数是否为必需
     */
    public var required: Bool = false
}


/**
 * MCP 提示词，包含元数据和参数
 */
@Json
public class McpPrompt <: BaseMessage {
    /**
     * 提示词的唯一名称
     */
    public var name: String = ""

    /**
     * 提示词用途的人类可读描述
     */
    public var description: String = ""

    /**
     * 此提示词接受的参数列表
     */
    public var arguments: ArrayList<PromptArgument> = ArrayList()
}


/**
 * 列出可用 MCP 提示词的结果
 */
@Json
public class ListPromptResult <: BaseMessage {
    /**
     * 获取额外提示词的下一页游标，如果没有更多提示词则为空
     */
    public var nextCursor: ?String = None

    /**
     * 可用提示词列表
     */
    public var prompts: ArrayList<McpPrompt> = ArrayList()
}


/**
 * 使用特定参数获取 MCP 提示词的请求
 */
@Json
public class GetPromptRequest <: BaseMessage {
    /**
     * 要获取的提示词名称
     */
    public var name: String = ""

    /**
     * 传递给提示词的参数
     */
    public var arguments: HashMap<String, String> = HashMap()
}


/**
 * 提示词对话中的单个消息
 */
@Json
public class PromptMessage <: BaseMessage {
    /**
     * 消息发送者的角色（例如：user, assistant）
     */
    public var role: Role = ""

    /**
     * 消息内容（可以包含文本、图像、音频或资源）
     */
    public var content: ?Content = None
}


/**
 * 获取渲染内容的 MCP 提示词结果
 */
@Json
public class GetPromptResult <: BaseMessage {
    /**
     * 提示词描述
     */
    public var description: String = ""

    /**
     * 组成提示词的消息列表
     */
    public var messages: ArrayList<PromptMessage> = ArrayList()
}

// ---------------------------------------------------------------------------------------
// Const

