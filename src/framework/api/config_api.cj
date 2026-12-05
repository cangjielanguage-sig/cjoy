/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */


package cjoy.framework.api

/**
 * CJoy Web 服务器的配置选项
 */
public class JoyConfig {
    /**
     * 使用默认值或指定值创建 JoyConfig 实例
     *
     * @param remoteIPHeaders 用于检查真实客户端 IP 的头部名称列表（例如 "X-Forwarded-For"）
     * @param enableDebugLog 启用调试日志（已弃用，请使用 JoyLoggerFactory）
     * @param caseInsensitive 路由匹配是否大小写不敏感（默认 false，即区分大小写）
     * @param escapeAddedRoutes 是否对路由模式中的特殊字符进行转义
     * @param notFoundHandler 404 Not Found 响应的处理器
     * @param methodNotAllowedHandler 405 Method Not Allowed 响应的处理器
     * @param maxRequestBodySize 最大请求体大小，单位为字节（默认：32MB）
     */
    public JoyConfig(
        public let remoteIPHeaders!: Array<String> = [],
        @Deprecated["Use JoyLoggerFactory", since: "v0.90.0"] public var enableDebugLog!: Bool = true,
        public let caseInsensitive!: Bool = false,
        public let escapeAddedRoutes!: Bool = false,
        public var notFoundHandler!: JoyRequestHandler = JoyNotFoundHandler(),
        public var methodNotAllowedHandler!: JoyRequestHandler = JoyMethodNotAllowedHandler(),
        public let maxRequestBodySize!: Int = 32 * 1024 * 1024
    ) {}
}
