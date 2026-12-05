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

import std.collection.HashMap
import std.time.DateTime
import std.crypto.digest.digest
import stdx.crypto.digest.SHA256
import cjoy.json.*
import cjoy.json.macros.*
import cjoy.framework.JoyContext
import cjoy.utils.{rawBase64URLEncode, constantTimeEqual}

/**
 * TokenBody 表示调用 /token 路径时返回的基础令牌信息
 */
@Json
public class TokenBody {
    @JsonField[name = "token_type"]
    public var tokenType: String = ""
    @JsonField[name = "access_token"]
    public var accessToken: String = ""
    @JsonField[name = "refresh_token"]
    public var refreshToken: String = ""
    @JsonField[name = "code"]
    public var code: String = ""
    @JsonField[name = "expires_in"]
    public var expiresIn: Int = 0
}

/**
 * TokenInfo 表示令牌信息
 */
@Json
public class TokenInfo {
    public var clientId: String = ""
    public var userId: String = ""
    public var redirectURI: String = ""
    public var scope: String = ""

    public var code: String = ""
    public var codeChallenge: String = ""
    public var codeChallengeMethod: String = ""
    public var codeCreateAt: DateTime = DateTime.now()
    public var codeExpiredIn: Int = 0

    public var access: String = ""
    public var accessCreateAt: DateTime = DateTime.now()
    public var accessExpiredIn: Int = 0

    public var refresh: String = ""
    public var refreshCreateAt: DateTime = DateTime.now()
    public var refreshExpiredIn: Int = 0
    public var extension: HashMap<String, String> = HashMap()
}

/**
 * ClientInfo 表示客户端信息
 */
@Json
public class ClientInfo {
    public var id: String = ""
    public var secret: String = ""
    public var domain: String = ""
    public var isPublic: Bool = false
    public var userId: String = ""
}

/**
 * GenerateBasic 为生成令牌数据提供基础
 */
public class GenerateBasic {
    /**
     * 构造 GenerateBasic 实例
     *
     * @param client 客户端信息
     * @param userId 用户 ID
     * @param createAt 令牌创建时间
     * @param tokenInfo 令牌信息
     * @param request HTTP 请求上下文
     */
    public GenerateBasic(
        public let client!: ClientInfo,
        public let userId!: String,
        public let createAt!: DateTime,
        public let tokenInfo!: TokenInfo,
        public let request!: JoyContext
    ) {
    }
}

/**
 * TokenGenerateRequest 为令牌生成提供参数
 */
public class TokenGenerateRequest {
    /**
     * 构造 TokenGenerateRequest 实例
     *
     * @param request HTTP 请求上下文
     * @param clientId 客户端 ID
     * @param clientSecret 客户端密钥
     * @param userId 用户 ID
     * @param redirectURI 重定向 URI
     * @param scope 授权范围
     * @param code 授权码
     * @param codeChallenge PKCE 的代码挑战
     * @param codeChallengeMethod PKCE 的代码挑战方法
     * @param refresh 刷新令牌
     * @param codeVerifier PKCE 的代码验证器
     * @param accessTokenExp 访问令牌过期持续时间
     */
    public TokenGenerateRequest(
        public let request!: JoyContext,
        public let clientId!: String = "",
        public var clientSecret!: String = "",
        public var userId!: String = "",
        public var redirectURI!: String = "",
        public var scope!: String = "",
        public var code!: String = "",
        public var codeChallenge!: String = "",
        public var codeChallengeMethod!: CodeChallengeMethod = "",
        public var refresh!: String = "",
        public var codeVerifier!: String = "",
        public var accessTokenExp!: Duration = Duration.Zero
    ) {}
}

/**
 * 授权配置参数
 */
public class GrantConfig {
    /**
     * 创建授权配置
     *
     * @param accessTokenExp 访问令牌过期时间，0 表示永不过期
     * @param refreshTokenExp 刷新令牌过期时间，0 表示永不过期
     * @param isGenerateRefresh 是否生成刷新令牌
     */
    public GrantConfig(
        public let accessTokenExp: Duration,
        public let refreshTokenExp: Duration,
        public let isGenerateRefresh: Bool
    ) {
    }

    /** 授权码有效期，10 分钟 */
    public static let CODE_EXP = Duration.minute * 10
    /** 授权码模式的令牌配置：访问令牌 2 小时、刷新令牌 72 小时、生成刷新令牌 */
    public static let AUTHORIZE_CODE_TOKEN_CFG = GrantConfig(Duration.hour * 2, Duration.hour * 24 * 3, true)
    /** 隐式模式的令牌配置：访问令牌 1 小时、不生成刷新令牌 */
    public static let IMPLICIT_CODE_TOKEN_CFG = GrantConfig(Duration.hour * 1, Duration.Zero, false)
    /** 密码模式的令牌配置：访问令牌 2 小时、刷新令牌 7 天、生成刷新令牌 */
    public static let PASSWOD_CODE_TOKEN_CFG = GrantConfig(Duration.hour * 2, Duration.hour * 24 * 7, true)
    /** 客户端模式的令牌配置：访问令牌 2 小时、不生成刷新令牌 */
    public static let CLIENT_CODE_TOKEN_CFG = GrantConfig(Duration.hour * 2, Duration.Zero, false)
    /** 刷新模式的令牌配置：不重新生成有效期，移除旧的访问与刷新令牌 */
    public static let REFRESH_CODE_TOKEN_CFG = RefreshingConfig(Duration.Zero, Duration.Zero, true, false, true, true)
}

/**
 * 刷新令牌配置
 */
public class RefreshingConfig {
    /**
     * 创建刷新令牌配置
     *
     * @param accessTokenExp 访问令牌过期时间，0 表示永不过期
     * @param refreshTokenExp 刷新令牌过期时间，0 表示永不过期
     * @param isGenerateRefresh 是否生成刷新令牌
     * @param isResetRefreshTime 是否重置刷新令牌创建时间
     * @param isRemoveAccess 是否移除旧访问令牌
     * @param isRemoveRefreshing 是否移除旧刷新令牌
     */
    public RefreshingConfig(
        public let accessTokenExp: Duration,
        public let refreshTokenExp: Duration,
        public let isGenerateRefresh: Bool,
        public let isResetRefreshTime: Bool,
        public let isRemoveAccess: Bool,
        public let isRemoveRefreshing: Bool
    ) {
    }
}

/**
 * 服务器配置参数
 */
public class ServerConfig {
    /**
     * 创建服务器配置
     *
     * @param tokenType 令牌类型，默认 "Bearer"
     * @param allowGetAccessRequest 是否允许通过 GET 请求传递访问令牌，默认 false
     * @param allowResponseTypes 允许的响应类型，默认 code 与 token
     * @param allowGrantTypes 允许的授权模式，默认授权码、密码、客户端凭证与刷新令牌
     * @param allowedCodeChallengeMethods 允许的 PKCE 挑战方法，默认 S256 与 plain
     * @param forcePKCE 是否强制要求 PKCE，默认 false
     */
    public ServerConfig(
        public var tokenType!: String = OAuthConsts.DEFAULT_TOKEN_TYPE,
        public var allowGetAccessRequest!: Bool = false,
        public var allowResponseTypes!: Array<ResponseType> = [OAuthConsts.RESPONSE_TYPE_TOKEN, OAuthConsts.RESPONSE_TYPE_CODE],
        public var allowGrantTypes!: Array<GrantType> = [OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE,
            OAuthConsts.GRANT_TYPE_PASSWORD_CREDENTIALS, OAuthConsts.GRANT_TYPE_CLIENT_CREDENTIALS,
            OAuthConsts.GRANT_TYPE_REFRESHING],
        public var allowedCodeChallengeMethods!: Array<CodeChallengeMethod> = [OAuthConsts.CODE_CHALLENGE_S256,
            OAuthConsts.CODE_CHALLENGE_PLAIN],
        public var forcePKCE!: Bool = false
    ) {
    }
}

/**
 * 授权请求
 */
public class AuthorizeRequest {
    /**
     * 创建授权请求
     *
     * @param responseType 响应类型
     * @param clientId 客户端 ID
     * @param scope 授权范围
     * @param redirectURI 重定向 URI
     * @param state 客户端状态值
     * @param userId 用户 ID
     * @param codeChallenge PKCE 代码挑战
     * @param codeChallengeMethod PKCE 代码挑战方法
     * @param accessTokenExp 访问令牌过期时间
     * @param request HTTP 请求上下文
     */
    public AuthorizeRequest(
        let responseType!: ResponseType,
        let clientId!: String,
        var scope!: String,
        var redirectURI!: String,
        var state!: String,
        var userId!: String,
        var codeChallenge!: String,
        var codeChallengeMethod!: CodeChallengeMethod,
        var accessTokenExp!: Duration,
        var request!: JoyContext
    ) {
    }
}

/**
 * PKCE 方法
 */
public type CodeChallengeMethod = String

extend CodeChallengeMethod {
    /**
     * 验证 PKCE 代码挑战
     *
     * @param cc 代码挑战
     * @param ver 代码验证器
     * @return 如果有效返回 true，否则返回 false
     */
    public func validate(cc: String, ver: String): Bool {
        match (this) {
            case "plain" => constantTimeEqual(cc, ver)
            case "S256" =>
                let bs = digest(SHA256(), ver.toArray())
                let a = rawBase64URLEncode(bs)
                let b = cc.trimEnd("=")
                constantTimeEqual(a, b)
            case _ => false
        }
    }
}

/**
 * 授权模式
 */
public type GrantType = String

/**
 * OAuth2 响应类型
 */
public type ResponseType = String

/**
 * OAuth2 常量
 */
public struct OAuthConsts {
    // CodeChallengeMethod
    public static const CODE_CHALLENGE_PLAIN: CodeChallengeMethod = "plain"
    public static const CODE_CHALLENGE_S256: CodeChallengeMethod = "S256"

    // GrantType
    public static const GRANT_TYPE_AUTHORIZATION_CODE: GrantType = "authorization_code"
    public static const GRANT_TYPE_PASSWORD_CREDENTIALS: GrantType = "password"
    public static const GRANT_TYPE_CLIENT_CREDENTIALS: GrantType = "client_credentials"
    public static const GRANT_TYPE_REFRESHING: GrantType = "refresh_token"
    public static const GRANT_TYPE_IMPLICIT: GrantType = "__implicit"

    // ResponseType
    public static const RESPONSE_TYPE_CODE: ResponseType = "code"
    public static const RESPONSE_TYPE_TOKEN: ResponseType = "token"

    // 请求表单参数名
    public static const PARAM_CLIENT_ID: String = "client_id"
    public static const PARAM_CLIENT_SECRET: String = "client_secret"
    public static const PARAM_RESPONSE_TYPE: String = "response_type"
    public static const PARAM_REDIRECT_URI: String = "redirect_uri"
    public static const PARAM_SCOPE: String = "scope"
    public static const PARAM_STATE: String = "state"
    public static const PARAM_CODE_CHALLENGE: String = "code_challenge"
    public static const PARAM_CODE_CHALLENGE_METHOD: String = "code_challenge_method"
    public static const PARAM_GRANT_TYPE: String = "grant_type"
    public static const PARAM_CODE: String = "code"
    public static const PARAM_CODE_VERIFIER: String = "code_verifier"
    public static const PARAM_USERNAME: String = "username"
    public static const PARAM_PASSWORD: String = "password"
    public static const PARAM_REFRESH_TOKEN: String = "refresh_token"
    public static const PARAM_ACCESS_TOKEN: String = "access_token"

    // 令牌存储类型标记
    public static const TOKEN_TYPE_CODE: String = "code"
    public static const TOKEN_TYPE_ACCESS: String = "access"
    public static const TOKEN_TYPE_REFRESH: String = "refresh"

    // 默认令牌类型及 Authorization 头前缀
    public static const DEFAULT_TOKEN_TYPE: String = "Bearer"
    public static const PREFIX_BEARER: String = "bearer "

    // 令牌响应字段名
    public static const PARAM_TOKEN_TYPE: String = "token_type"
    public static const PARAM_EXPIRES_IN: String = "expires_in"

    // 响应缓存头值
    public static const CACHE_NO_STORE: String = "no-store"
    public static const CACHE_NO_CACHE: String = "no-cache"

    // 错误响应字段名
    public static const PARAM_ERROR: String = "error"
    public static const PARAM_ERROR_DESCRIPTION: String = "error_description"
    public static const PARAM_ERROR_URI: String = "error_uri"
}
