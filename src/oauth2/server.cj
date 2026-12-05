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

import std.collection.{HashMap, any}
import stdx.net.http.HttpStatusCode
import cjoy.framework.{JoyContext, JoyHttpConsts}
import cjoy.json.*
import cjoy.log.macros.*

/**
 * OAuth2 服务器实现，用于处理授权和令牌请求
 */
public class OAuth2Server {
    /** 服务器配置，可在构造后直接修改 */
    public let cfg: ServerConfig
    /** 钩子函数集合，可在构造后直接替换 */
    public let handlers: OAuth2Handlers
    private let _manager: OAuth2Manager

    /**
     * 创建 OAuth2 服务器
     *
     * @param manager OAuth2 授权管理器
     * @param cfg 服务器配置，默认使用 ServerConfig()
     * @param handlers 钩子函数集合，默认使用 OAuth2Handlers()
     */
    public init(
        manager: OAuth2Manager,
        cfg!: ServerConfig = ServerConfig(),
        handlers!: OAuth2Handlers = OAuth2Handlers()
    ) {
        this.cfg = cfg
        this.handlers = handlers
        _manager = manager
    }

    /**
     * 处理授权 HTTP 请求，可绑定到 `/authorize` 路径
     *
     * @param ctx HTTP 请求上下文
     */
    public func authorizeRequestHandleFunc(ctx: JoyContext): Unit {
        // 保存已解析的请求，后续处理失败时仍可携带重定向地址返回错误
        var parsedReq: ?AuthorizeRequest = None
        try {
            let req = validateAuthorizeRequest(ctx)
            parsedReq = req
            let userId = handlers.userAuthorizationHandleFunc(ctx)
            req.userId = userId
            let scope = handlers.authorizeScopeHandleFunc?(ctx) ?? ""
            if (scope != "") {
                req.scope = scope
            }
            let exp = handlers.accessTokenExpHandleFunc?(ctx) ?? Duration.Zero
            req.accessTokenExp = exp

            let ti = getAuthorizeToken(ctx, req)
            if (req.redirectURI == "") {
                let client = _manager.getClient(req.clientId)
                req.redirectURI = client.domain
            }
            redirect(ctx, req, getAuthorizeData(req.responseType, ti))
        } catch (ex: OAuthException) {
            authorizeReturnError(ctx, parsedReq, ex.errorInfo)
        } catch (ex: Exception) {
            authorizeReturnError(ctx, parsedReq, OAuthErrors.SERVER_ERROR)
        }
    }

    private func authorizeReturnError(ctx: JoyContext, req: ?AuthorizeRequest, err: ErrorInfo) {
        // 即使请求尚未解析成功（req 为 None），也要调用自定义钩子，避免错误被静默吞掉
        if (let Some(h) <- handlers.preRedirectErrorHandleFunc) {
            h(ctx, req, err)
            // 请求未解析成功时钩子可能未设置响应状态，补一个默认错误响应兜底
            if (req.isNone()) {
                redirectError(ctx, None, err)
            }
        } else {
            // 授权错误保持原有的“仅返回错误状态、不重定向”语义；
            // 若传入已解析请求会导致 302 跳转到错误回调地址，破坏既有行为。
            redirectError(ctx, None, err)
        }
    }

    private func redirectError(ctx: JoyContext, req: ?AuthorizeRequest, err: ErrorInfo) {
        let data = buildErrorData(ctx, err, handlers.internalErrorHandleFunc, handlers.responseErrorHandleFunc)
        if (let Some(r) <- req) {
            redirect(ctx, r, data)
        }
    }

    private func redirect(ctx: JoyContext, req: AuthorizeRequest, data: HashMap<String, JsonSerializable>) {
        let uri = getRedirectURI(req, data)
        ctx.header(JoyHttpConsts.HEADER_LOCATION, uri)
        ctx.status(HttpStatusCode.STATUS_FOUND)
    }

    /**
     * 构建重定向地址，具体实现委托给纯函数 buildRedirectURI。
     *
     * @throws OAuthException
     */
    func getRedirectURI(req: AuthorizeRequest, data: HashMap<String, JsonSerializable>): String {
        buildRedirectURI(req, data)
    }

    private func checkResponeType(rt: ResponseType): Bool {
        cfg.allowResponseTypes |> any {it => it == rt}
    }

    private func checkGrantType(gt: GrantType): Bool {
        cfg.allowGrantTypes |> any {it => it == gt}
    }

    private func checkCodeChallengeMethod(ccm: CodeChallengeMethod): Bool {
        cfg.allowedCodeChallengeMethods |> any {it => it == ccm}
    }

    /**
     * @throws OAuthException
     */
    private func validateAuthorizeRequest(ctx: JoyContext): AuthorizeRequest {
        if (!(ctx.method == JoyHttpConsts.METHOD_GET || ctx.method == JoyHttpConsts.METHOD_POST)) {
            @JoyLogError("[OAuth2] invalid request, method(${ctx.method}) is invalid")
            throw OAuthException(OAuthErrors.INVALID_REQ)
        }
        let redirectURI = ctx.getForm(OAuthConsts.PARAM_REDIRECT_URI).getOrThrow {
            =>
                @JoyLogError("[OAuth2] invalid request, redirectURI is not existed")
                OAuthException(OAuthErrors.INVALID_REQ)
        }

        let clientId = validateClientId(ctx)
        let respType = validateResponeType(ctx)
        let cc = validateCodeChange(ctx)
        var ccm = validateCodeChangeMethod(ctx)
        let scope = ctx.getForm(OAuthConsts.PARAM_SCOPE) ?? ""
        let state = ctx.getForm(OAuthConsts.PARAM_STATE) ?? ""

        AuthorizeRequest(responseType: respType, clientId: clientId, scope: scope, redirectURI: redirectURI,
            state: state, codeChallenge: cc, codeChallengeMethod: ccm, userId: "", accessTokenExp: Duration.Zero,
            request: ctx)
    }

    /**
     * @throws OAuthException
     */
    private func validateResponeType(ctx: JoyContext): String {
        let respType = ctx.getForm(OAuthConsts.PARAM_RESPONSE_TYPE).getOrThrow {
            =>
                @JoyLogError("[OAuth2] invalid request, response_type is not existed")
                OAuthException(OAuthErrors.UNSUPPORTED_RESP_TYPE)
        }

        if (!checkResponeType(respType)) {
            @JoyLogError("[OAuth2] unauthorized_client, response type (${respType}) is invalid")
            throw OAuthException(OAuthErrors.UNAUTHORIZED_CLIENT)
        }
        respType
    }

    /**
     * @throws OAuthException
     */
    private func validateCodeChange(ctx: JoyContext): String {
        let cc = ctx.getForm(OAuthConsts.PARAM_CODE_CHALLENGE) ?? ""
        if (cc == "" && cfg.forcePKCE) {
            @JoyLogError("[OAuth2] invalid_request, code_challenge is empty")
            throw OAuthException(OAuthErrors.CODE_CHALLENGE_REQUIRED)
        }
        if (cc != "" && cc.size < 43 || cc.size > 128) {
            @JoyLogError("[OAuth2] invalid_request, code_challenge len (${cc.size}) is invalid")
            throw OAuthException(OAuthErrors.INVALID_CODE_CHALLENGE_LEN)
        }
        cc
    }

    /**
     * @throws OAuthException
     */
    private func validateCodeChangeMethod(ctx: JoyContext): String {
        var ccm = ctx.getForm(OAuthConsts.PARAM_CODE_CHALLENGE_METHOD) ?? ""
        if (ccm == "") {
            ccm = OAuthConsts.CODE_CHALLENGE_PLAIN
        }
        if (ccm != "" && !checkCodeChallengeMethod(ccm)) {
            @JoyLogError("[OAuth2] invalid_request, code_challenge_method l (${ccm}) is invalid")
            throw OAuthException(OAuthErrors.UNSUPPORTED_CODE_CHALLENGE_METHOD)
        }
        ccm
    }

    /**
     * @throws OAuthException
     */
    private func getAuthorizeToken(ctx: JoyContext, req: AuthorizeRequest): TokenInfo {
        let gt = if (req.responseType == OAuthConsts.RESPONSE_TYPE_CODE) {
            OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE
        } else {
            OAuthConsts.GRANT_TYPE_IMPLICIT
        }
        var allowed = handlers.clientAuthorizedHandleFunc?(req.clientId, gt) ?? true
        if (!allowed) {
            @JoyLogError("[OAuth2] client authorized handle return not allowed")
            throw OAuthException(OAuthErrors.UNAUTHORIZED_CLIENT)
        }

        let tgr = TokenGenerateRequest(
            request: ctx,
            clientId: req.clientId,
            userId: req.userId,
            redirectURI: req.redirectURI,
            scope: req.scope,
            accessTokenExp: req.accessTokenExp
        )

        allowed = handlers.clientScopeHandleFunc?(tgr) ?? true
        if (!allowed) {
            throw OAuthException(OAuthErrors.INVALID_SCOPE)
        }
        tgr.codeChallenge = req.codeChallenge
        tgr.codeChallengeMethod = req.codeChallengeMethod

        _manager.generateAuthToken(req.responseType, tgr)
    }

    private func getAuthorizeData(rt: ResponseType, token: TokenInfo): HashMap<String, JsonSerializable> {
        if (rt == OAuthConsts.RESPONSE_TYPE_CODE) {
            HashMap<String, JsonSerializable>([(OAuthConsts.PARAM_CODE, token.code)])
        } else {
            getTokenData(token)
        }
    }

    private func getTokenData(token: TokenInfo): HashMap<String, JsonSerializable> {
        let data = HashMap<String, JsonSerializable>([
            (OAuthConsts.PARAM_ACCESS_TOKEN, token.access),
            (OAuthConsts.PARAM_TOKEN_TYPE, cfg.tokenType),
            (OAuthConsts.PARAM_EXPIRES_IN, token.accessExpiredIn)
        ])
        if (token.scope != "") {
            data[OAuthConsts.PARAM_SCOPE] = token.scope
        }
        if (token.refresh != "") {
            data[OAuthConsts.PARAM_REFRESH_TOKEN] = token.refresh
        }

        let ext = handlers.extensionFieldsHandleFunc?(token) ?? HashMap<String, JsonSerializable>()
        for ((k, v) in ext) {
            if (data.get(k).isNone()) {
                data[k] = v
            }
        }
        data
    }

    /**
     * 处理令牌 HTTP 请求，可绑定到 `/token` 路径
     *
     * @param ctx HTTP 请求上下文
     */
    public func tokenRequestHandleFunc(ctx: JoyContext): Unit {
        try {
            let (gt, tgr) = validateTokenRequest(ctx)
            let ti = getAccessToken(ctx, gt, tgr)
            tokenReturn(ctx, getTokenData(ti))
        } catch (ex: OAuthException) {
            tokenReturnError(ctx, ex.errorInfo)
        } catch (ex: Exception) {
            tokenReturnError(ctx, OAuthErrors.SERVER_ERROR)
        }
    }
    /**
     * @throws OAuthException
     */
    private func validateTokenRequest(ctx: JoyContext): (String, TokenGenerateRequest) {
        @JoyLogDebug("[OAuth2] form=${ctx.httpContext.request.form.toEncodeString()}")
        if (!(ctx.method == JoyHttpConsts.METHOD_POST || cfg.allowGetAccessRequest && ctx.method == JoyHttpConsts
            .METHOD_GET)) {
            @JoyLogError("[OAuth2] invalid_request, method (${ctx.method}) is invalid")
            throw OAuthException(OAuthErrors.INVALID_REQ)
        }
        let gt = ctx.getForm(OAuthConsts.PARAM_GRANT_TYPE).getOrThrow {
            =>
                @JoyLogError("[OAuth2] invalid_request, grant_type is not existed")
                OAuthException(OAuthErrors.UNSUPPORTED_GRANT_TYPE)
        }

        let (clientId, clientSecret) = handlers.clientInfoHandleFunc(ctx)
        // @JoyLogDebug("[OAuth2] client info: ${clientId}, ${clientSecret}")
        let tgr = TokenGenerateRequest(
            request: ctx,
            clientId: clientId,
            clientSecret: clientSecret
        )
        match (gt) {
            case "authorization_code" => validateAuthorizationCode(tgr, ctx)
            case "password" => validatePassword(tgr, ctx)
            case "client_credentials" => validateClientCredentials(tgr, ctx)
            case "refresh_token" => validateRefreshToken(tgr, ctx)
            case _ =>
                @JoyLogError("[OAuth2] unsupported_grant_type, invalid grant type ${gt}")
                throw OAuthException(OAuthErrors.UNSUPPORTED_GRANT_TYPE)
        }

        (gt, tgr)
    }

    /**
     * @throws OAuthException
     */
    private func validateAuthorizationCode(tgr: TokenGenerateRequest, ctx: JoyContext): Unit {
        tgr.redirectURI = ctx.getForm(OAuthConsts.PARAM_REDIRECT_URI) ?? ""
        tgr.code = ctx.getForm(OAuthConsts.PARAM_CODE) ?? ""
        if (tgr.redirectURI == "" || tgr.code == "") {
            @JoyLogError("[OAuth2] invalid request, redirectURI or code is empty")
            throw OAuthException(OAuthErrors.INVALID_REQ)
        }
        tgr.codeVerifier = ctx.getForm(OAuthConsts.PARAM_CODE_VERIFIER) ?? ""
        if (tgr.codeVerifier == "" && cfg.forcePKCE) {
            @JoyLogError("[OAuth2] invalid request, code verifier is empty")
            throw OAuthException(OAuthErrors.INVALID_REQ)
        }
    }

    /**
     * @throws OAuthException
     */
    private func validatePassword(tgr: TokenGenerateRequest, ctx: JoyContext): Unit {
        tgr.scope = ctx.getForm(OAuthConsts.PARAM_SCOPE) ?? ""
        let username = ctx.getForm(OAuthConsts.PARAM_USERNAME) ?? ""
        let pwd = ctx.getForm(OAuthConsts.PARAM_PASSWORD) ?? ""
        if (pwd == "" || username == "") {
            @JoyLogError("[OAuth2] invalid request, username or password is empty")
            throw OAuthException(OAuthErrors.INVALID_REQ)
        }

        let userId = handlers.passwordAuthorizationHandleFunc(ctx, tgr.clientId, username, pwd)
        if (userId == "") {
            @JoyLogError("[OAuth2] invalid grant, PasswordAuthorizationHandleFunc return user_id empty")
            throw OAuthException(OAuthErrors.INVALID_GRANT)
        }
        tgr.userId = userId
    }

    private func validateClientCredentials(tgr: TokenGenerateRequest, ctx: JoyContext): Unit {
        tgr.scope = ctx.getForm(OAuthConsts.PARAM_SCOPE) ?? ""
    }

    private func validateRefreshToken(tgr: TokenGenerateRequest, ctx: JoyContext): Unit {
        tgr.refresh = handlers.refreshTokenResolveHandleFunc(ctx)
        tgr.scope = ctx.getForm(OAuthConsts.PARAM_SCOPE) ?? ""
    }

    /**
     * @throws OAuthException
     */
    private func getAccessToken(_: JoyContext, gt: GrantType, tgr: TokenGenerateRequest): TokenInfo {
        if (!checkGrantType(gt)) {
            @JoyLogError("[OAuth2] unauthorized_client, invalid grant type ${gt}")
            throw OAuthException(OAuthErrors.UNAUTHORIZED_CLIENT)
        }

        var allowed = handlers.clientAuthorizedHandleFunc?(tgr.clientId, gt) ?? true
        if (!allowed) {
            @JoyLogError("[OAuth2] unauthorized_client, client authorized handle return not allowed")
            throw OAuthException(OAuthErrors.UNAUTHORIZED_CLIENT)
        }

        match (gt) {
            case "authorization_code" => return _manager.generateAccessToken(gt, tgr)
            case "password" | "client_credentials" =>
                allowed = handlers.clientScopeHandleFunc?(tgr) ?? true
                if (!allowed) {
                    @JoyLogError("[OAuth2] invalid scope, ClientScopeHandleFunc return not allowed")
                    throw OAuthException(OAuthErrors.INVALID_SCOPE)
                }
                return _manager.generateAccessToken(gt, tgr)
            case "refresh_token" =>
                if (let Some(scopeFn) <- handlers.refreshingScopeHandleFunc && tgr.scope != "") {
                    let rti = _manager.loadRefreshToken(tgr.refresh)
                    allowed = scopeFn(tgr, rti.scope)
                    if (!allowed) {
                        @JoyLogError("[OAuth2] invalid scope, RefreshingScopeHandleFunc return not allowed")
                        throw OAuthException(OAuthErrors.INVALID_SCOPE)
                    }
                }
                if (let Some(validationFn) <- handlers.refreshingValidationHandleFunc) {
                    let rti = _manager.loadRefreshToken(tgr.refresh)
                    allowed = validationFn(rti)
                    if (!allowed) {
                        @JoyLogError("[OAuth2] invalid refresh_token, RefreshingValidationHandleFunc return not allowed")
                        throw OAuthException(OAuthErrors.INVALID_REFRESH_TOKEN)
                    }
                    return _manager.refreshAccessToken(tgr)
                }
                return _manager.refreshAccessToken(tgr)
            case _ =>
                @JoyLogError("[OAuth2] unsupported_grant_type, invalid grant type ${gt}")
                throw OAuthException(OAuthErrors.UNSUPPORTED_GRANT_TYPE)
        }
    }

    private func tokenReturn(ctx: JoyContext, data: HashMap<String, JsonSerializable>): Unit {
        if (let Some(fn) <- handlers.responseTokenHandleFunc) {
            fn(ctx, data)
            return
        }

        ctx.header(JoyHttpConsts.HEADER_CACHE_CONTROL, OAuthConsts.CACHE_NO_STORE)
        ctx.header(JoyHttpConsts.HEADER_PRAGMA, OAuthConsts.CACHE_NO_CACHE)
        ctx.json(data)
    }

    private func tokenReturnError(ctx: JoyContext, ei: ErrorInfo) {
        let data = buildErrorData(ctx, ei, handlers.internalErrorHandleFunc, handlers.responseErrorHandleFunc)
        tokenReturn(ctx, data)
    }

    /**
     * 验证持有者令牌
     *
     * @param ctx HTTP 请求上下文
     * @return 令牌信息
     * @throws OAuthException 如果令牌不存在或无效
     */
    public func validateBearerToken(ctx: JoyContext): TokenInfo {
        let access = handlers.accessTokenResolveHandleFunc(ctx)
        if (access.isEmpty()) {
            @JoyLogError("[OAuth2] validate bearer token failed, the access token is empty")
            throw OAuthException(OAuthErrors.INVALID_ACCESS_TOKEN)
        }
        _manager.loadAccessToken(access)
    }
}
