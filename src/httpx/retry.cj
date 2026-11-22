/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.httpx

import std.io.InputStream
import stdx.net.http.{HttpStatusCode}
import cjoy.context.Context

/**
 * 服务器暂时不可用时自动重试的 HTTP 客户端
 *
 * 说明：maxRetries 表示总尝试次数（包含首次请求），例如 3 表示最多发送 3 次请求。
 * 只有可重放的请求体才参与重试；InputStream 等流式请求体只能读取一次，
 * 重试会发送空请求体，因此遇到可重试响应时直接返回，不做重试。
 */
public class RetryClient <: JoyHttpClient {
    public RetryClient(let http: JoyHttpClient, let maxRetries!: Int = 3) {
    }

    /**
     * 发送 HTTP 请求，服务器暂时不可用时自动重试
     *
     * @param ctx 请求上下文
     * @param request HTTP 请求
     * @return HTTP 响应
     */
    public func send(ctx: Context, request: JoyHttpRequest): JoyHttpResponse {
        // 流式请求体不可重放，跳过重试
        let replayable = !(request._body is InputStream)
        var lastEx: ?Exception = None
        for (_ in 0..maxRetries) {
            try {
                let resp = http.send(ctx, request)
                if (!isRetryable(resp.status) || !replayable) {
                    return resp
                }
                // 丢弃可重试响应前先排空响应体，让底层连接归还连接池
                resp.close()
            } catch (ex: Exception) {
                lastEx = ex
                continue
            }
        }

        if (let Some(e) <- lastEx) {
            throw e
        } else {
            throw Exception("invoke http service return retryable status reach max retries ${maxRetries}")
        }
    }

    /**
     * 判断响应状态码是否值得重试（服务端暂时不可用）
     *
     * @param status HTTP 状态码
     * @return 500、502、503、504 返回 true，其余返回 false
     */
    private static func isRetryable(status: UInt16): Bool {
        status == HttpStatusCode.STATUS_INTERNAL_SERVER_ERROR ||
            status == HttpStatusCode.STATUS_BAD_GATEWAY ||
            status == HttpStatusCode.STATUS_SERVICE_UNAVAILABLE ||
            status == HttpStatusCode.STATUS_GATEWAY_TIMEOUT
    }
}
