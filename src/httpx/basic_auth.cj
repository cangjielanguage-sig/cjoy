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

import stdx.encoding.base64.toBase64String
import cjoy.context.Context
import cjoy.framework.{JoyHttpConsts}

/**
 * 基本认证 HTTP 客户端
 */
public class BasicAuthClient <: JoyHttpClient {
    /**
     * 创建基本认证 HTTP 客户端
     *
     * @param http 底层 HTTP 客户端
     * @param username 用户名
     * @param password 密码
     */
    public BasicAuthClient(let http: JoyHttpClient, let username!: String, let password!: String) {
    }

    /**
     * 发送带基本认证的 HTTP 请求
     *
     * @param ctx 请求上下文
     * @param request HTTP 请求
     * @return HTTP 响应
     */
    public func send(ctx: Context, request: JoyHttpRequest): JoyHttpResponse {
        let authValue = "Basic " + toBase64String((username + ":" + password).toArray())
        request.header(JoyHttpConsts.HEADER_AUTHORIZATION, authValue)
        http.send(ctx, request)
    }
}
