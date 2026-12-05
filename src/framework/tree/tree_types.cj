/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.framework.tree

import std.collection.{ArrayList, HashMap}
import cjoy.log.macros.*

/**
 * 表示存储处理器、模式和参数键的路由端点
 *
 * @param T 处理器类型
 */
class Endpoint<T> <: ToString {
    /**
     * 创建新的端点实例
     *
     * @param handler 路由处理器
     * @param pattern URL 模式
     * @param paramKeys 路由的参数键
     */
    Endpoint(let handler: T, let pattern: String, let paramKeys: Array<String>) {
    }

    /**
     * 将端点转换为字符串表示
     *
     * @return 端点的字符串表示
     */
    public func toString(): String {
        return "(pattern:${pattern},paramKeys:${paramKeys})"
    }
}

/**
 * 端点映射的类型别名，键是 HTTP 方法，值是 Endpoint
 *
 * @param T 处理器的类型
 */
type Endpoints<T> = HashMap<String, Endpoint<T>>

/**
 * 存储匹配路由数据的路由信息
 *
 * @param T 处理器的类型
 */
public class RouteInfo<T> {
    /**
     * 创建路由信息。
     *
     * @param pattern 匹配到的路由模式
     * @param patterns 同一路径下匹配到的所有路由模式
     * @param routeParamKeys 路由参数名列表
     * @param routeParamValues 路由参数值列表，与参数名一一对应
     * @param methodsAllowed 该路径允许的方法列表
     * @param methodNotAllowed 是否因方法不匹配而拒绝
     * @param handler 匹配到的处理器
     */
    public RouteInfo(
        public var pattern!: String = "",
        public let patterns!: ArrayList<String> = ArrayList(),
        public let routeParamKeys!: ArrayList<String> = ArrayList(),
        public var routeParamValues!: ArrayList<String> = ArrayList(),
        public let methodsAllowed!: ArrayList<String> = ArrayList(),
        public var methodNotAllowed!: Bool = false,
        public var handler!: ?T = None
    ) {
    }

    /**
     * 获取路由参数映射
     *
     * @return 路由参数的映射
     */
    public func getParams(): HashMap<String, String> {
        let paramMap: HashMap<String, String> = HashMap()
        if (!routeParamKeys.isEmpty()) {
            if (routeParamKeys.size != routeParamValues.size) {
                @JoyLogError("parameter list length mismatch when find route target")
                throw Exception("parameter list length mismatch")
            }
            for (idx in 0..routeParamKeys.size) {
                paramMap[routeParamKeys[idx]] = routeParamValues[idx]
            }
        }
        paramMap
    }
}

/**
 * 路由树的节点类型
 */
type NodeType = Int

const NT_STATIC: NodeType = 0
const NT_REGEXP: NodeType = 1
const NT_PARAM: NodeType = 2
const NT_CATCH_ALL: NodeType = 3

// 与 JoyHttpConsts.METHOD_OPTIONS 保持一致；此处独立定义，避免路由树反向依赖 cjoy.framework 包。
const METHOD_OPTIONS: String = "OPTIONS"

extend NodeType {
    /**
     * 获取节点类型的字符串表示
     *
     * @return 节点类型名称（static/regex/param/catchAll，未知类型返回空字符串）
     */
    public func str(): String {
        match (this) {
            case 0 => "static"
            case 1 => "regex"
            case 2 => "param"
            case 3 => "catchAll"
            case _ => ""
        }
    }
}
