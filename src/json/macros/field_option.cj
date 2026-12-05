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
 * Option 类型字段的 JSON 字段生成器，支持 omitempty 选项。
 */
class OptionJsonFieldGenerator <: JsonFieldGenerator {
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
     * 生成字段序列化语句令牌，omitempty 为空时跳过 None
     *
     * @return 序列化语句令牌
     */
    public override func genSerializeTokens(): Tokens {
        if (info.omitempty) {
            return quote(
            if (let Some(_) <- $(varId)) {
               writer.writeName($(info.jsonKeyName())).writeValue($(varId))
            }
         )
        }
        super.genSerializeTokens()
    }
}
