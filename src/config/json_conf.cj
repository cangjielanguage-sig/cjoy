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
import std.fs.{File, OpenMode}
import std.io.{ByteBuffer, readToEnd}
import stdx.encoding.json.stream.{JsonReader}
import cjoy.json.JsonTool

/**
 * JSON 文件配置
 */
public class JsonConfigLoader <: ConfigLoader {
    /**
     * 创建 JSON 文件配置加载器
     *
     * @param filePath JSON 配置文件路径
     * @param priorityNum 配置优先级，默认值为 1
     */
    public JsonConfigLoader(let filePath: String, let priorityNum!: Int = 1) {}

    /**
     * 从 JSON 文件加载配置，并将键名转换为 kebab-case
     *
     * @return 加载的配置映射
     */
    public func load(): Map<String, Any> {
        let data = HashMap<String, Any>()
        try (fs: File = File(filePath, OpenMode.Read)) {
            var stream = ByteBuffer()
            stream.write(readToEnd(fs))
            let reader = JsonReader(stream)
            let d = JsonTool.fromJsonToAny(reader)
            match (d) {
                case x: Map<String, Any> => data.add(all: x)
                case _ => ()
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
