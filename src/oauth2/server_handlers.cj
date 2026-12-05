/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.oauth2

import cjoy.framework.JoyContext

/**
 * 默认用户授权函数，始终拒绝授权
 *
 * @param ctx HTTP 上下文
 * @return 不会返回，始终抛出异常
 * @throws OAuthException 始终抛出 ACCESS_DENIED 错误
 */
func defaultUserAuthorizationHandleFunc(_: JoyContext): String {
    throw OAuthException(OAuthErrors.ACCESS_DENIED)
}

/**
 * 默认密码授权函数，始终拒绝授权
 *
 * @param ctx HTTP 上下文
 * @param clientId 客户端 ID
 * @param username 用户名
 * @param password 密码
 * @return 不会返回，始终抛出异常
 * @throws OAuthException 始终抛出 ACCESS_DENIED 错误
 */
func defaultPasswordAuthorizationHandleFunc(_: JoyContext, _: String, _: String, _: String): String {
    throw OAuthException(OAuthErrors.ACCESS_DENIED)
}

/**
 * OAuth2 钩子函数集合。
 *
 * 所有字段均可直接赋值替换，也可以在构造时通过具名参数一次性注入；
 * 未指定的字段使用与 OAuth2Server 原有默认行为一致的实现。
 */
public class OAuth2Handlers {
    /**
     * 创建钩子函数集合
     *
     * @param clientInfoHandleFunc 获取客户端信息的函数
     * @param userAuthorizationHandleFunc 获取用户 ID 的函数
     * @param passwordAuthorizationHandleFunc 校验用户名密码的函数
     * @param responseErrorHandleFunc 处理错误响应的函数
     * @param internalErrorHandleFunc 处理内部错误的函数
     * @param accessTokenResolveHandleFunc 解析访问令牌的函数
     * @param refreshTokenResolveHandleFunc 解析刷新令牌的函数
     * @param clientAuthorizedHandleFunc 检查客户端是否被授权的函数，可选
     * @param clientScopeHandleFunc 检查客户端范围的函数，可选
     * @param refreshingValidationHandleFunc 校验刷新令牌的函数，可选
     * @param preRedirectErrorHandleFunc 重定向前错误处理函数，可选
     * @param extensionFieldsHandleFunc 添加令牌响应扩展字段的函数，可选
     * @param accessTokenExpHandleFunc 设置访问令牌过期时间的函数，可选
     * @param authorizeScopeHandleFunc 设置授权范围的函数，可选
     * @param responseTokenHandleFunc 处理令牌响应的函数，可选
     * @param refreshingScopeHandleFunc 校验刷新范围的函数，可选
     */
    public OAuth2Handlers(
        public var clientInfoHandleFunc!: ClientInfoHandleFunc = clientBasicHandleFunc,
        public var userAuthorizationHandleFunc!: UserAuthorizationHandleFunc = defaultUserAuthorizationHandleFunc,
        public var passwordAuthorizationHandleFunc!: PasswordAuthorizationHandleFunc = defaultPasswordAuthorizationHandleFunc,
        public var responseErrorHandleFunc!: ResponseErrorHandleFunc = defaultResponseErrorHandleFunc,
        public var internalErrorHandleFunc!: InternalErrorHandleFunc = defaultInternalErrorHandleFunc,
        public var accessTokenResolveHandleFunc!: AccessTokenResolveHandleFunc = accessTokenDefaultResolveHandleFunc,
        public var refreshTokenResolveHandleFunc!: RefreshTokenResolveHandleFunc = refreshTokenFormResolveHandleFunc,
        public var clientAuthorizedHandleFunc!: ?ClientAuthorizedHandleFunc = None,
        public var clientScopeHandleFunc!: ?ClientScopeHandleFunc = None,
        public var refreshingValidationHandleFunc!: ?RefreshingValidationHandleFunc = None,
        public var preRedirectErrorHandleFunc!: ?PreRedirectErrorHandleFunc = None,
        public var extensionFieldsHandleFunc!: ?ExtensionFieldsHandleFunc = None,
        public var accessTokenExpHandleFunc!: ?AccessTokenExpHandleFunc = None,
        public var authorizeScopeHandleFunc!: ?AuthorizeScopeHandleFunc = None,
        public var responseTokenHandleFunc!: ?ResponseTokenHandleFunc = None,
        public var refreshingScopeHandleFunc!: ?RefreshingScopeHandleFunc = None
    ) {}
}
