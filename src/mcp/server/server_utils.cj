/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.mcp.server

import std.collection.ArrayList
import std.collection.HashMap
import std.convert.Parsable
import stdx.net.http.{HttpStatusCode}
import cjoy.framework.{JoyContext}
import cjoy.mcp.api.{PaginatedRequest}
import cjoy.log.macros.*
import cjoy.jsonrpc.api.{JSONRPCResponse, JSONRPCError, JSONRPCConsts}

/**
 * 检查给定地址是否为回环地址
 *
 * @param address 要检查的地址
 * @return 如果是回环地址返回 true
 */
func isLoopbackAddress(address: String): Bool {
    // 去掉可选的端口部分，必须精确匹配主机名，避免 "notlocalhost:8080" 之类的子串绕过保护
    var host = address.trimAscii()
    if (host.startsWith("[")) {
        // IPv6 字面量，如 [::1]:8080
        if (let Some(pos) <- host.indexOf(b']')) {
            host = host[0..pos + 1]
        }
    } else if (host.contains(":")) {
        // IPv4 / 主机名，如 127.0.0.1:8080
        host = host.split(":")[0]
    }
    return host == "localhost" || host == "127.0.0.1" || host == "[::1]"
}


/**
 * 验证 localhost 连接的 DNS 重绑定保护
 *
 * @param ctx 请求的 JoyContext
 * @param disableLocalhostProtection 禁用 localhost 保护
 * @return 如果通过 DNS 重绑定保护或已禁用返回 true
 */
func validateLocalhostProtection(ctx: JoyContext, disableLocalhostProtection: Bool): Bool {
    if (disableLocalhostProtection) {
        return true
    }

    // 检查请求是否来自回环地址
    let clientIP = ctx.getClientIP()
    let isLoopbackClient = isLoopbackAddress(clientIP)

    // 检查 Host 请求头是否为回环地址
    let hostHeader = ctx.getHeader("Host") ?? ""
    let isLoopbackHost = isLoopbackAddress(hostHeader)

    // 若客户端来自回环地址但 Host 请求头不是回环地址，则拒绝请求
    if (isLoopbackClient && !isLoopbackHost) {
        let err = createErrorMsg("Forbidden: Invalid Host header for localhost connection")
        ctx.status(HttpStatusCode.STATUS_FORBIDDEN).json(err)
        return false
    }

    return true
}


/**
 * 创建带有错误消息的 JSONRPCResponse
 *
 * @param msg 错误消息
 * @param code 错误代码（默认：JSONRPCConsts.ERR_INVALID_REQUEST）
 * @param data 额外的错误数据（可选）
 * @return 包含错误信息的 JSONRPCResponse
 */
func createErrorMsg(msg: String, code!: Int = JSONRPCConsts.ERR_INVALID_REQUEST, data!: ?Any = None): JSONRPCResponse {
    @JoyLogError("[MCP] Error occurred")
    if (data.isSome()) {
        @JoyLogDebug("[MCP] Error data available")
    }
    let err = JSONRPCError(code: code, message: msg, data: data)
    JSONRPCResponse(id: "server-error", error: err)
}


/**
 * 从请求上下文中获取用户ID
 *
 * 在实际应用中，这里应该从JWT token或其他认证方式中提取用户ID
 *
 * @param ctx 请求的 JoyContext
 * @return 用户ID，未找到时返回空字符串
 */
func getUserIDFromContext(ctx: JoyContext): String {
    // 从请求参数中提取用户ID（简单示例）
    if (let Some(userId) <- ctx.getParam("userID")) {
        return userId
    }
    return ""
}

/**
 * 分页工具类
 *
 * 提供统一的分页逻辑，支持基于游标的分页方式，提高数据一致性
 */
public struct McpPaginationUtils {
    private let pageSize: Int

    /**
     * 创建分页工具实例
     *
     * @param pageSize 每页大小（默认：10）
     */
    public init(pageSize!: Int = 10) {
        this.pageSize = pageSize
    }

    /**
     * 对集合进行分页
     *
     * @param collection 待分页的集合
     * @param request 分页请求（含游标）
     * @return 当前页数据及下一页游标（无更多数据时为 None）
     */
    public func paginate<T>(collection: ArrayList<T>, request: PaginatedRequest): (ArrayList<T>, ?String) {
        let startIndex = parseCursor(request)
        let endIndex = startIndex + pageSize

        var result = ArrayList<T>()
        var nextCursor: ?String = None

        if (collection.size <= startIndex) {
            return (result, None)
        }

        let actualEndIndex = if (endIndex > collection.size) {
            collection.size
        } else {
            endIndex
        }

        for (i in startIndex..actualEndIndex) {
            result.add(collection[i])
        }

        if (actualEndIndex < collection.size) {
            nextCursor = "${actualEndIndex}"
        }

        return (result, nextCursor)
    }

    /**
     * 对 Map 进行分页
     *
     * @param collection 待分页的 Map
     * @param request 分页请求（含游标）
     * @return 当前页的值列表及下一页游标（无更多数据时为 None）
     */
    public func paginate<K, V>(collection: HashMap<K, V>, request: PaginatedRequest): (ArrayList<V>, ?String) where K<: Hashable & Comparable<K> {
        let startIndex = parseCursor(request)

        var result = ArrayList<V>()
        var nextCursor: ?String = None
        var currentIndex = 0

        for ((_, value) in collection) {
            if (currentIndex >= startIndex && result.size < pageSize) {
                result.add(value)
            }
            currentIndex += 1
        }

        if (currentIndex > startIndex + pageSize) {
            nextCursor = "${startIndex + pageSize}"
        }

        return (result, nextCursor)
    }

    /**
     * 解析分页游标
     */
    private func parseCursor(request: PaginatedRequest): Int {
        // 非法或负数游标按首页处理，避免分页时出现负索引
        let value = request.cursor.map { it: String => Int.tryParse(it) ?? 0 } ?? 0
        return if (value < 0) { 0 } else { value }
    }

    /**
     * 获取默认页面大小
     *
     * @return 每页大小
     */
    public func getPageSize(): Int {
        return pageSize
    }
}

/**
 * 提供默认的分页工具实例
 */
public let paginationUtils = McpPaginationUtils()
