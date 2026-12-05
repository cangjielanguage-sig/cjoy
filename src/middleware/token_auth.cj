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
import cjoy.{JoyMiddlewareHandler, JoyRequestHandlerChain, JoyContext, JoyRequestHandler,
    JoyRequestHandlerFunc, JoyFuncHandler, JoyRequestFilterFunc}
import cjoy.log.macros.*

/**
 * 用于验证令牌的函数类型
 */
public type TokenAuthValidatorFunc = (ctx: JoyContext, token: String) -> Bool

/**
 * 认证函数
 *
 * @param ctx: 上下文
 * @return 如果已认证返回 true，否则返回 false
 */
type AuthFunc = (ctx: JoyContext) -> Bool

/**
 * 预定义令牌验证器
 */
class PredefinedTokenAuthValidator {
    public PredefinedTokenAuthValidator(let tokens: Array<String>) {
    }

    public func validate(_: JoyContext, token: String): Bool {
        this.tokens.contains(token)
    }
}

/**
 * 默认认证失败处理器
 */
class DefaultAuthFailureHandler <: JoyRequestHandler {
    static let INSTANCE = DefaultAuthFailureHandler()

    public func handle(ctx: JoyContext): Unit {
        @JoyLogError("[TokenAuth] auth failed, ${ctx.getClientIP()}, ${ctx.method} ${ctx.url}")
        ctx.status(HttpStatusCode.STATUS_UNAUTHORIZED)
    }
}

/**
 * 令牌认证中间件
 */
public class TokenAuth <: JoyMiddlewareHandler {
    private let _errorHandler: JoyRequestHandler
    private let _successHandler: ?JoyRequestHandler
    private let _filterHandler: ?JoyRequestFilterFunc
    private let _authFunc: AuthFunc

    /**
     * 创建令牌认证中间件
     *
     * @param validator 验证令牌的函数
     * @param lookupKey 令牌提取位置，格式为 "<source>:<name>"，默认 "header:Authorization"
     *       支持 header、query、form、param、cookie 五种来源
     * @param errorHandleFunc 认证失败时执行的处理器，默认返回 401 Unauthorized
     * @param successHandleFunc 认证成功时执行的处理器，默认不执行
     * @param authSchema Authorization 头中的认证方案名，默认 "Bearer"；大小写不敏感，为空时不校验前缀
     * @param filterHandleFunc 返回 true 时跳过认证的过滤器，默认不过滤
     * @throws IllegalArgumentException 当 lookupKey 格式或来源无效时
     */
    public init(validator: TokenAuthValidatorFunc, lookupKey!: String = "header:Authorization",
        errorHandleFunc!: ?JoyRequestHandlerFunc = None, successHandleFunc!: ?JoyRequestHandlerFunc = None,
        authSchema!: String = "Bearer", filterHandleFunc!: ?JoyRequestFilterFunc = None) {
        _errorHandler = if (let Some(h) <- errorHandleFunc) {
            JoyFuncHandler(h)
        } else {
            DefaultAuthFailureHandler.INSTANCE
        }

        _successHandler = if (let Some(h) <- successHandleFunc) {
            JoyFuncHandler(h)
        } else {
            None
        }

        _filterHandler = filterHandleFunc
        _authFunc = createAuthFunc(validator, lookupKey, authSchema)
    }

    /**
     * 使用预定义令牌列表创建令牌认证中间件
     *
     * @param tokens 允许通过的令牌列表
     * @param lookupKey 令牌提取位置，格式同另一构造函数
     * @param errorHandleFunc 认证失败时执行的处理器，默认返回 401 Unauthorized
     * @param successHandleFunc 认证成功时执行的处理器，默认不执行
     * @param authSchema Authorization 头中的认证方案名，默认 "Bearer"
     * @param filterHandleFunc 返回 true 时跳过认证的过滤器，默认不过滤
     */
    public init(tokens: Array<String>, lookupKey!: String = "header:Authorization",
        errorHandleFunc!: ?JoyRequestHandlerFunc = None, successHandleFunc!: ?JoyRequestHandlerFunc = None,
        authSchema!: String = "Bearer", filterHandleFunc!: ?JoyRequestFilterFunc = None) {
        this(PredefinedTokenAuthValidator(tokens).validate, lookupKey: lookupKey, errorHandleFunc: errorHandleFunc,
            successHandleFunc: successHandleFunc, authSchema: authSchema, filterHandleFunc: filterHandleFunc)
    }

    /**
     * 校验请求令牌，成功时调用成功处理器并继续链路，失败时调用失败处理器
     *
     * @param ctx 请求上下文
     * @param chain 请求处理链
     */
    public func handle(ctx: JoyContext, chain: JoyRequestHandlerChain): Unit {
        if (let Some(fn) <- _filterHandler) {
            if (fn(ctx)) {
                chain.next(ctx)
                return
            }
        }

        if (_authFunc(ctx)) {
            _successHandler?.handle(ctx)
            chain.next(ctx)
            return
        } else {
            _errorHandler.handle(ctx)
        }
    }

    /**
     * @throws IllegalArgumentException
     */
    private static func createAuthFunc(validator: TokenAuthValidatorFunc, lookupKey: String, authSchema: String): AuthFunc {
        let sn = lookupKey.split(":")
        if (sn.size != 2) {
            throw IllegalArgumentException("lookupKey format must be <source>:<name>")
        }
        match (sn[0]) {
            case "header" => createHeaderAuthFunc(validator, sn[1], authSchema)
            case "query" | "param" | "form" | "cookie" => createRequestAuthFunc(validator, sn[0], sn[1])
            case _ => throw IllegalArgumentException(
                "lookupKey format must be <source>:<name>, source must be one of [header, query, form, param, cookie]")
        }
    }

    // 从 Authorization 头提取令牌，认证方案名大小写不敏感
    private static func createHeaderAuthFunc(validator: TokenAuthValidatorFunc, name: String,
        authSchema: String): AuthFunc {
        {
            ctx: JoyContext =>
                if (let Some(v) <- ctx.getHeader(name)) {
                    if (!authSchema.isEmpty()) {
                        // HTTP 认证方案名大小写不敏感
                        let prefix = "${authSchema} "
                        if (v.size < prefix.size || v.toAsciiLower()[0..prefix.size] != prefix.toAsciiLower()) {
                            return false
                        }
                        return validator(ctx, v[prefix.size..])
                    }
                    return validator(ctx, v)
                }
                false
        }
    }

    // 从查询参数、表单、请求参数或 Cookie 中提取令牌
    private static func createRequestAuthFunc(validator: TokenAuthValidatorFunc, source: String,
        name: String): AuthFunc {
        {
            ctx: JoyContext =>
                if (let Some(v) <- ctx.getRequestParam(source, name)) {
                    return validator(ctx, v)
                }
                false
        }
    }
}
