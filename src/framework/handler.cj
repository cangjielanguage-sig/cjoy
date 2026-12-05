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

import std.collection.ArrayList
import cjoy.framework.api.JoyRequestHandler
import cjoy.framework.api.{JoyRequestHandlerFunc, JoyFuncHandler, JoyContext, JoyHttpConsts }
import cjoy.ioc.BeanFactoryManager

/**
 * 默认的 OPTIONS 请求处理器
 */
public class JoyOptionsHandler <: JoyRequestHandler {
    public static let INSTANCE = JoyOptionsHandler()

    /**
     * 处理 OPTIONS 请求，返回 Allow 头并以 200 OK 响应
     *
     * @param ctx 请求/响应上下文
     */
    public func handle(ctx: JoyContext): Unit {
        if (let Some(methods) <- ctx.getCtxParam<Collection<String>>("methods")) {
            let allow = String.join(methods.toArray(), delimiter: ",")
            ctx.header(JoyHttpConsts.HEADER_ALLOW, allow)
        }
        ctx.ok()
    }
}

/**
 * 用于注册路由处理器的处理器注册表
 */
public class JoyHandlers {
    private static let HANDLERS: ArrayList<(String, Array<String>, JoyRequestHandler)> = ArrayList()

    /**
     * 为由宏生成的代码添加处理器
     *
     * @param path 路由路径
     * @param methods HTTP 方法
     * @param handler 请求处理器
     */
    public static func addHandler(path: String, methods: Array<String>, handler: JoyRequestHandler): Unit {
        HANDLERS.add((path, methods, handler))
    }

    /**
     * 为由宏生成的代码添加处理器函数
     *
     * @param path 路由路径
     * @param methods HTTP 方法
     * @param handler 请求处理器函数
     */
    public static func addHandler(path: String, methods: Array<String>, handler: JoyRequestHandlerFunc): Unit {
        HANDLERS.add((path, methods, JoyFuncHandler(handler)))
    }

    /**
     * 将所有处理器注册到 Joy 引擎实例
     *
     * @param joy Joy 引擎实例
     */
    public static func registerTo(joy: Joy): Unit {
        // 依赖注入类需要先初始化
        BeanFactoryManager.initAllBeans()

        for (it in HANDLERS) {
            let (path, methods, handler) = it
            let rg = joy.router.findGroup(path)
            let rpath = path[rg.basePath().size..path.size]
            rg.handle(methods, rpath, handler)
        }
    }
}
