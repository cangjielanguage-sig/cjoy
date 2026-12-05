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

import stdx.net.http.HttpStatusCode
import cjoy.{JoyMiddlewareHandler, JoyRequestHandlerChain, JoyContext, JoyHttpConsts}

/**
 * 规范化 Host：仅剥离真正表示端口的后缀，IPv6 字面量保留到 ']'
 *
 * @param value 原始 Host 字符串
 * @return 规范化后的小写 Host
 */
func normalizeHost(value: String): String {
    let h = value.trimAscii().toAsciiLower()
    if (h.startsWith("[")) {
        // IPv6 字面量内的冒号不是端口分隔符，仅忽略 ']' 之后的可选端口
        if (let Some(pos) <- h.indexOf(b']')) {
            return h[..(pos + 1)]
        }
        return h
    }
    if (let Some(pos) <- h.lastIndexOf(b':')) {
        let port = h[(pos + 1)..]
        var isPort = port.size > 0
        for (b in port.toArray()) {
            if (b < b'0' || b > b'9') {
                isPort = false
                break
            }
        }
        if (isPort) {
            return h[..pos]
        }
    }
    h
}

/**
 * 判断请求 Host 是否在允许列表中，列表项与请求 Host 使用相同规则规范化
 *
 * @param hostHeader 请求 Host 头
 * @param allowedHosts 允许的主机名列表
 * @return 允许返回 true，否则返回 false
 */
func isHostAllowed(hostHeader: String, allowedHosts: Array<String>): Bool {
    let host = normalizeHost(hostHeader)
    for (h in allowedHosts) {
        if (normalizeHost(h) == host) {
            return true
        }
    }
    false
}

/**
 * 设置安全 HTTP 头部的安全中间件
 */
public class Security <: JoyMiddlewareHandler {
    /**
     * 构造 Security 实例
     *
     * @param allowedHosts 允许的完全限定域名列表。默认为空列表，允许任何主机名
     * @param frameDeny 如果设为 true，添加 X-Frame-Options 头，值为 DENY。默认为 false
     * @param customFrameOptionsValue 允许使用自定义值设置 X-Frame-Options 头。覆盖 FrameDeny 选项
     * @param contentTypeNosniff 如果为 true，添加 X-Content-Type-Options 头，值为 nosniff。默认为 false
     * @param browserXssFilter 如果为 true，添加 X-XSS-Protection 头，值为 1; mode=block。默认为 false
     * @param contentSecurityPolicy 允许使用自定义值设置 Content-Security-Policy 头。默认为 ""
     * @param referrerPolicy HTTP 头 "Referrer-Policy" 控制发送的引用来源信息
     * @param ieNoOpen 防止 Internet Explorer 在站点上下文中执行下载
     * @param featurePolicy 新头，允许站点控制哪些功能和 API 可以在浏览器中使用
     */
    public Security(
        // 允许的完全限定域名列表，默认为空（允许任意主机名）
        let allowedHosts!: Array<String> = [],
        // 为 true 时添加 X-Frame-Options: DENY，默认 false
        let frameDeny!: Bool = false,
        // 自定义 X-Frame-Options 值，覆盖 frameDeny
        let customFrameOptionsValue!: String = "",
        // 为 true 时添加 X-Content-Type-Options: nosniff，默认 false
        let contentTypeNosniff!: Bool = false,
        // 为 true 时添加 X-XSS-Protection: 1; mode=block，默认 false
        let browserXssFilter!: Bool = false,
        // 自定义 Content-Security-Policy 值，默认为空（不添加）
        let contentSecurityPolicy!: String = "",
        // 自定义 Referrer-Policy 值，默认为空（不添加）
        let referrerPolicy!: String = "",
        // 为 true 时添加 X-Download-Options: noopen，防止 IE 在站点上下文执行下载
        let ieNoOpen!: Bool = false,
        // 自定义 Feature-Policy 值，默认为空（不添加）
        let featurePolicy!: String = "") {
    }

    /**
     * 校验 Host 并写入各项安全响应头，Host 不在允许列表时返回 403
     *
     * @param ctx 请求上下文
     * @param chain 请求处理链
     */
    public func handle(ctx: JoyContext, chain: JoyRequestHandlerChain): Unit {
        if (!checkAllowHosts(ctx)) {
            ctx.status(HttpStatusCode.STATUS_FORBIDDEN)
            return
        }

        // Frame Options header.
        if (!customFrameOptionsValue.isEmpty()) {
            ctx.header(JoyHttpConsts.HEADER_X_FRAME_OPTIONS, customFrameOptionsValue)
        } else if (frameDeny) {
            ctx.header(JoyHttpConsts.HEADER_X_FRAME_OPTIONS, "DENY")
        }

        // Content Type Options header.
        if (contentTypeNosniff) {
            ctx.header(JoyHttpConsts.HEADER_X_CONTENT_TYPE_OPTIONS, "nosniff")
        }

        //  XSS Protection header.
        if (browserXssFilter) {
            ctx.header(JoyHttpConsts.HEADER_X_XSS_PROTECTION, "1; mode=block")
        }

        //  Content Security Policy header.
        if (!contentSecurityPolicy.isEmpty()) {
            ctx.header(JoyHttpConsts.HEADER_CONTENT_SECURITY_POLICY, contentSecurityPolicy)
        }

        //  referrerPolicy header
        if (!referrerPolicy.isEmpty()) {
            ctx.header(JoyHttpConsts.HEADER_REFERRER_POLICY, referrerPolicy)
        }

        //  X-Download-Options header.
        if (ieNoOpen) {
            ctx.header(JoyHttpConsts.HEADER_X_DOWNLOAD_OPTIONS, "noopen")
        }

        //  featurePolicy header
        if (!featurePolicy.isEmpty()) {
            ctx.header("Feature-Policy", featurePolicy)
        }

        chain.next(ctx)
    }

    private func checkAllowHosts(ctx: JoyContext): Bool {
        if (allowedHosts.isEmpty()) {
            return true
        }

        // 普通 HTTP/1.1 请求的 URL 由 request-target 构造，不含 host，必须从 Host 头读取
        let hostHeader = ctx.getHeader(JoyHttpConsts.HEADER_HOST) ?? return false
        return isHostAllowed(hostHeader, allowedHosts)
    }
}
