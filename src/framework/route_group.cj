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

import std.collection.{ArrayList, forEach}
import std.fs.{canonicalize, FSException, exists, FileInfo}
import stdx.net.http.HttpRequestDistributor
import stdx.encoding.url.URL
import cjoy.context.ServiceContainer
import cjoy.framework.api.{JoyConfig, JoyRequestHandler, JoyRouters}
import cjoy.framework.api.{JoyMiddlewareHandler, JoyMiddlewareFuncHandler, JoyFuncHandler}
import cjoy.framework.api.{JoyRequestHandlerFunc, JoyMiddlewareFunc}
import cjoy.framework.api.{JoyHttpConsts, JoyWebSocketHandler}
import cjoy.framework.fs.{JoyFileServeHandler, JoyFileSystemServeHandler}
import cjoy.log.macros.*

/**
 * 基于压缩前缀树的路由组实现，提供路由器接口的具体实现
 */
class JoyRouteGroup <: JoyRouters {
    let _path: String
    let _distributor: TreeRouteDistributor
    let _middlewares: ArrayList<JoyMiddlewareHandler>
    let _applyMWs: ArrayList<JoyMiddlewareHandler> = ArrayList()

    init(path: String, distributor: TreeRouteDistributor, middlewares: ArrayList<JoyMiddlewareHandler>) {
        _path = path
        _distributor = distributor
        _middlewares = middlewares
    }

    init(config: JoyConfig, services: ServiceContainer) {
        this("", TreeRouteDistributor(config, services), ArrayList())
    }

    /**
     * 获取路由分发器。
     *
     * @return 当前分组使用的路由分发器
     */
    public prop distributor: HttpRequestDistributor {
        get() {
            _distributor
        }
    }

    /**
     * 将路由树以字符串形式输出用于调试
     *
     * @return 路由树的结构字符串
     */
    public func dump(): String {
        _distributor._root.dumpTree()
    }

    /**
     * 将中间件处理器追加到中间件栈
     *
     * @param mws 要添加的中间件处理器数组
     * @return 当前路由器实例，支持方法链式调用
     */
    public func use(mws: Array<JoyMiddlewareHandler>): JoyRouters {
        mws |> forEach {mw => _middlewares.add(mw)}
        this
    }

    /**
     * 为后续路由注册添加内联中间件处理器
     *
     * @param mws 要添加的中间件处理器数组
     * @return 当前路由器实例，支持方法链式调用
     */
    public func apply(mws: Array<JoyMiddlewareHandler>): JoyRouters {
        mws |> forEach {mw => _applyMWs.add(mw)}
        this
    }

    /**
     * 创建一个带有当前中间件栈副本的新路由组
     *
     * @param relativePath 新组的相对路径
     * @return 新的路由组实例
     * @throws IllegalArgumentException 如果相对路径为空
     */
    public func group(relativePath: String): JoyRouters {
        if (relativePath.isEmpty()) {
            throw IllegalArgumentException("group relativePath must not be empty")
        }
        checkPath(relativePath)

        var path = _path + relativePath
        // 去掉结尾斜杠，因为所有子路径都以斜杠开头
        path = path.removeSuffix("/")

        // 分组路径与当前路径相同（例如根分组调用 group("/")），直接返回当前分组
        if (path == _path) {
            return this
        }

        if (let Some(group) <- _distributor._groups.get(path)) {
            return group
        }

        let group = JoyRouteGroup(path, _distributor, ArrayList(_middlewares))
        group.setGroupDefaultHandler()
        _distributor._groups.add(path, group)
        group
    }

    private func findGroupByPath(path: String): ?JoyRouters {
        _distributor._groups.get(path)
    }

    /**
     * 查找与给定路径匹配的路由组
     *
     * @param path 要搜索的路径
     * @return 匹配的路由组，如果未找到则返回当前路由
     */
    public func findGroup(path: String): JoyRouters {
        var router: JoyRouters = this
        var search = path

        while (!search.isEmpty()) {
            let found = findGroupByPath(search)
            if (let Some(f) <- found) {
                router = f
                break
            } else {
                let idx = search.lastIndexOf(b'/') ?? -1
                if (!search.isEmpty() && idx > 0) {
                    search = search[0..idx]
                } else if (idx <= 0) {
                    break
                }
            }
        }

        router
    }

    /**
     * 递归从给定路径创建一组嵌套的路由组
     *
     * @param path 用于创建分组的路径（示例："/a/b/c" 将创建三个嵌套分组）
     * @return 最后创建的路由组
     */
    public func createGroups(path: String): JoyRouters {
        checkPath(path)
        if (path.isEmpty() || path.size == 1) {
            return this
        }

        let xpath = if (path[path.size - 1] == b'/') {
            path[1..path.size - 1]
        } else {
            path[1..path.size]
        }

        let segs = xpath.split("/")
        var gr: JoyRouters = this
        for (s in segs) {
            if (!s.isEmpty()) {
                gr = gr.group("/" + s)
            }
        }
        gr
    }

    /**
     * 校验路径格式：非空路径需以斜杠开头，且不能包含连续斜杠
     *
     * @param path 待校验的路径
     * @throws IllegalArgumentException 如果路径不是以斜杠开头或包含连续斜杠
     */
    private static func checkPath(path: String): Unit {
        if (path.size > 1 && path[0] != b'/') {
            throw IllegalArgumentException("path [${path}] must start with slash")
        }
        if (path.contains("//")) {
            throw IllegalArgumentException("path [${path}] must not contain consecutive slashes")
        }
    }

    /**
     * 为分组路径注册默认处理器，用于响应分组内未显式注册的路径
     *
     * @throws IllegalArgumentException 如果分组路径上已存在处理器
     */
    private func setGroupDefaultHandler(): Unit {
        if (_distributor._root.findPattern(_path + "*") || _distributor._root.findPattern(_path + "/*")) {
            throw IllegalArgumentException("a handler on an existing path, `${_path}`")
        }

        let allMethods = [JoyHttpConsts.METHOD_GET, JoyHttpConsts.METHOD_POST, JoyHttpConsts.METHOD_DELETE,
            JoyHttpConsts.METHOD_PUT, JoyHttpConsts.METHOD_PATCH, JoyHttpConsts.METHOD_HEAD,
            JoyHttpConsts.METHOD_OPTIONS]
        groupHandle(allMethods, "", JoyGroupRouteHandler.INSTANCE)
        var xpattern = "/"
        xpattern = xpattern + "*"
        groupHandle(allMethods, xpattern, JoyGroupRouteHandler.INSTANCE)
    }

    /**
     * 获取路由基础前缀路径
     *
     * @return 基础前缀路径
     */
    public func basePath(): String {
        _path
    }

    private func addOne(method: String, path: String, handler: JoyRequestHandler): Unit {
        let thePath = if (path == "/") {
            path
        } else {
            path.removeSuffix("/")
        }
        _distributor._root.addRoute(method, thePath, handler)
    }

    /**
     * 校验并注册一个处理器到路由树
     *
     * @param method HTTP 方法
     * @param path 路由路径
     * @param handler 请求处理器
     * @throws IllegalArgumentException 如果路径为空、不是以斜杠开头或包含连续斜杠
     */
    private func addHandler(method: String, path: String, handler: JoyRequestHandler): Unit {
        checkPath(path)
        var thePath = _path + path
        if (thePath.isEmpty()) {
            throw IllegalArgumentException("cannot add a handle for an empty path")
        }

        if (_distributor._config.escapeAddedRoutes) {
            let escapedPath = unescapeSpecial(thePath)
            if (thePath != escapedPath) {
                addOne(method, escapedPath, handler)
            }
        }

        addOne(method, thePath, handler)
    }

    private static func unescapeSpecial(s: String): String {
        var res = s
        res = res.replace("/%2A", "/*")
        // /\* -> /*
        res = res.replace("/%5C%2A", "/%2A")
        // /\\* -> /\*
        res = res.replace("/%5C%5C%2A", "/%5C%2A")
        res
    }

    /**
     * 添加匹配 `GET` HTTP 方法的路由 `pattern` 来执行 `handler`
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    public func get(pattern: String, handler: JoyRequestHandler): JoyRouters {
        handle([JoyHttpConsts.METHOD_GET], pattern, handler)
        this
    }

    /**
     * 添加匹配 `POST` HTTP 方法的路由 `pattern` 来执行 `handler`
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    public func post(pattern: String, handler: JoyRequestHandler): JoyRouters {
        handle([JoyHttpConsts.METHOD_POST], pattern, handler)
        this
    }

    /**
     * 添加匹配 `PUT` HTTP 方法的路由 `pattern` 来执行 `handler`
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    public func put(pattern: String, handler: JoyRequestHandler): JoyRouters {
        handle([JoyHttpConsts.METHOD_PUT], pattern, handler)
        this
    }

    /**
     * 添加匹配 `DELETE` HTTP 方法的路由 `pattern` 来执行 `handler`
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    public func delete(pattern: String, handler: JoyRequestHandler): JoyRouters {
        handle([JoyHttpConsts.METHOD_DELETE], pattern, handler)
        this
    }

    /**
     * 添加匹配 `PATCH` HTTP 方法的路由 `pattern` 来执行 `handler`
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    public func patch(pattern: String, handler: JoyRequestHandler): JoyRouters {
        handle([JoyHttpConsts.METHOD_PATCH], pattern, handler)
        this
    }

    /**
     * 添加匹配 `OPTIONS` HTTP 方法的路由 `pattern` 来执行 `handler`
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    public func options(pattern: String, handler: JoyRequestHandler): JoyRouters {
        handle([JoyHttpConsts.METHOD_OPTIONS], pattern, handler)
        this
    }

    /**
     * 添加匹配 `HEAD` HTTP 方法的路由 `pattern` 来执行 `handler`
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    public func head(pattern: String, handler: JoyRequestHandler): JoyRouters {
        handle([JoyHttpConsts.METHOD_HEAD], pattern, handler)
        this
    }

    /**
     * 添加匹配 `methods` 中 HTTP 方法的路由 `pattern` 来执行 `handler`
     *
     * @param methods HTTP 方法数组
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    public func handle(methods: Array<String>, pattern: String, handler: JoyRequestHandler): JoyRouters {
        let mws: ArrayList<JoyMiddlewareHandler> = ArrayList(_middlewares)
        mws.add(all: _applyMWs)
        _applyMWs.clear()
        let wrapperHandler = JoyRequestHandlerWrapper(handler, mws)
        methods |> forEach {method => addHandler(method, pattern, wrapperHandler)}
        @JoyLogInfo("add route handler, path=${_path}${pattern}, methods=${methods}")
        this
    }

    private func groupHandle(methods: Array<String>, pattern: String, handler: JoyRequestHandler): JoyRouters {
        let wrapperHandler = JoyRequestHandlerWrapper(handler, _middlewares)
        methods |> forEach {method => addHandler(method, pattern, wrapperHandler)}
        @JoyLogInfo("add route route handler, path=${_path}${pattern}, methods=${methods}")
        this
    }

    /**
     * 从给定的文件系统 `root` 提供 URL 路径为 `relativePath` 的文件
     *
     * @param relativePath 相对 URL 路径
     * @param root 本地文件系统根目录
     * @return 当前路由器实例，用于方法链式调用
     */
    public func staticFs(relativePath: String, root: String): JoyRouters {
        if (relativePath.isEmpty()) {
            throw IllegalArgumentException("staticFs relativePath must not be empty")
        }
        let fp = canonicalize(root)
        if (!exists(fp)) {
            throw FSException("not existed file system root, root=${root}")
        }

        let fi = FileInfo(fp)
        if (!fi.isDirectory() || !fi.canRead()) {
            throw FSException("invalid file system root, root=${root}")
        }

        let path = if (relativePath[relativePath.size - 1] == b'/') {
            relativePath + "*"
        } else {
            relativePath + "/*"
        }

        handle([JoyHttpConsts.METHOD_GET, JoyHttpConsts.METHOD_HEAD], path,
            JoyFileSystemServeHandler(fp, _distributor._config))
        this
    }

    /**
     * 使用 URL 路径 `relativePath` 提供本地文件系统中的单个文件
     *
     * @param relativePath 相对 URL 路径
     * @param filepath 本地文件系统文件路径
     * @return 当前路由器实例，用于方法链式调用
     */
    public func staticFile(relativePath: String, filepath: String): JoyRouters {
        let fp = canonicalize(filepath)
        if (!exists(fp)) {
            throw FSException("not existed file, filepath=${filepath}")
        }

        let fi = FileInfo(fp)
        if (fi.isDirectory() || fi.isHidden() || !fi.canRead()) {
            throw FSException("invalid file, filepath=${filepath}")
        }

        handle([JoyHttpConsts.METHOD_GET, JoyHttpConsts.METHOD_HEAD], relativePath,
            JoyFileServeHandler(fp.toString()))
        this
    }

    /**
     * 添加匹配 `GET` HTTP 方法的路由 `pattern` 来处理 WebSocket 请求
     *
     * @param pattern 路由模式
     * @param handler WebSocket 处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    public func websocket(pattern: String, handler: JoyWebSocketHandler): JoyRouters {
        handle([JoyHttpConsts.METHOD_GET], pattern, JoyWebSocketUpgradeHandler(handler))
        this
    }
}
