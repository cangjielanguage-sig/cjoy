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
 * Any 类型字段的 JSON 字段生成器
 * 处理 Any 类型字段的序列化和反序列化
 */
class AnyJsonFieldGenerator <: JsonFieldGenerator {
    init(vd: VarDecl, info: JsonFieldInfo) {
        super(vd, info)
    }

    public override func genSerializeTokens(): Tokens {
        // 非 JsonSerializable 值写 null，避免整个键被静默丢弃
        quote(match ($(varId)) {
            case obj: JsonSerializable => writer.writeName($(info.jsonKeyName())).writeValue(obj)
            case _ => writer.writeName($(info.jsonKeyName())).writeNullValue()
        }
        )
    }

    public override func genDeserializeTokens(): Tokens {
        if (info.raw) {
            quote(case $(info.jsonKeyName()) => obj.$(varId) = reader.readValueBytes()
            )
        } else {
            quote(case $(info.jsonKeyName()) => obj.$(varId) = JsonTool.fromJsonToSerializable(reader)
            )
        }
    }
}