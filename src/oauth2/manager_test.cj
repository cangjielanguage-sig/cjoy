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

import std.unittest.mock.*
import std.unittest.mock.mockmacro.*
import std.sync.AtomicBool
import stdx.encoding.json.stream.JsonSerializable
import stdx.encoding.url.URL
import std.collection.HashMap
import std.time.DateTime
import cjoy.utils.constantTimeEqual
import cjoy.framework.*

class AcceptPwVerifier <: ClientPasswordVerifier {
    public func verifyPassword(client: ClientInfo, pwd: String): Bool {
        pwd == "pw"
    }
}

class SimpleTokenStore <: TokenStore {
    let data = HashMap<String, TokenInfo>()
    public func create(tokenInfo: TokenInfo): Unit {
        if (tokenInfo.code != "") { data[tokenInfo.code] = tokenInfo }
        if (tokenInfo.access != "") { data[tokenInfo.access] = tokenInfo }
        if (tokenInfo.refresh != "") { data[tokenInfo.refresh] = tokenInfo }
    }
    public func removeByCode(code: String): Unit { data.remove(code) }
    public func removeByAccess(access: String): Unit { data.remove(access) }
    public func removeByRefresh(refresh: String): Unit { data.remove(refresh) }
    public func getByCode(code: String): ?TokenInfo { data.get(code) }
    public func getByAccess(access: String): ?TokenInfo { data.get(access) }
    public func getByRefresh(refresh: String): ?TokenInfo { data.get(refresh) }
}

@Test
public class DefaultOAuth2ManagerTestCaseSuit {
    func createManager(): OAuth2Manager {
        let clientStore = MemoryClientStore()
        clientStore.add(ClientInfo(id: "1", secret: "11", domain: "http://localhost"))
        let manager = DefaultOAuth2Manager(clientStore: clientStore)
        manager
    }

    /**
     * 测试 OAuth2 管理器基础 API - 验证客户端查询、授权码生成、访问令牌生成、刷新令牌等核心功能
     */
    @TestCase
    public func testBaseApi() {
        let manager = createManager()
        let tgr = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: "123456",
            redirectURI: "http://localhost/oauth2", scope: "all")
        let cli = manager.getClient("1")
        @Assert(cli.secret, "11")

        testManager(tgr, manager)
        testZeroAccessExpireManager(tgr, manager)
        testCannotReqZeroAccessExpireManager(tgr, manager)
        testZeroRefreshExpireManager(tgr, manager)
    }

    private func testManager(tgr: TokenGenerateRequest, manager: OAuth2Manager) {
        var cti = manager.generateAuthToken(OAuthConsts.RESPONSE_TYPE_CODE, tgr)
        @Assert(cti.code != "")

        let atparams = TokenGenerateRequest(request: mock<JoyContext>(), clientId: cti.clientId, clientSecret: "11",
            redirectURI: tgr.redirectURI, code: cti.code)

        cti = manager.generateAccessToken(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, atparams)
        @Assert(cti.access != "")
        @Assert(cti.refresh != "")

        let aiInfo = manager.loadAccessToken(cti.access)
        @Assert(aiInfo.clientId == atparams.clientId)

        let arinfo = manager.loadRefreshToken(cti.refresh)
        @Assert(arinfo.clientId == atparams.clientId)

        try {
            manager.loadRefreshToken(cti.access)
            @Fail("shoud throw exception")
        } catch (ex: OAuthException) {
            @Assert(ex.errorInfo.code, OAuthErrors.INVALID_REFRESH_TOKEN.code)
        }

        let refreshParam = TokenGenerateRequest(request: mock<JoyContext>(), clientId: cti.clientId,
            clientSecret: "11", refresh: cti.refresh, scope: "owner")
        let rti = manager.refreshAccessToken(refreshParam)
        @Assert(rti.access != "")

        manager.loadAccessToken(rti.access)

        manager.removeAccessToken(rti.access)
        manager.removeRefreshToken(cti.refresh)

        try {
            manager.loadRefreshToken(cti.refresh)
            @Fail("shoud throw exception")
        } catch (ex: OAuthException) {
            @Assert(ex.errorInfo.code, OAuthErrors.INVALID_REFRESH_TOKEN.code)
        }
    }

    private func testZeroAccessExpireManager(tgr: TokenGenerateRequest, manager: OAuth2Manager) {
        let m = (manager as DefaultOAuth2Manager).getOrThrow()
        // accessTokenExp 为 0 表示永不过期
        m.setGrantConfig(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, GrantConfig(Duration.Zero, Duration.day, true))

        var token = manager.generateAuthToken(OAuthConsts.RESPONSE_TYPE_CODE, tgr)
        @Assert(token.code != "")

        let atparams = TokenGenerateRequest(request: mock<JoyContext>(), clientId: token.clientId, clientSecret: "11",
            redirectURI: tgr.redirectURI, code: token.code)
        token = manager.generateAccessToken(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, atparams)
        @Assert(token.access != "")
        @Assert(token.refresh != "")

        let at = manager.loadAccessToken(token.access)
        @Assert(at.access == token.access)
        @Assert(at.accessExpiredIn == 0)
    }

    private func testCannotReqZeroAccessExpireManager(tgr: TokenGenerateRequest, manager: OAuth2Manager) {
        let m = (manager as DefaultOAuth2Manager).getOrThrow()
        // accessTokenExp 为 0 表示永不过期
        m.setGrantConfig(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, GrantConfig(Duration.hour * 5, Duration.day, true))

        var token = manager.generateAuthToken(OAuthConsts.RESPONSE_TYPE_CODE, tgr)
        @Assert(token.code != "")

        let atparams = TokenGenerateRequest(request: mock<JoyContext>(), clientId: token.clientId, clientSecret: "11",
            redirectURI: tgr.redirectURI, code: token.code)
        token = manager.generateAccessToken(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, atparams)
        @Assert(token.access != "")
        @Assert(token.refresh != "")

        let at = manager.loadAccessToken(token.access)
        @Assert(at.access == token.access)
        @Assert(at.accessExpiredIn == (Duration.hour*5).toSeconds())
    }

    private func testZeroRefreshExpireManager(tgr: TokenGenerateRequest, manager: OAuth2Manager) {
        let m = (manager as DefaultOAuth2Manager).getOrThrow()
        // refreshTokenExp 为 0 表示永不过期
        m.setGrantConfig(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, GrantConfig(Duration.hour * 5, Duration.Zero, true))

        var token = manager.generateAuthToken(OAuthConsts.RESPONSE_TYPE_CODE, tgr)
        @Assert(token.code != "")

        let atparams = TokenGenerateRequest(request: mock<JoyContext>(), clientId: token.clientId, clientSecret: "11",
            redirectURI: tgr.redirectURI, code: token.code)
        token = manager.generateAccessToken(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, atparams)
        @Assert(token.access != "")
        @Assert(token.refresh != "")

        let rt = manager.loadRefreshToken(token.refresh)
        @Assert(rt.refresh == token.refresh)
        @Assert(rt.refreshExpiredIn == 0)

        let at = manager.loadAccessToken(token.access)
        @Assert(at.refresh == token.refresh)
        @Assert(at.refreshExpiredIn == 0)
        @Assert(at.accessExpiredIn, (Duration.hour * 5).toSeconds())
    }

    /**
     * 测试无效客户端ID - 验证当客户端ID不存在时会抛出异常
     */
    @TestCase
    public func testInvalidClientId() {
        let manager = createManager()
        try {
            manager.getClient("invalid-client")
            @Fail("should throw exception")
        } catch (ex: OAuthException) {
            @Assert(ex.errorInfo.code, OAuthErrors.INVALID_CLIENT.code)
        }
    }

    /**
     * 测试无效的客户端密码 - 验证当客户端密码不匹配时会抛出异常
     */
    @TestCase
    public func testInvalidClientSecret() {
        let manager = createManager()
        let tgr = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: "invalid-secret",
            redirectURI: "http://localhost/oauth2", scope: "all")

        try {
            manager.generateAccessToken(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, tgr)
            @Fail("should throw exception")
        } catch (ex: OAuthException) {
            @Assert(ex.errorInfo.code, OAuthErrors.INVALID_CLIENT.code)
        }
    }

    /**
     * 测试无效的授权码 - 验证当授权码无效时会抛出异常
     */
    @TestCase
    public func testInvalidAuthorizationCode() {
        let manager = createManager()
        let tgr = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: "11",
            redirectURI: "http://localhost/oauth2", code: "invalid-code")

        try {
            manager.generateAccessToken(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, tgr)
            @Fail("should throw exception")
        } catch (ex: OAuthException) {
            @Assert(ex.errorInfo.code, OAuthErrors.INVALID_AUTHORIZE_CODE.code)
        }
    }

    /**
     * 测试无效的刷新令牌 - 验证当刷新令牌无效时会抛出异常
     */
    @TestCase
    public func testInvalidRefreshToken() {
        let manager = createManager()
        let tgr = TokenGenerateRequest(request: mock<JoyContext>(), refresh: "invalid-refresh-token")

        try {
            manager.refreshAccessToken(tgr)
            @Fail("should throw exception")
        } catch (ex: OAuthException) {
            @Assert(ex.errorInfo.code, OAuthErrors.INVALID_REFRESH_TOKEN.code)
        }
    }

    /**
     * 测试机密客户端空密钥不得绕过认证 - 空密钥的机密客户端必须拒绝任意请求密钥
     */
    @TestCase
    public func testConfidentialClientWithEmptySecretRejected() {
        let clientStore = MemoryClientStore()
        clientStore.add(ClientInfo(id: "1", secret: "", domain: "http://localhost", isPublic: false))
        let manager = DefaultOAuth2Manager(clientStore: clientStore)
        let tgr = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: "any-secret")

        try {
            manager.generateAccessToken(OAuthConsts.GRANT_TYPE_CLIENT_CREDENTIALS, tgr)
            @Fail("should reject empty secret for confidential client")
        } catch (ex: OAuthException) {
            @Assert(ex.errorInfo.code, OAuthErrors.INVALID_CLIENT.code)
        }
    }

    /**
     * 测试公开客户端空密钥可跳过校验 - 公开客户端不配置密钥时应允许无密钥请求
     */
    @TestCase
    public func testPublicClientWithEmptySecretAccepted() {
        let clientStore = MemoryClientStore()
        clientStore.add(ClientInfo(id: "1", secret: "", domain: "http://localhost", isPublic: true))
        let manager = DefaultOAuth2Manager(clientStore: clientStore)
        let tgr = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: "any-secret")

        let token = manager.generateAuthToken(OAuthConsts.RESPONSE_TYPE_CODE, tgr)
        @Assert(token.code != "")
    }

    /**
     * 测试自定义客户端密码验证器 - 验证器返回 true 时不应再强制比对原始 secret
     */
    @TestCase
    public func testCustomClientPasswordVerifier() {
        let clientStore = MemoryClientStore()
        clientStore.add(ClientInfo(id: "1", secret: "hashed-secret", domain: "http://localhost"))
        let manager = DefaultOAuth2Manager(clientStore: clientStore, clientPasswordVerifier: AcceptPwVerifier())
        let tgr = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: "pw")
        let token = manager.generateAccessToken(OAuthConsts.GRANT_TYPE_CLIENT_CREDENTIALS, tgr)
        @Assert(token.access != "")
    }

    /**
     * 测试刷新配置中的刷新令牌有效期 - 验证 refreshTokenExp 在刷新时生效
     */
    @TestCase
    public func testRefreshConfigRefreshExpiry() {
        let manager = (createManager() as DefaultOAuth2Manager).getOrThrow()
        let tgr = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: "11",
            redirectURI: "http://localhost/oauth2", scope: "all")
        let codeToken = manager.generateAuthToken(OAuthConsts.RESPONSE_TYPE_CODE, tgr)
        let atgr = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: "11",
            redirectURI: tgr.redirectURI, code: codeToken.code)
        let token = manager.generateAccessToken(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, atgr)

        manager.setRefreshingConfig(RefreshingConfig(Duration.hour, Duration.day, true, false, true, true))
        let refreshed = manager.refreshAccessToken(TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1",
            clientSecret: "11", refresh: token.refresh))
        @Assert(refreshed.refreshExpiredIn, Duration.day.toSeconds())
    }

    /**
     * 测试 PKCE 校验失败不清空授权码 - 验证验证器错误后仍可用正确 verifier 兑换
     */
    @TestCase
    public func testPkceFailureDoesNotConsumeCode() {
        let manager = createManager()
        let challenge = "ThisIsAFourtyThreeCharactersLongStringThing"
        let tgr = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: "11",
            redirectURI: "http://localhost/oauth2", scope: "all")
        tgr.codeChallenge = challenge
        tgr.codeChallengeMethod = OAuthConsts.CODE_CHALLENGE_PLAIN
        let codeToken = manager.generateAuthToken(OAuthConsts.RESPONSE_TYPE_CODE, tgr)

        let bad = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: "11",
            redirectURI: tgr.redirectURI, code: codeToken.code, codeVerifier: "wrong-verifier")
        try {
            manager.generateAccessToken(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, bad)
            @Fail("should reject wrong code verifier")
        } catch (ex: OAuthException) {
            @Assert(ex.errorInfo.code, OAuthErrors.INVALID_CODE_CHALLENGE.code)
        }

        let good = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: "11",
            redirectURI: tgr.redirectURI, code: codeToken.code, codeVerifier: challenge)
        let token = manager.generateAccessToken(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, good)
        @Assert(token.access != "")
    }

    /**
     * 测试重定向 URI 校验 - 必须使用精确 host，避免后缀域名绕过
     */
    @TestCase
    public func testRedirectUriExactHostMatch() {
        defaultValidateURIFunc("http://localhost", "http://localhost/cb")
        try {
            defaultValidateURIFunc("http://localhost", "http://evil-localhost/cb")
            @Fail("should reject host that only shares a suffix")
        } catch (ex: OAuthException) {
            @Assert(ex.errorInfo.code, OAuthErrors.INVALID_REDIRECT_URI.code)
        }
    }

    /**
     * 测试 access token 有效性不受 refresh token 过期影响
     */
    @TestCase
    public func testLoadAccessTokenIgnoresExpiredRefresh() {
        let store = SimpleTokenStore()
        let manager = DefaultOAuth2Manager(clientStore: MemoryClientStore(), tokenStore: store)
        let info = TokenInfo(clientId: "1", userId: "u")
        info.access = "valid-access"
        info.accessCreateAt = DateTime.now()
        info.accessExpiredIn = (Duration.hour * 2).toSeconds()
        info.refresh = "expired-refresh"
        info.refreshCreateAt = DateTime.now().addSeconds(-10)
        info.refreshExpiredIn = 1
        store.create(info)

        let loaded = manager.loadAccessToken(info.access)
        @Assert(loaded.access, info.access)
    }

    /**
     * 测试刷新令牌必须认证客户端 - 机密客户端缺少或提供错误密钥时必须拒绝
     */
    @TestCase
    public func testRefreshRequiresClientSecret() {
        let store = MemoryTokenStore()
        let manager = DefaultOAuth2Manager(clientStore: createManagerClientStore(), tokenStore: store)
        let info = TokenInfo(clientId: "1", userId: "u")
        info.refresh = "refresh-with-secret"
        info.refreshCreateAt = DateTime.now()
        info.refreshExpiredIn = Duration.hour.toSeconds()
        store.create(info)

        for (secret in ["", "wrong"]) {
            let tgr = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "1", clientSecret: secret,
                refresh: info.refresh)
            try {
                manager.refreshAccessToken(tgr)
                @Fail("refresh without valid client secret must be rejected")
            } catch (ex: OAuthException) {
                @Assert(ex.errorInfo.code, OAuthErrors.INVALID_CLIENT.code)
            }
        }
    }

    /**
     * 测试刷新令牌与客户端绑定 - 不允许用其他客户端的 clientId 刷新
     */
    @TestCase
    public func testRefreshTokenClientBinding() {
        let store = MemoryTokenStore()
        let manager = DefaultOAuth2Manager(clientStore: createManagerClientStore(), tokenStore: store)
        let info = TokenInfo(clientId: "1", userId: "u")
        info.refresh = "refresh-token"
        info.refreshCreateAt = DateTime.now()
        info.refreshExpiredIn = (Duration.hour).toSeconds()
        store.create(info)

        let tgr = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "2", refresh: info.refresh)
        try {
            manager.refreshAccessToken(tgr)
            @Fail("should reject refresh token from another client")
        } catch (ex: OAuthException) {
            @Assert(ex.errorInfo.code, OAuthErrors.INVALID_CLIENT.code)
        }
    }

    private func createManagerClientStore(): ClientStore {
        let clientStore = MemoryClientStore()
        clientStore.add(ClientInfo(id: "1", secret: "11", domain: "http://localhost"))
        clientStore.add(ClientInfo(id: "2", secret: "22", domain: "http://localhost"))
        clientStore
    }
}


// ---- 回归测试（合并自专项验证用例） ----


class VerificationTokenStore <: TokenStore {
    let data = HashMap<String, TokenInfo>()

    public func create(tokenInfo: TokenInfo): Unit {
        if (tokenInfo.code != "") { data[tokenInfo.code] = tokenInfo }
        if (tokenInfo.access != "") { data[tokenInfo.access] = tokenInfo }
        if (tokenInfo.refresh != "") { data[tokenInfo.refresh] = tokenInfo }
    }

    public func removeByCode(code: String): Unit { data.remove(code) }
    public func removeByAccess(access: String): Unit { data.remove(access) }
    public func removeByRefresh(refresh: String): Unit { data.remove(refresh) }
    public func getByCode(code: String): ?TokenInfo { data.get(code) }
    public func getByAccess(access: String): ?TokenInfo { data.get(access) }
    public func getByRefresh(refresh: String): ?TokenInfo { data.get(refresh) }
}

@Test
public class OAuth2RegressionTestCaseSuit {
    /**
     * 测试隐式流程片段编码 - state 中的 & 与 = 必须被转义，不能注入伪造的 access_token
     */
    @TestCase
    public func testImplicitFragmentEncodesState() {
        let manager = DefaultOAuth2Manager(clientStore: MemoryClientStore())
        let server = OAuth2Server(manager)
        let req = AuthorizeRequest(
            responseType: OAuthConsts.RESPONSE_TYPE_TOKEN,
            clientId: "client",
            scope: "",
            redirectURI: "http://localhost/cb",
            state: "foo&access_token=ATTACKER",
            userId: "u",
            codeChallenge: "",
            codeChallengeMethod: "",
            accessTokenExp: Duration.Zero,
            request: mock<JoyContext>()
        )
        let data = HashMap<String, JsonSerializable>([("access_token", "REAL"), ("token_type", "Bearer")])

        let uri = server.getRedirectURI(req, data)
        let rawFragment = URL.parse(uri).rawFragment.getOrThrow()
        // URL.replace(fragment:) 不会对片段再编码，因此这里必须是已经编码好的形式
        @Assert(rawFragment.contains("state=foo%26access_token%3DATTACKER"))

        let form = URL.parse("?${rawFragment}").queryForm
        @Assert(form.getAll("access_token").size == 1)
        @Assert(form.get("access_token").getOrThrow(), "REAL")
        @Assert(form.get("state").getOrThrow(), "foo&access_token=ATTACKER")
    }

    /**
     * 测试授权码重定向保留原 redirect_uri 的查询参数
     */
    @TestCase
    public func testCodeRedirectPreservesExistingQuery() {
        let manager = DefaultOAuth2Manager(clientStore: MemoryClientStore())
        let server = OAuth2Server(manager)
        let req = AuthorizeRequest(
            responseType: OAuthConsts.RESPONSE_TYPE_CODE,
            clientId: "client",
            scope: "",
            redirectURI: "https://app.example/cb?tenant=acme&lang=en#section",
            state: "x&y=z",
            userId: "u",
            codeChallenge: "",
            codeChallengeMethod: "",
            accessTokenExp: Duration.Zero,
            request: mock<JoyContext>()
        )
        let data = HashMap<String, JsonSerializable>([("code", "CODE")])

        let uri = server.getRedirectURI(req, data)
        let parsed = URL.parse(uri)
        @Assert(parsed.queryForm.get("tenant").getOrThrow(), "acme")
        @Assert(parsed.queryForm.get("lang").getOrThrow(), "en")
        @Assert(parsed.queryForm.get("code").getOrThrow(), "CODE")
        @Assert(parsed.queryForm.get(OAuthConsts.PARAM_STATE).getOrThrow(), "x&y=z")
        @Assert(parsed.rawFragment.getOrThrow(), "section")
    }

    /**
     * 测试授权错误钩子 - 请求解析失败时自定义钩子仍被调用且兜底响应仍被写出
     */
    @TestCase
    public func testPreRedirectErrorHookOnInvalidRequest() {
        let manager = DefaultOAuth2Manager(clientStore: MemoryClientStore())
        let server = OAuth2Server(manager)
        let hookCalled = AtomicBool(false)
        let statusSet = AtomicBool(false)

        server.handlers.preRedirectErrorHandleFunc = {
            _: JoyContext, req: ?AuthorizeRequest, _: ErrorInfo =>
            if (req.isNone()) {
                hookCalled.store(true)
            }
        }

        let ctx = mock<JoyContext>()
        // 非法方法会在解析请求之前抛出 OAuthException，确保钩子拿到 None
        @On(ctx.method).returns(JoyHttpConsts.METHOD_DELETE)
        @On(ctx.status(_)).returns({ => statusSet.store(true); ctx }).anyTimes()

        server.authorizeRequestHandleFunc(ctx)

        @Assert(hookCalled.load())
        @Assert(statusSet.load())
    }

    /**
     * 测试通过配置对象与公开句柄构造 OAuth2Server - 自定义配置与钩子均生效
     */
    @TestCase
    public func testConfigObjectAndPublicHandlers() {
        let manager = DefaultOAuth2Manager(clientStore: MemoryClientStore())
        let called = AtomicBool(false)
        let handlers = OAuth2Handlers(
            userAuthorizationHandleFunc: {_: JoyContext => "injected-user"},
            preRedirectErrorHandleFunc: {
                _: JoyContext, _: ?AuthorizeRequest, _: ErrorInfo => called.store(true)
            }
        )
        let cfg = ServerConfig(tokenType: "CustomToken", allowGetAccessRequest: true)
        let server = OAuth2Server(manager, cfg: cfg, handlers: handlers)

        @Assert(server.cfg.tokenType, "CustomToken")
        @Assert(server.cfg.allowGetAccessRequest)
        @Assert(server.handlers.userAuthorizationHandleFunc(mock<JoyContext>()), "injected-user")

        // 直接替换句柄后新函数立即生效
        server.handlers.userAuthorizationHandleFunc = {_: JoyContext => "replaced-user"}
        @Assert(server.handlers.userAuthorizationHandleFunc(mock<JoyContext>()), "replaced-user")

        // 直接修改配置后外部持有的同一对象同步生效（证明是同一对象而非副本）
        server.cfg.tokenType = "UpdatedToken"
        @Assert(cfg.tokenType, "UpdatedToken")

        let ctx = mock<JoyContext>()
        @On(ctx.method).returns(JoyHttpConsts.METHOD_DELETE)
        @On(ctx.status(_)).returns({ => ctx }).anyTimes()
        server.authorizeRequestHandleFunc(ctx)
        @Assert(called.load())
    }

    /**
     * 测试 Bearer 方案大小写不敏感 - 小写 bearer 前缀同样能解析出令牌
     */
    @TestCase
    public func testBearerSchemeCaseInsensitive() {
        let lowerCtx = mock<JoyContext>()
        @On(lowerCtx.getHeader("Authorization")).returns(Option<String>.Some("bearer abc"))
        @Assert(accessTokenDefaultResolveHandleFunc(lowerCtx), "abc")

        let mixedCtx = mock<JoyContext>()
        @On(mixedCtx.getHeader("Authorization")).returns(Option<String>.Some("BeArEr ABC"))
        @Assert(accessTokenDefaultResolveHandleFunc(mixedCtx), "ABC")
    }

    /**
     * 测试 OAuthConsts 协议参数常量 - 常量值与协议字面量一致
     */
    @TestCase
    public func testOAuthProtocolConstants() {
        @Assert(OAuthConsts.PARAM_REDIRECT_URI, "redirect_uri")
        @Assert(OAuthConsts.PARAM_CLIENT_ID, "client_id")
        @Assert(OAuthConsts.PARAM_CLIENT_SECRET, "client_secret")
        @Assert(OAuthConsts.PARAM_RESPONSE_TYPE, "response_type")
        @Assert(OAuthConsts.PARAM_GRANT_TYPE, "grant_type")
        @Assert(OAuthConsts.PARAM_CODE, "code")
        @Assert(OAuthConsts.PARAM_CODE_VERIFIER, "code_verifier")
        @Assert(OAuthConsts.PARAM_REFRESH_TOKEN, "refresh_token")
        @Assert(OAuthConsts.PARAM_ACCESS_TOKEN, "access_token")
        @Assert(OAuthConsts.PARAM_TOKEN_TYPE, "token_type")
        @Assert(OAuthConsts.PARAM_EXPIRES_IN, "expires_in")
        @Assert(OAuthConsts.PARAM_ERROR, "error")
        @Assert(OAuthConsts.PARAM_ERROR_DESCRIPTION, "error_description")
        @Assert(OAuthConsts.PARAM_ERROR_URI, "error_uri")
        @Assert(OAuthConsts.CACHE_NO_STORE, "no-store")
        @Assert(OAuthConsts.CACHE_NO_CACHE, "no-cache")
        @Assert(OAuthConsts.DEFAULT_TOKEN_TYPE, "Bearer")
        @Assert(OAuthConsts.PREFIX_BEARER, "bearer ")
    }

    /**
     * 测试授权码永不过期配置 - codeExpiredIn 为 0 时授权码仍可兑换
     */
    @TestCase
    public func testZeroCodeExpiryCanBeRedeemed() {
        let clientStore = MemoryClientStore()
        clientStore.add(ClientInfo(id: "c1", secret: "s1", domain: "http://localhost"))
        let manager = DefaultOAuth2Manager(clientStore: clientStore, tokenStore: VerificationTokenStore(),
            codeExpire: Duration.Zero)

        let authReq = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "c1", clientSecret: "s1",
            redirectURI: "http://localhost/cb")
        let authToken = manager.generateAuthToken(OAuthConsts.RESPONSE_TYPE_CODE, authReq)
        @Assert(authToken.codeExpiredIn == 0)

        let tokenReq = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "c1", clientSecret: "s1",
            redirectURI: "http://localhost/cb", code: authToken.code)
        let token = manager.generateAccessToken(OAuthConsts.GRANT_TYPE_AUTHORIZATION_CODE, tokenReq)
        @Assert(token.access != "")
    }

    /**
     * 测试常量时间比较与 PKCE 校验 - 相等值通过，不等值失败
     */
    @TestCase
    public func testConstantTimeComparison() {
        @Assert(constantTimeEqual("secret", "secret"))
        @Assert(!constantTimeEqual("secret", "secrex"))
        @Assert(!constantTimeEqual("secret", "secretx"))
        @Assert(constantTimeEqual("", ""))
        @Assert(!constantTimeEqual("", "x"))

        @Assert(OAuthConsts.CODE_CHALLENGE_PLAIN.validate("abc", "abc"))
        @Assert(!OAuthConsts.CODE_CHALLENGE_PLAIN.validate("abc", "abd"))
    }

    /**
     * 测试客户端密钥的常量时间校验 - 正确密钥通过，错误密钥被拒绝
     */
    @TestCase
    public func testClientSecretConstantTimeValidation() {
        let clientStore = MemoryClientStore()
        clientStore.add(ClientInfo(id: "c2", secret: "placeholder-client-secret", domain: "http://localhost"))
        let manager = DefaultOAuth2Manager(clientStore: clientStore, tokenStore: VerificationTokenStore())

        let okReq = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "c2", clientSecret: "placeholder-client-secret")
        let token = manager.generateAccessToken(OAuthConsts.GRANT_TYPE_CLIENT_CREDENTIALS, okReq)
        @Assert(token.access != "")

        let badReq = TokenGenerateRequest(request: mock<JoyContext>(), clientId: "c2", clientSecret: "placeholder-client-secreX")
        try {
            manager.generateAccessToken(OAuthConsts.GRANT_TYPE_CLIENT_CREDENTIALS, badReq)
            @Fail("should throw exception for bad client secret")
        } catch (ex: OAuthException) {
            @Assert(ex.errorInfo.code, OAuthErrors.INVALID_CLIENT.code)
        }
    }
}
