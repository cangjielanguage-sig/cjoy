/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.config

import std.collection.{HashMap, Map}

/**
 * 应用程序命令行参数配置
 */
public class ArgConfigLoader <: ConfigLoader {
    /**
     * 创建命令行参数配置加载器
     *
     * @param args 命令行参数数组，形如 -Dkey=value
     * @param priorityNum 配置优先级，默认值为 50
     */
    public ArgConfigLoader(let args: Array<String>, let priorityNum!: Int = 50) {}

    /**
     * 解析命令行参数中的 -Dkey=value 配置项，并将键名转换为 kebab-case
     *
     * @return 加载的配置映射
     * @throws ConfigException 如果配置表达式无效
     */
    public func load(): Map<String, Any> {
        let data = HashMap<String, Any>()
        for (arg in args) {
            if (arg.startsWith("-D") && let Some(pos) <- arg.indexOf("=") && pos > 2) {
                // 需要考虑value中存在=
                let key = arg[2..pos]
                let value = arg[(pos + 1)..]
                if (value == "\${${key}}" || value.startsWith("\${${key}:")) {
                    // 循环引用
                    throw ConfigException("the config express is invalid, circular reference, ${key}")
                }
                let cfgKey = splitKey(key)
                addToData(data, arg, cfgKey, value)
            }
        }
        convertKeys(data)
        data
    }

    /**
     * 配置优先级
     *
     * @return 优先级数值
     */
    public prop priority: Int {
        get() {
            priorityNum
        }
    }
}
