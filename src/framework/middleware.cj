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
import std.sort.sort
import cjoy.framework.api.JoyMiddlewareHandler
/**
 * 中间件处理器注册表，用于注册中间件处理器
 */
public class JoyMiddlewares {
    // 同一个分组可以注册多个中间件，因此值使用列表保存
    private static let MIDDLEWARES: HashMap<String, ArrayList<JoyMiddlewareHandler>> = HashMap()

    /**
     * 为由宏生成的代码添加中间件处理器
     *
     * @param groups 要注册中间件的组路径数组
     * @param mw 要添加的中间件处理器
     */
    public static func addHandler(groups: Array<String>, mw: JoyMiddlewareHandler): Unit {
        for (group in groups) {
            if (let Some(handlers) <- MIDDLEWARES.get(group)) {
                handlers.add(mw)
            } else {
                let handlers = ArrayList<JoyMiddlewareHandler>()
                handlers.add(mw)
                MIDDLEWARES.add(group, handlers)
            }
        }
    }

    /**
     * 将所有中间件处理器注册到 Joy 引擎实例
     *
     * @param joy 要注册中间件的 Joy 引擎实例
     */
    public static func registerTo(joy: Joy): Unit {
        // 父分组必须先于子分组处理，这样子分组才能继承父分组的中间件
        let paths = ArrayList<String>()
        for ((path, _) in MIDDLEWARES) {
            paths.add(path)
        }
        sort(paths, by: {a, b =>
            if (a.size != b.size) {
                a.size.compare(b.size)
            } else {
                a.compare(b)
            }
        })

        for (path in paths) {
            if (let Some(handlers) <- MIDDLEWARES.get(path)) {
                let r = joy.router.createGroups(path)
                for (handler in handlers) {
                    r.use(handler)
                }
            }
        }
    }

    /**
     * 清空已注册的中间件，仅用于测试
     */
    static func clear(): Unit {
        MIDDLEWARES.clear()
    }
}
