/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.middleware

import std.convert.Formattable
import std.sync.AtomicUInt64
import cjoy.{JoyMiddlewareHandler, JoyRequestHandlerChain, JoyContext}
import cjoy.utils.secureRandStr

private const REQ_ID_CTX_KEY: String = "__request_id__"

/**
 * 从上下文中获取请求 ID
 *
 * @param ctx 请求上下文
 * @return 当前请求的 ID，未设置时返回 None
 */
public func getRequestId(ctx: JoyContext): ?String {
    ctx.getCtxParam(REQ_ID_CTX_KEY)
}

/**
 * 请求 ID 中间件，它将获取或生成一个请求 ID
 */
public class RequestId <: JoyMiddlewareHandler {
    private let _prefix: String
    private let _headerName: String
    private let _id: AtomicUInt64 = AtomicUInt64(0)

    /**
     * 创建请求 ID 中间件
     *
     * @param prefix 生成 ID 的前缀，默认为 4 位随机字符串
     * @param headerName 读取/写入请求 ID 的头部名称，默认 "X-Request-Id"
     */
    public init(prefix!: String = "", headerName!: String = "X-Request-Id") {
        _prefix = if (prefix != "") {
            prefix
        } else {
            secureRandStr(4)
        }
        _headerName = headerName
    }

    /**
     * 优先采用请求头中的 ID，否则生成新 ID 并写入请求头与上下文，然后继续处理链
     *
     * @param ctx 请求上下文
     * @param chain 请求处理链
     */
    public func handle(ctx: JoyContext, chain: JoyRequestHandlerChain): Unit {
        let reqId = ctx.getHeader(_headerName)
        if (let Some(id) <- reqId) {
            ctx.setCtxParam(REQ_ID_CTX_KEY, id)
        } else {
            let id = "${_prefix}-${_id.fetchAdd(1).format("010")}"
            ctx.setCtxParam(REQ_ID_CTX_KEY, id)
            ctx.header(_headerName, id)
        }

        chain.next(ctx)
    }
}
