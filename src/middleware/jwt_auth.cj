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

import std.time.{DateTime, DateTimeFormat}
import stdx.net.http.{HttpStatusCode, Cookie}
import stdx.crypto.keys.{RSAPrivateKey, RSAPublicKey}
import cjoy.{JoyMiddlewareHandler, JoyRequestHandlerChain, JoyContext, JoyHttpConsts, JoyRequestHandlerFunc}
import cjoy.log.macros.*
import cjoy.jwt.*
import cjoy.json.*
import cjoy.json.macros.*

private const JWT_CTX_KEY: String = "__jwt__"
private const JWT_PAYLOAD_CTX_KEY: String = "__jwt_payload__"

/**
 * 从上下文中获取 JWT 令牌
 *
 * @param ctx 请求上下文
 * @return 已解析的 JWT 令牌字符串，不存在时返回 None
 */
public func getJwt(ctx: JoyContext): ?String {
    ctx.getCtxParam(JWT_CTX_KEY)
}

/**
 * JWT 签名和验证密钥的接口
 */
public interface Jwtkey {
    /**
     * 返回签名和验证密钥
     *
     * @param jwt 待处理的 JWT，可用于按算法选择密钥
     * @return 密钥数组，第 0 项为签名密钥，第 1 项为验证密钥
     */
    func getKeys(jwt: Jwt): Array<Any>
}

/**
 * HMAC (HS256, HS384, HS512) 算法密钥
 */
public class HmacSigningkey <: Jwtkey {
    /**
     * 创建 HMAC 签名密钥
     *
     * @param key HMAC 密钥字节数组
     */
    public HmacSigningkey(let key: Array<Byte>) {
    }

    /**
     * 返回 HMAC 签名与验证密钥（同一密钥）
     *
     * @return 包含两个相同 HMAC 密钥的数组
     */
    public func getKeys(_: Jwt): Array<Any> {
        [key, key]
    }
}

/**
 * RSA (RS256, RS384, RS512) 算法密钥
 */
public class RsaSigningkey <: Jwtkey {
    /**
     * 创建 RSA 签名密钥
     *
     * @param privateKey RSA 私钥，用于签名
     * @param publicKey RSA 公钥，用于验证
     */
    public RsaSigningkey(let privateKey: RSAPrivateKey, let publicKey: RSAPublicKey) {
    }

    /**
     * 返回 RSA 签名与验证密钥
     *
     * @return 第 0 项为私钥，第 1 项为公钥
     */
    public func getKeys(_: Jwt): Array<Any> {
        [privateKey, publicKey]
    }
}

/**
 * JWT 认证中间件
 */
public class JwtAuth <: JoyMiddlewareHandler {
    private let _getTokenFunc: (ctx: JoyContext) -> ?String

    /**
     * 构造 JwtAuth 实例。
     *
     * 创建 JWT 认证中间件
     *
     * @param realm 认证领域名称，用于 WWW-Authenticate 响应头
     * @param signingAlg 签名算法，支持 HS256、HS384、HS512、RS256、RS384、RS512
     * @param keyProvider 提供签名与验证密钥的回调
     * @param authenticator 登录时执行身份认证的回调，需自行设置响应状态；状态非 200 时登录终止
     * @param authorizator 授权回调，在认证成功后调用；默认始终返回 true
     * @param setPayload 登录时向 JWT 添加额外声明的回调；负载未加密，默认不添加
     * @param unauthorized 认证或授权失败时的响应回调，默认写入状态码与 JSON 错误信息（401/403）
     * @param loginResponse 登录成功回调，默认返回 200 及 token、expire
     * @param logoutResponse 登出回调，默认返回 200 及 code
     * @param refreshResponse 刷新成功回调，默认与 loginResponse 相同
     * @param timeout JWT 有效时长，默认 30 分钟
     * @param maxRefresh 允许刷新的时间窗口，默认 0 表示不可刷新；最大有效期不超过 timeout + maxRefresh
     * @param identityKey 身份标识在上下文中的键名，默认 "identity"
     * @param identityHandler 身份提取函数，默认从 JWT 声明中按 identityKey 读取
     * @param tokenLookup 令牌提取位置，格式 "<source>:<name>"，默认 "header:Authorization"；支持 header、query、cookie、param、form
     * @param tokenHeadName Authorization 头中的认证方案名，默认 "Bearer"；大小写不敏感，为空时不校验前缀
     * @param sendCookie 是否将令牌写入 Cookie，默认 false
     * @param cookieMaxAge Cookie 有效期，默认 30 分钟
     * @param cookieSecure Cookie 是否仅限 HTTPS，默认 false
     * @param cookieHttpOnly Cookie 是否禁止 JS 读取，默认 true
     * @param cookieDomain Cookie 域名，默认为空
     * @param cookieName Cookie 名称，默认 "jwt"
     * @param sendAuthorization 是否在解析成功后回写 Authorization 响应头，默认 false
     * @param jwtParserConfig JWT 解析配置；为 None 时使用要求过期时间与签发时间的默认配置
     * @throws IllegalArgumentException 当 tokenLookup 格式或来源无效时
     */
    public JwtAuth(let realm!: String, let signingAlg!: String, let keyProvider!: Jwtkey,
        let authenticator!: JoyRequestHandlerFunc,
        let authorizator!: (ctx: JoyContext, identity: String) -> Bool = defaultAuthorizator,
        let setPayload!: (ctx: JoyContext, jwt: Jwt) -> Unit = defaultPayloadFunc,
        let unauthorized!: (ctx: JoyContext, code: UInt16, message: String) -> Unit = defaultUnauthorized,
        let loginResponse!: (ctx: JoyContext, code: UInt16, token: String, expire: DateTime) -> Unit = defaultLoginResponse,
        let logoutResponse!: (ctx: JoyContext, code: UInt16) -> Unit = defaultLogoutResponse,
        let refreshResponse!: (ctx: JoyContext, code: UInt16, token: String, expire: DateTime) -> Unit = defaultLoginResponse,
        let timeout!: Duration = Duration.minute * 30, let maxRefresh!: Duration = Duration.Zero,
        let identityKey!: String = "identity", var identityHandler!: ?(ctx: JoyContext) -> String = None,
        let tokenLookup!: String = "header:Authorization", let tokenHeadName!: String = "Bearer",
        let sendCookie!: Bool = false, let cookieMaxAge!: Duration = Duration.minute * 30,
        let cookieSecure!: Bool = false, let cookieHttpOnly!: Bool = true, let cookieDomain!: String = "",
        let cookieName!: String = "jwt", let sendAuthorization!: Bool = false,
        let jwtParserConfig!: ?ParserConfig = None) {
        _getTokenFunc = createGetTokenFunc(tokenLookup, tokenHeadName)
        if (this.identityHandler.isNone()) {
            this.identityHandler = {
                ctx: JoyContext =>
                    let claims = ctx.getCtxParam<Claims>(JWT_PAYLOAD_CTX_KEY)
                    claims.getOrThrow().getClaimString(identityKey) ?? ""
            }
        }
    }

    /**
     * @throws IllegalArgumentException
     */
    private static func createGetTokenFunc(tokenLookup: String, tokenHeadName: String): (ctx: JoyContext) -> ?String {
        let sn = tokenLookup.split(":")
        if (sn.size != 2) {
            throw IllegalArgumentException("tokenLookup format must be <source>:<name>")
        }
        match (sn[0]) {
            case "header" => createHeaderTokenFunc(sn[1], tokenHeadName)
            case "query" => {
                ctx: JoyContext => ctx.getQuery(sn[1])
            }
            case "form" => {
                ctx: JoyContext => ctx.getPostForm(sn[1])
            }
            case "param" => {
                ctx: JoyContext => ctx.getParam(sn[1])
            }
            case "cookie" => {
                ctx: JoyContext => ctx.getCookie(sn[1])
            }
            case _ => throw IllegalArgumentException(
                "lookupKey format must be <source>:<name>, source must be one of [header, query, form, param, cookie]")
        }
    }

    // 从 Authorization 头提取令牌，头部方案名大小写不敏感
    private static func createHeaderTokenFunc(name: String, tokenHeadName: String): (ctx: JoyContext) -> ?String {
        {
            ctx: JoyContext =>
                let value = ctx.getHeader(name)
                if (let Some(v) <- value) {
                    if (tokenHeadName != "") {
                        let prefix = "${tokenHeadName} "
                        if (v.size < prefix.size || v.toAsciiLower()[0..prefix.size] != prefix.toAsciiLower()) {
                            return None
                        }
                        return v[prefix.size..]
                    }
                }
                value
        }
    }

    /**
     * 解析并验证 JWT，认证成功后写入身份标识并继续处理链；失败时返回 401 或 403
     *
     * @param ctx 请求上下文
     * @param chain 请求处理链
     */
    public func handle(ctx: JoyContext, chain: JoyRequestHandlerChain): Unit {
        try {
            // 认证：解析并验证令牌
            setClaims(ctx)
            let identifier = identityHandler?(ctx) ?? ""
            if (identifier != "") {
                ctx.setCtxParam(identityKey, identifier)
            }

            // 授权回调
            if (!authorizator(ctx, identifier)) {
                doUnauthorized(ctx, HttpStatusCode.STATUS_FORBIDDEN, "authorizate failed")
                return
            }

            chain.next(ctx)
        } catch (ex: JwtException) {
            doUnauthorized(ctx, HttpStatusCode.STATUS_UNAUTHORIZED, ex.message)
        }
    }

    /**
     * 登录处理器：调用认证回调，认证通过后签发 JWT 并调用登录成功回调
     *
     * @param ctx 请求上下文
     */
    public func loginHandler(ctx: JoyContext): Unit {
        authenticator(ctx)
        if (ctx.respStatus != HttpStatusCode.STATUS_OK) {
            return
        }

        try {
            // 创建令牌
            let jwt = Jwt.create().alg(signingAlg)
            setPayload(ctx, jwt)

            let now = DateTime.now()
            let expire = now.addNanoseconds(timeout.toNanoseconds())
            jwt.claims.expirationTime(expire)
            jwt.claims.issuedAt(now)

            let token = jwt.signWith(this.keyProvider.getKeys(jwt)[0])
            if (sendCookie) {
                let c = Cookie(cookieName, token, maxAge: cookieMaxAge.toSeconds(), domain: cookieDomain, path: "/",
                    secure: cookieSecure, httpOnly: cookieHttpOnly)
                ctx.cookie(c)
            }

            // 登录成功回调
            loginResponse(ctx, HttpStatusCode.STATUS_OK, token, expire)
        } catch (ex: JwtException) {
            doUnauthorized(ctx, HttpStatusCode.STATUS_UNAUTHORIZED, ex.message)
        }
    }

    /**
     * 登出处理器：启用 Cookie 时清除 JWT Cookie，并调用登出回调
     *
     * @param ctx 请求上下文
     */
    public func logoutHandler(ctx: JoyContext): Unit {
        if (sendCookie) {
            // 删除认证 Cookie
            let c = Cookie(cookieName, "", expires: DateTime.UnixEpoch, domain: cookieDomain, path: "/",
                secure: cookieSecure, httpOnly: cookieHttpOnly)
            ctx.cookie(c)
        }

        // 登出回调
        logoutResponse(ctx, HttpStatusCode.STATUS_OK)
    }

    /**
     * 刷新令牌处理器：在原令牌处于刷新窗口内时签发新令牌并调用刷新回调，否则返回 401
     *
     * @param ctx 请求上下文
     */
    public func refreshTokenHandler(ctx: JoyContext): Unit {
        try {
            let origJwt = checkIfTokenExpire(ctx)

            // 创建新令牌
            let jwt = Jwt.create().alg(signingAlg)
            jwt.copyClaims(origJwt)

            let now = DateTime.now()
            let expire = now.addNanoseconds(timeout.toNanoseconds())
            jwt.claims.expirationTime(expire)
            jwt.claims.issuedAt(now)

            let token = jwt.signWith(this.keyProvider.getKeys(jwt)[0])
            if (sendCookie) {
                let c = Cookie(cookieName, token, maxAge: cookieMaxAge.toSeconds(), domain: cookieDomain, path: "/",
                    secure: cookieSecure, httpOnly: cookieHttpOnly)
                ctx.cookie(c)
            }

            // 刷新成功回调
            refreshResponse(ctx, HttpStatusCode.STATUS_OK, token, expire)
        } catch (ex: JwtException) {
            doUnauthorized(ctx, HttpStatusCode.STATUS_UNAUTHORIZED, ex.message)
        }
    }

    private func parseToken(ctx: JoyContext): Jwt {
        let token = _getTokenFunc(ctx).getOrThrow({=> throw JwtException("not found token in reqired field")})
        let jwt = Jwt.parse(token,
            config: jwtParserConfig ?? ParserConfig(expirationRequired: true, issueAtRequired: true))
        if (jwt.headers.alg != signingAlg) {
            throw JwtException("invalid signing algorithm")
        }

        jwt.verifyWith(keyProvider.getKeys(jwt)[1])
        // 校验通过后保存令牌字符串
        ctx.setCtxParam(JWT_CTX_KEY, token)
        jwt
    }

    private func setClaims(ctx: JoyContext): Unit {
        let jwt = parseToken(ctx)
        if (sendAuthorization) {
            if (let Some(t) <- getJwt(ctx)) {
                ctx.header(JoyHttpConsts.HEADER_AUTHORIZATION, "${tokenHeadName} ${t}")
            }
        }

        ctx.setCtxParam(JWT_PAYLOAD_CTX_KEY, jwt.claims)
    }

    private func checkIfTokenExpire(ctx: JoyContext): Jwt {
        let jwt = parseToken(ctx)
        if (let Some(iat) <- jwt.claims.getIssuedAt()) {
            if (iat.value < DateTime.now().addNanoseconds(-maxRefresh.toNanoseconds())) {
                throw JwtException("token is expired")
            }
        } else {
            throw JwtException("token is expired")
        }
        jwt
    }

    private func doUnauthorized(ctx: JoyContext, code: UInt16, message: String): Unit {
        ctx.header(JoyHttpConsts.HEADER_WWW_AUTHENTICATE, "JWT realm=" + realm)
        @JoyLogError("[JwtAuth] auth failed, ${ctx.getClientIP()}, ${ctx.method} ${ctx.url}, ${message}")
        unauthorized(ctx, code, message)
    }
}

func defaultAuthorizator(_: JoyContext, _: String): Bool {
    return true
}

func defaultPayloadFunc(_: JoyContext, _: Jwt): Unit {
}

func defaultUnauthorized(ctx: JoyContext, code: UInt16, message: String): Unit {
    ctx.status(code).json(@ToJson(
        {
            "code": code,
            "message": message
        }
    ))
}

func defaultLoginResponse(ctx: JoyContext, code: UInt16, token: String, expire: DateTime): Unit {
    let df = expire.format(DateTimeFormat.RFC3339)
    ctx
        .status(code)
        .json(
            @ToJson(
                {
                    "code": code,
                    "token": token,
                    "expire": df
                }
        ))
}

func defaultLogoutResponse(ctx: JoyContext, code: UInt16): Unit {
    ctx.status(code).json(@ToJson(
        {
            "code": code
        }
    ))
}
