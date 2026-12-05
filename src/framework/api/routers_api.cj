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

import stdx.net.http.HttpRequestDistributor

/**
 * 用于定义和管理路由的路由器接口
 */
public interface JoyRouters {
    /**
     * 获取分发器实例
     *
     * @return 分发器实例
     */
    prop distributor: HttpRequestDistributor

    /**
     * 将中间件处理器追加到中间件栈。
     *
     * 任何路由器的中间件栈都会在搜索匹配路由到特定处理器之前执行，
     * 这提供了提前响应、改变请求执行流程的机会。
     *
     * @param mws 要添加的中间件处理器数组
     * @return 当前路由器实例，用于方法链式调用
     */
    func use(mws: Array<JoyMiddlewareHandler>): JoyRouters
    func use(mw: JoyMiddlewareFunc): JoyRouters {
        use(JoyMiddlewareFuncHandler(mw))
    }

    /**
     * 为端点处理器添加内联中间件。
     *
     * @param mws 要添加的中间件处理器数组
     * @return 当前路由器实例，用于方法链式调用
     */
    func apply(mws: Array<JoyMiddlewareHandler>): JoyRouters
    func apply(mw: JoyMiddlewareFunc): JoyRouters {
        apply(JoyMiddlewareFuncHandler(mw))
    }

    /**
     * 创建一个带有中间件栈副本的新内联路由器。这对于使用额外中间件集合的
     * 同一路径上的一组处理器非常有用。
     *
     * @param relativePath 新组的相对路径
     * @return 新的路由器组实例
     */
    func group(relativePath: String): JoyRouters

    /**
     * 通过完整路径查找组
     *
     * @param path 要查找的组的完整路径
     * @return 匹配的路由器组
     */
    func findGroup(path: String): JoyRouters

    /**
     * 递归创建一组按 '/' 分割的路由。调用 createGroups("/a/b/c") 等同于
     * 调用 group("/a").group("/b").group("/c")
     *
     * @param path 用于创建组的路径
     * @return 最后创建的路由器组
     */
    func createGroups(path: String): JoyRouters

    /**
     * 用于在提供的函数内定义具有公共前缀的路由。
     * 它重用 group 方法来创建子路由器。
     *
     * @param relativePath 路由组的相对路径
     * @param fn 用于在组内定义路由的函数
     * @return 创建的路由器组
     */
    func route(relativePath: String, fn: (router: JoyRouters) -> Unit): JoyRouters {
        let g = group(relativePath)
        fn(g)
        g
    }

    /**
     * 获取路由基础前缀路径
     *
     * @return 基础前缀路径
     */
    func basePath(): String

    /**
     * 添加匹配 `GET` HTTP 方法的路由 `pattern` 来执行 `handler`。
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    func get(pattern: String, handler: JoyRequestHandler): JoyRouters
    func get(pattern: String, handler: JoyRequestHandlerFunc): JoyRouters {
        get(pattern, JoyFuncHandler(handler))
    }

    /**
     * 添加匹配 `POST` HTTP 方法的路由 `pattern` 来执行 `handler`。
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    func post(pattern: String, handler: JoyRequestHandler): JoyRouters
    func post(pattern: String, handler: JoyRequestHandlerFunc): JoyRouters {
        post(pattern, JoyFuncHandler(handler))
    }

    /**
     * 添加匹配 `PUT` HTTP 方法的路由 `pattern` 来执行 `handler`。
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    func put(pattern: String, handler: JoyRequestHandler): JoyRouters
    func put(pattern: String, handler: JoyRequestHandlerFunc): JoyRouters {
        put(pattern, JoyFuncHandler(handler))
    }

    /**
     * 添加匹配 `DELETE` HTTP 方法的路由 `pattern` 来执行 `handler`。
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    func delete(pattern: String, handler: JoyRequestHandler): JoyRouters
    func delete(pattern: String, handler: JoyRequestHandlerFunc): JoyRouters {
        delete(pattern, JoyFuncHandler(handler))
    }

    /**
     * 添加匹配 `PATCH` HTTP 方法的路由 `pattern` 来执行 `handler`。
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    func patch(pattern: String, handler: JoyRequestHandler): JoyRouters
    func patch(pattern: String, handler: JoyRequestHandlerFunc): JoyRouters {
        patch(pattern, JoyFuncHandler(handler))
    }

    /**
     * 添加匹配 `OPTIONS` HTTP 方法的路由 `pattern` 来执行 `handler`。
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    func options(pattern: String, handler: JoyRequestHandler): JoyRouters
    func options(pattern: String, handler: JoyRequestHandlerFunc): JoyRouters {
        options(pattern, JoyFuncHandler(handler))
    }

    /**
     * 添加匹配 `HEAD` HTTP 方法的路由 `pattern` 来执行 `handler`。
     *
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    func head(pattern: String, handler: JoyRequestHandler): JoyRouters
    func head(pattern: String, handler: JoyRequestHandlerFunc): JoyRouters {
        head(pattern, JoyFuncHandler(handler))
    }

    /**
     * 添加匹配 `methods` 中 HTTP 方法的路由 `pattern` 来执行 `handler`。
     *
     * @param methods HTTP 方法数组
     * @param pattern 路由模式
     * @param handler 请求处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    func handle(methods: Array<String>, pattern: String, handler: JoyRequestHandler): JoyRouters
    func handle(methods: Array<String>, pattern: String, handler: JoyRequestHandlerFunc): JoyRouters {
        handle(methods, pattern, JoyFuncHandler(handler))
    }

    /**
     * 从给定的文件系统 `root` 提供 URL 路径为 `relativePath` 的文件。
     *
     * @param relativePath 相对 URL 路径
     * @param root 本地文件系统根目录
     * @return 当前路由器实例，用于方法链式调用
     */
    func staticFs(relativePath: String, root: String): JoyRouters

    /**
     * 注册单个路由，使用 URL 路径 `relativePath` 来提供本地文件系统的单个文件。
     *
     * @param relativePath 相对 URL 路径
     * @param filepath 本地文件系统文件路径
     * @return 当前路由器实例，用于方法链式调用
     */
    func staticFile(relativePath: String, filepath: String): JoyRouters

    /**
     * 添加匹配 `GET` HTTP 方法的路由 `pattern` 来处理 WebSocket 请求。
     *
     * @param pattern 路由模式
     * @param handler WebSocket 处理器
     * @return 当前路由器实例，用于方法链式调用
     */
    func websocket(pattern: String, handler: JoyWebSocketHandler): JoyRouters

    /**
     * 打印路由树
     *
     * @return 路由树的字符串表示
     */
    func dump(): String
}
