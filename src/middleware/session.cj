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

import std.sync.Mutex
import std.time.DateTime
import stdx.net.http.Cookie
import cjoy.{JoyMiddlewareHandler, JoyRequestHandlerChain, JoyContext}
import cjoy.session.*

private const SESSION_CTX_KEY: String = "__session__"

// 会话解析结果：会话对象及是否需要写入 Cookie 的标记
private class SessionResolution {
    SessionResolution(let session: JoySession, let newCookie: Bool) {
    }
}

/**
 * 会话配置
 */
public struct JoySessionConfig {
    /**
     * 创建会话配置
     *
     * @param cookieName 用于保存会话 ID 的 Cookie 名称，默认为 "sid"
     * @param cookiePath Cookie 路径，默认为 "/"
     * @param cookieSecure 是否仅使用 HTTPS，默认为 false
     * @param cookieHttpOnly 是否仅允许 HTTP 访问（禁止 JS 读取），默认为 true
     * @param cookieMaxAge Cookie 生命周期（秒），默认为 3600
     * @param cookieDomain Cookie 域名，默认为空
     * @param idLength 会话 ID 长度，默认为 32
     */
    public JoySessionConfig(
        // 用于保存会话 ID 的 Cookie 名称。默认为 "sid"。
        public let cookieName!: String = "sid",
        // 存储的 Cookie 路径。默认为 "/"。
        public let cookiePath!: String = "/",
        // 仅使用 HTTPS。默认为 false。
        public let cookieSecure!: Bool = false,
        // 仅允许 HTTP 访问，禁止 JavaScript 读取。默认为 true。
        public let cookieHttpOnly!: Bool = true,
        // Cookie 生命周期。默认为 3600。
        public let cookieMaxAge!: Int = 3600,
        // Cookie 域名。默认为空。
        public let cookieDomain!: String = "",
        // 会话 ID 长度。默认为 32。
        public let idLength!: Int = 32
    ) {}
}

/**
 * 从上下文中获取会话
 *
 * @param ctx 请求上下文
 * @return 当前会话，未经过会话中间件时返回 None
 */
public func getSession(ctx: JoyContext): ?JoySession {
    ctx.getCtxParam(SESSION_CTX_KEY)
}

/**
 * 会话中间件：从 Cookie 解析会话并在响应时写回会话 Cookie
 */
public class SessionManager <: JoyMiddlewareHandler {
    private let _config: JoySessionConfig
    private let _storage: JoySessionStorage
    private let _lock: Mutex = Mutex()
    private let _future: Future<Unit>

    /**
     * 创建会话管理器
     *
     * @param storage 会话存储实现
     * @param config 会话配置选项
     */
    public init(storage: JoySessionStorage, config!: JoySessionConfig = JoySessionConfig()) {
        _storage = storage
        _config = config
        // 后台定时清理过期会话
        _future = spawn {
            while (!Thread.currentThread.hasPendingCancellation) {
                sleep(5 * Duration.second)
                storage.clean()
            }
        }
    }

    /**
     * 销毁会话管理器，停止后台清理任务
     */
    public func destroy(): Unit {
        _future.cancel()
    }

    /**
     * 解析请求会话，调用后续处理器，并在响应写回会话 Cookie
     *
     * @param ctx 请求上下文
     * @param chain 请求处理链
     */
    public func handle(ctx: JoyContext, chain: JoyRequestHandlerChain): Unit {
        let sid = ctx.getCookie(_config.cookieName)
        let resolved = resolveSession(ctx, sid)
        try {
            chain.next(ctx)
        } finally {
            // 处理器中可能显式调用了 regenerateId()（例如登录成功后），
            // 此时会话 ID 已更换，需要将新 ID 写回 Cookie，否则客户端仍持有已失效的旧 ID
            writeSessionCookie(ctx, sid, resolved)
        }
    }

    // 解析请求中的会话；没有 Cookie 时在锁内复用或创建新会话
    private func resolveSession(ctx: JoyContext, sid: ?String): SessionResolution {
        if (let Some(id) <- sid) {
            let sess = _storage.getOrCreate(id, Int32(_config.idLength / 2))
            ctx.setCtxParam(SESSION_CTX_KEY, sess)
            return SessionResolution(sess, sess.id != id)
        }
        synchronized(_lock) {
            resolveSessionLocked(ctx)
        }
    }

    // 锁内处理：已有会话失效则重建，否则复用上一次 SessionManager 创建的会话
    private func resolveSessionLocked(ctx: JoyContext): SessionResolution {
        let existed = ctx.getCtxParam<JoySession>(SESSION_CTX_KEY)
        if (let Some(s) <- existed) {
            if (!_storage.exists(s.id)) {
                s.invalidate()
                // 覆盖上一个 SessionManager 创建的会话
                return SessionResolution(createNewSession(ctx), true)
            }
            return SessionResolution(s, false)
        }
        SessionResolution(createNewSession(ctx), true)
    }

    // 会话 ID 变化或会话失效时写入（或删除）Cookie
    private func writeSessionCookie(ctx: JoyContext, sid: ?String, resolved: SessionResolution): Unit {
        let session = resolved.session
        var newCookie = resolved.newCookie
        if (let Some(originalId) <- sid) {
            if (session.id != originalId) {
                newCookie = true
            }
        }
        var maxAge = _config.cookieMaxAge
        if (session.isInvalidated) {
            newCookie = true
            maxAge = -1 // 删除 Cookie
        } else {
            session.flush()
        }
        if (newCookie) {
            ctx.cookie(createSessionCookie(session.id, maxAge))
        }
    }

    private func createSessionCookie(id: String, maxAge: Int): Cookie {
        if (maxAge == -1) {
            return Cookie(_config.cookieName, "", expires: DateTime.UnixEpoch, domain: _config.cookieDomain,
                path: _config.cookiePath, secure: _config.cookieSecure, httpOnly: _config.cookieHttpOnly)
        }
        Cookie(_config.cookieName, id, maxAge: maxAge, domain: _config.cookieDomain,
            path: _config.cookiePath, secure: _config.cookieSecure, httpOnly: _config.cookieHttpOnly)
    }

    private func createNewSession(ctx: JoyContext): JoySession {
        let sess = _storage.getOrCreate("", Int32(_config.idLength / 2))
        ctx.setCtxParam(SESSION_CTX_KEY, sess)
        sess
    }
}
