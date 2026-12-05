/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.framework

import std.collection.{ArrayList, HashMap}
import stdx.net.http.{HttpRequestDistributor, HttpRequestHandler, HttpRequest, HttpContext}
import cjoy.context.ServiceContainer
import cjoy.framework.api.{JoyConfig, JoyContext, JoyRequestHandler, JoyRequestHandlerChain, JoyMiddlewareHandler, JoyHttpConsts}
import cjoy.framework.tree.{TreeNode, RouteInfo}
import cjoy.log.macros.*

class TreeRouteDistributor <: HttpRequestDistributor & HttpRequestHandler {
    var _root: TreeNode<JoyRequestHandler>
    let _config: JoyConfig
    let _services: ServiceContainer
    let _groups: HashMap<String, JoyRouters> = HashMap()

    init(config: JoyConfig, services: ServiceContainer) {
        _config = config
        _services = services
        _root = TreeNode<JoyRequestHandler>(caseInsensitive: config.caseInsensitive)
    }

    /**
     * 使用给定名称和处理程序实例注册一个处理程序
     *
     * @param _: 处理程序名称
     * @param _: 处理程序实例
     * @throws UnsupportedException 始终抛出，因为此方法不被支持
     */
    public func register(_: String, _: HttpRequestHandler): Unit {
        throw UnsupportedException("unsupported this method")
    }

    /**
     * 将请求分发到适当的处理程序
     *
     * @param _: 分发路径（由框架传入，本实现忽略）
     * @return 返回自身作为处理程序，实际请求由 handle 方法处理
     */
    public func distribute(_: String): HttpRequestHandler {
        // 实际处理逻辑在 handle 方法中
        this
    }

    /**
     * 处理传入的 HTTP 请求
     *
     * @param ctx HTTP 上下文
     */
    public func handle(ctx: HttpContext): Unit {
        let target: RouteInfo<JoyRequestHandler> = lookup(ctx.request)
        let ctxParamMap = if (target.methodNotAllowed || ctx.request.method == JoyHttpConsts.METHOD_OPTIONS) {
            HashMap<String, Any>([("methods", target.methodsAllowed)])
        } else {
            HashMap<String, Any>()
        }
        let joyCtx = JoyHttpContext(_services, ctx, target.getParams(), _config, ctxParamMap)
        target.handler?.handle(joyCtx)
    }

    private func lookup(req: HttpRequest): RouteInfo<JoyRequestHandler> {
        var path = req.url.path
        if (path != "/") {
            path = path.removeSuffix("/")
        }

        let ri: RouteInfo<JoyRequestHandler> = RouteInfo()
        _root.findRouteHandler(ri, req.method, path)

        // 没有找到具体 handler 时，优先处理方法不允许和 OPTIONS 请求
        if (ri.handler.isNone()) {
            if (req.method == JoyHttpConsts.METHOD_OPTIONS && ri.methodNotAllowed) {
                ri.handler = JoyOptionsHandler.INSTANCE
                return ri
            }
            if (ri.methodNotAllowed) {
                ri.handler = _config.methodNotAllowedHandler
                return ri
            }
            @JoyLogDebug("not found handler, method=${req.method}, path=${path}")
            ri.handler = _config.notFoundHandler
            return ri
        }

        ri
    }

    /**
     * 将路由树以字符串形式输出用于调试
     *
     * @return 路由树的结构字符串
     */
    public func dump(): String {
        _root.dumpTree()
    }
}

/**
 * 分组默认处理器：为分组内未显式注册的路径返回 404，并处理 OPTIONS 预检请求。
 */
public class JoyGroupRouteHandler <: JoyRequestHandler {
    /** 分组默认处理器的单例实例。 */
    public static let INSTANCE = JoyGroupRouteHandler()

    /**
     * 处理请求：OPTIONS 请求按上下文中的 methods 返回 Allow 头，其余请求返回 404。
     *
     * @param ctx 请求上下文
     */
    public func handle(ctx: JoyContext): Unit {
        // 分组默认 handler 也负责响应分组内没有显式 OPTIONS 路由的 OPTIONS 请求。
        // 如果路径不存在，则 methods 为空，仍然按未找到处理。
        if (ctx.method == JoyHttpConsts.METHOD_OPTIONS) {
            if (let Some(methods) <- ctx.getCtxParam<Collection<String>>("methods")) {
                if (!methods.isEmpty()) {
                    ctx.header(JoyHttpConsts.HEADER_ALLOW, String.join(methods.toArray(), delimiter: ","))
                    ctx.ok()
                    return
                }
            }
        }
        // 默认处理是返回未找到
        ctx.notFound()
    }
}

/**
 * 处理器链包装器：在处理器执行前依次调用绑定的中间件。
 */
public class JoyRequestHandlerWrapper <: JoyRequestHandlerChain & JoyRequestHandler {
    /**
     * 创建处理器链包装器。
     *
     * @param handler 链尾的实际路由处理器
     * @param mws 需要依次执行的中间件列表
     */
    public JoyRequestHandlerWrapper(let handler: JoyRequestHandler, let mws: ArrayList<JoyMiddlewareHandler>) {}

    /**
     * 从第一个中间件开始执行处理器链。
     *
     * @param ctx 请求上下文
     */
    public func handle(ctx: JoyContext): Unit {
        let ctxHttp = (ctx as JoyHttpContext).getOrThrow()
        ctxHttp.resetHandleIndex()
        if (mws.isEmpty()) {
            handler.handle(ctx)
        } else {
            mws[ctxHttp.handleIndex].handle(ctx, this)
        }
    }

    /**
     * 调用处理器链中的下一个中间件，全部执行后调用实际处理器。
     *
     * @param ctx 请求上下文
     */
    public func next(ctx: JoyContext): Unit {
        let ctxHttp = (ctx as JoyHttpContext).getOrThrow()
        let idx = ctxHttp.addHandleIndex()
        if (idx < mws.size) {
            mws[idx].handle(ctx, this)
            return
        }
        handler.handle(ctx)
    }
}
