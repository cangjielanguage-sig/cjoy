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
import std.collection.HashMap
import std.io.ByteBuffer
import stdx.encoding.json.stream.{JsonSerializable, JsonWriter}
import cjoy.utils.{MapToString, MapListGetFunc, converterMap}
import cjoy.utils.ast.parserAttrs

/**
 * 宏处理的 JSON 字段元数据
 * - originName: 原始字段名
 * - newName: 自定义 JSON 键名
 * - ignore: 是否跳过此字段
 * - omitempty: 是否省略空值
 * - timeformat: 日期时间格式字符串
 * - raw: 作为原始字节反序列化
 * - description: schema 的字段描述
 * - required: schema 中字段是否必需
 * - requiredSet: 是否显式配置了 required
 * - schema: 自定义 schema 字符串
 */
class JsonFieldInfo {
    // 原始字段名
    let originName: String
    // 自定义 JSON 键名
    var newName: String = ""
    // 是否跳过此字段
    var ignore: Bool = false
    // 是否省略空值
    var omitempty: Bool = false
    // 日期时间格式字符串
    var timeformat: String = ""
    // 是否作为原始字节反序列化
    var raw: Bool = false

    // schema 的字段描述
    var description: String = ""
    // schema 中字段是否必需
    var required: Bool = true
    // 是否显式配置了 required
    var requiredSet: Bool = false
    // 自定义 schema 字符串
    var schema: String = ""

    /**
     * 创建字段元数据
     *
     * @param name 原始字段名
     */
    init(name: String) {
        this.originName = name
    }

    /**
     * 获取字段的 JSON 键名，忽略的字段返回空字符串
     *
     * @return JSON 键名
     */
    func jsonKeyName(): String {
        if (ignore) {
            return ""
        }
        if (newName != "") {
            return newName
        }
        return originName
    }

    /**
     * 解析 JsonField 宏属性并更新字段元数据
     *
     * @param attr 宏属性令牌
     */
    func parseAttr(attr: Tokens): Unit {
        let map: MapToString = parserAttrs(attr,
            validKeys: ["name", "ignore", "omitempty", "timeformat", "raw", "description", "required", "schema"],
            macroName: "JsonField")
        this.newName = map.getString("name") ?? ""
        this.ignore = map.getBool("ignore") ?? false
        this.omitempty = map.getBool("omitempty") ?? false
        this.raw = map.getBool("raw") ?? false
        this.timeformat = map.getString("timeformat") ?? ""

        this.description = map.getString("description") ?? ""
        match (map.getBool("required")) {
            case Some(value) =>
                this.required = value
                this.requiredSet = true
            case None => ()
        }
        /* schema 形如：
        {
            "type": "integer",
            "description": "description"
        }
         */
        this.schema = match (map.getMap("schema")) {
            case Some(val) =>
                let stream = ByteBuffer()
                let writer = JsonWriter(stream)
                let x: HashMap<String, JsonSerializable> = converterMap(val);
                writer.writeValue(x)
                writer.flush()
                String.fromUtf8(stream.bytes())
            case _ => ""
        }
    }

    /**
     * 解析 JsonField 宏属性并缓存字段元数据
     *
     * @param attr 宏属性令牌
     * @param input 字段声明令牌
     * @throws Exception 如果宏不是用于类或结构体的字段
     */
    public static func parse(attr: Tokens, input: Tokens): Unit {
        assertParentContext("Json")
        let varDecl: Decl = parseDecl(input)
        if (!(varDecl is VarDecl)) {
            diagReport(DiagReportLevel.ERROR, input, "JsonField macro only using for the var field of struct or class",
                "")
            throw Exception("JsonField macro only using for the var field of struct or class")
        }
        let varId: String = varDecl.identifier.value

        let info = JsonFieldInfo(varId)
        info.parseAttr(attr)
        JsonInfoCache.addCache(varId, info)
    }
}

/**
 * 为字段生成 JSON 序列化/反序列化令牌的基础类
 *
 * - varId: 字段标识符令牌
 * - varType: 字段类型节点
 * - info: JSON 字段元数据
 * - isOption: 字段类型是否为 Option
 * - notSchema: 字段类型是否没有 schema（Any, HashMap）
 */
open class JsonFieldGenerator {
    protected let varId: Token
    protected let varType: TypeNode
    protected let info: JsonFieldInfo
    private let isOption: Bool
    private let notSchema: Bool

    /**
     * 创建字段生成器
     *
     * @param vd 字段声明
     * @param info JSON 字段元数据
     */
    init(vd: VarDecl, info: JsonFieldInfo) {
        this.varId = vd.identifier
        this.varType = vd.declType
        this.info = info

        let vtypeTokens = varType.toTokens()
        let vtypeName = vtypeTokens[0].value
        this.isOption = vtypeName == "Option" || vtypeName == "?"
        this.notSchema = vtypeName == "Any" || vtypeName == "HashMap"
    }

    /**
     * 生成字段序列化语句令牌
     *
     * @return 序列化语句令牌
     */
    public open func genSerializeTokens(): Tokens {
        quote(writer.writeName($(info.jsonKeyName())).writeValue($(varId))
        )
    }

    /**
     * 生成字段反序列化 case 分支令牌
     *
     * @return 反序列化 case 分支令牌
     */
    public open func genDeserializeTokens(): Tokens {
        quote(case $(info.jsonKeyName()) => obj.$(varId) = reader.readValue<$(varType)>()
        )
    }

    /**
     * 生成字段的 schema 令牌，无 schema 的字段返回空令牌
     *
     * @return schema 令牌
     */
    public func genSchemaTokens(): Tokens {
        if (info.schema != "") {
            return quote(JsonSchemaInfo($(info.jsonKeyName()), schema: $(info.schema)))
        }

        if (notSchema) {
            return Tokens()
        }

        // 未显式配置时 Option 字段默认不要求出现；显式配置以注解为准
        let required = if (info.requiredSet) { info.required } else { !isOption }
        quote(JsonSchemaInfo($(info.jsonKeyName()), schemaType:JsonTool.getSchema<$(varType)>(), description:$(info.description), required: $required))
    }
}
