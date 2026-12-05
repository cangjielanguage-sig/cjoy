/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

macro package cjoy.json.macros

import std.ast.*

/**
 * DateTime 类型字段的 JSON 字段生成器，支持自定义时间格式。
 */
class DateTimeJsonFieldGenerator <: JsonFieldGenerator {
    /**
     * 创建生成器
     *
     * @param vd 字段声明
     * @param info JSON 字段元数据
     */
    init(vd: VarDecl, info: JsonFieldInfo) {
        super(vd, info)
    }

    /**
     * 生成字段序列化语句令牌，指定 timeformat 时按格式输出，否则使用 ISO 格式
     *
     * @return 序列化语句令牌
     */
    public override func genSerializeTokens(): Tokens {
        // ISO8601 不是仓颉 DateTime 格式串，使用默认的 ISO 序列化/反序列化
        if (info.timeformat != "" && info.timeformat != "ISO8601") {
            return quote(
                writer.writeName($(info.jsonKeyName())).writeValue($(varId).format($(info.timeformat)))
         )
        }
        quote(writer.writeName($(info.jsonKeyName())).writeValue($(varId).toString())
      )
    }

    /**
     * 生成字段反序列化 case 分支令牌，指定 timeformat 时按格式解析，否则使用 ISO 格式
     *
     * @return 反序列化 case 分支令牌
     */
    public override func genDeserializeTokens(): Tokens {
        if (info.timeformat != "" && info.timeformat != "ISO8601") {
            return quote(case $(info.jsonKeyName()) => obj.$(varId) = DateTime.parse(reader.readValue<String>(), $(info.timeformat))
            )
        }
        quote(case $(info.jsonKeyName()) => obj.$(varId) = DateTime.parse(reader.readValue<String>())
        )
    }
}
