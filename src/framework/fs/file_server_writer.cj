/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.framework.fs

import std.io.OutputStream
import stdx.net.http.HttpResponseWriter
import cjoy.framework.api.JoyContext

/**
 * 将 HTTP 响应写入器包装为输出流
 */
class JoyHttpResponseWriter <: OutputStream {
    let _writer: HttpResponseWriter

    /**
     * 创建基于 JoyContext 的响应写入器。
     *
     * @param ctx joy 上下文
     */
    public init(ctx: JoyContext) {
        _writer = HttpResponseWriter(ctx.httpContext)
    }

    /**
     * 将缓冲区写入 HTTP 响应体。
     *
     * @param buffer 要写入的字节缓冲区
     */
    public func write(buffer: Array<Byte>): Unit {
        _writer.write(buffer)
    }
}
