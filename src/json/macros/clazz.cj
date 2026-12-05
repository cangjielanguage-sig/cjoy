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
import std.io.ByteBuffer
import std.collection.ArrayList
import stdx.encoding.json.stream.JsonWriter
import cjoy.utils.ast.{ClassGenentor, parserAttrs}
import cjoy.utils.{MapToString, MapListGetFunc}

/**
 * Json 宏的类信息，负责生成序列化、反序列化和 schema 相关方法令牌。
 */
class JsonClassInfo {
    // 类的标识符令牌
    let classId: Token
    // 字段生成器列表
    let fields: ArrayList<JsonFieldGenerator>
    // 类或结构体的描述
    let description: String
    // 父类名称
    let superClass: String
    // 用于区分子类型的字段名
    let subTypeField: String
    // 是否通过字段存在性区分亚型
    let subTypeAs: ?Bool
    // 子类型名称映射
    let subTypes: ?MapToString

    // 是否为 class（否则为 struct）
    let isClass: Bool
    // 声明是否带有 open 修饰符
    let isOpen: Bool

    /**
     * 创建类信息并解析宏属性
     *
     * @param attr 宏属性令牌，可为空
     * @param classId 类的标识符令牌
     * @param vars 字段声明列表
     * @param isClass 是否为 class
     * @param isOpen 声明是否带有 open 修饰符
     * @throws Exception 当子类型属性配置无效时报告诊断错误
     */
    init(attr: ?Tokens, classId: Token, vars: ArrayList<VarDecl>, isClass: Bool, isOpen: Bool) {
        this.classId = classId
        this.fields = ArrayList<JsonFieldGenerator>()
        for (vd in vars) {
            this.fields.add(JsonInfoCache.create(vd))
        }
        this.isClass = isClass
        this.isOpen = isOpen

        if (attr.isSome()) {
            let map: MapToString = parserAttrs(attr.getOrThrow(),
                validKeys: ["description", "superClass", "subTypeField", "subTypeAs", "subTypes"], macroName: "Json")
            this.description = map.getString("description") ?? ""
            this.superClass = map.getString("superClass") ?? ""
            this.subTypeField = map.getString("subTypeField") ?? ""
            this.subTypes = map.getMap("subTypes")
            this.subTypeAs = map.getBool("subTypeAs")
            checkAttrs(attr.getOrThrow())
        } else {
            this.description = ""
            this.superClass = ""
            this.subTypeField = ""
            this.subTypes = None
            this.subTypeAs = None
        }
    }

    private func checkAttrs(attr: Tokens): Unit {
        if (this.subTypeField != "") {
            if (this.subTypes.isNone()) {
                diagReport(DiagReportLevel.ERROR, attr, "miss subTypes attribute",
                    "attribute subTypes and subTypeField must exist simultaneously")
            }
        }
        if (this.subTypes.isSome()) {
            if (this.subTypeField == "" && this.subTypeAs.isNone()) {
                diagReport(DiagReportLevel.ERROR, attr, "miss subTypeField attribute",
                    "attribute subTypes and subTypeField/subTypeAs must exist simultaneously")
            }
        }
    }

    private func getAllSerializeTokens(): Tokens {
        var tokens = Tokens()
        for (f in this.fields) {
            if (f.info.jsonKeyName() == "") {
                continue
            }
            tokens += f.genSerializeTokens()
        }
        tokens
    }

    private func getAllDeserializeTokens(): Tokens {
        var tokens = Tokens()
        for (f in this.fields) {
            if (f.info.jsonKeyName() == "") {
                continue
            }
            tokens += f.genDeserializeTokens()
        }
        tokens
    }

    /**
     * 生成 toJson / write 序列化方法令牌
     *
     * @return 序列化方法令牌
     */
    func genSerializeFunc(): Tokens {
        let serTokens = getAllSerializeTokens()
        var callSuperTokens = Tokens()
        if (superClass != "") {
            callSuperTokens = quote(super.write(writer))
        }
        let openToken = if (isOpen) {
            quote(open)
        } else {
            Tokens()
        }
        quote(
            public $(openToken) func toJson(writer: JsonWriter): Unit {
                writer.startObject()
                $(callSuperTokens)
                write(writer)
                writer.endObject()
            }

            protected $(openToken) func write(writer: JsonWriter): Unit {
                 $(serTokens)
            }
        )
    }

    private func genDeserializeForSubTypeField(): Tokens {
        var subTypeTokens = Tokens()
        for ((k, v) in subTypes.getOrThrow()) {
            let x = Token(TokenKind.IDENTIFIER, v.toString())
            subTypeTokens += quote(case $k => $x.fromJson(nr)
            )
        }
        let bodyTokens = genSubTypeFieldBodyTokens(this.subTypeField)
        quote(
            public static func fromJson(reader: JsonReader): $(classId) {
                var buffer = ByteBuffer()
                buffer.writeByte(b'{')
                var subType = ""
                var num = 0
                while (let Some(v) <- reader.peek()) {
                    match (v) {
                        case BeginObject =>
                            reader.startObject()
                            $(bodyTokens)
                            reader.endObject()
                            break
                        case _ => throw Exception("the token is not start object")
                    }
                }
                buffer.writeByte(b'}')
                let nr = JsonReader(buffer)
                match (subType) {
                    $subTypeTokens
                    case _ => throw Exception("unknown field value $subTypeField:${subType}")
                }
            }
        )
    }

    /**
     * 生成 subTypeField 方案的对象体解析代码。
     *
     * @param subTypeField 子类型字段名
     * @return 对象体解析语句序列
     */
    private func genSubTypeFieldBodyTokens(subTypeField: String): Tokens {
        quote(while (reader.peek() != EndObject) {
                                let name = reader.readName()
                                num++
                                if (num > 1) {
                                    buffer.writeByte(b',')
                                }
                                buffer.writeByte(b'"')
                                buffer.write(name.toArray())
                                buffer.writeByte(b'"')
                                buffer.writeByte(b':')
                                match (name) {
                                    case $subTypeField =>
                                        subType = reader.readValue<String>()
                                        // 鉴别器值已解码，需重新转义后写回中间 JSON
                                        let sw = JsonWriter(buffer)
                                        sw.writeValue(subType)
                                        sw.flush()
                                    case _ =>
                                        buffer.write(reader.readValueBytes())
                                }
                            })
    }

    private func genDeserializeForSubTypeAs(): Tokens {
        var subTypeTokens = Tokens()
        var subTypeMatchTokens = Tokens()
        for ((k, v) in subTypes.getOrThrow()) {
            let x = Token(TokenKind.IDENTIFIER, v.toString())
            subTypeTokens += quote(if (exists.get($k).isSome()) {return $x.fromJson(nr)}
            )
            subTypeMatchTokens += quote(case $k => 
                exists.add($k, true)
                buffer.write(reader.readValueBytes())
            )
        }
        let bodyTokens = genSubTypeAsBodyTokens(subTypeMatchTokens)
        quote(
            public static func fromJson(reader: JsonReader): $(classId) {
                var buffer = ByteBuffer()
                buffer.writeByte(b'{')
                var exists: HashMap<String, Bool> = HashMap()
                var num = 0
                while (let Some(v) <- reader.peek()) {
                    match (v) {
                        case BeginObject =>
                            reader.startObject()
                            $(bodyTokens)
                            reader.endObject()
                            break
                        case _ => throw Exception("the token is not start object")
                    }
                }
                buffer.writeByte(b'}')
                let nr = JsonReader(buffer)
                $subTypeTokens
                throw Exception("unknown subtype")
            }
        )
    }

    /**
     * 生成 subTypeAs 方案的对象体解析代码。
     *
     * @param subTypeMatchTokens 子类型字段匹配分支序列
     * @return 对象体解析语句序列
     */
    private func genSubTypeAsBodyTokens(subTypeMatchTokens: Tokens): Tokens {
        quote(while (reader.peek() != EndObject) {
                                let name = reader.readName()
                                num++
                                if (num > 1) {
                                    buffer.writeByte(b',')
                                }
                                buffer.writeByte(b'"')
                                buffer.write(name.toArray())
                                buffer.writeByte(b'"')
                                buffer.writeByte(b':')
                                match (name) {
                                    $subTypeMatchTokens
                                    case _ => 
                                        buffer.write(reader.readValueBytes())
                                }
                            })
    }

    private func genDeserializeForClass(): Tokens {
        var callSuperTokens = Tokens()
        if (superClass != "") {
            let superId = Token(TokenKind.IDENTIFIER, superClass)
            callSuperTokens = quote(&& $(superId).read(obj, name, reader))
        }
        quote(
            public static func fromJson(reader: JsonReader): $(classId) {
                var obj = $(classId)()
                while (let Some(v) <- reader.peek()) {
                    match (v) {
                        case BeginObject =>
                            reader.startObject()
                            while (reader.peek() != EndObject) {
                                let name = reader.readName()
                                let skip = read(obj, name, reader)$(callSuperTokens)
                                if (skip) { reader.skip() }
                            }
                            reader.endObject()
                            break
                        case _ => throw Exception("the token is not start object")
                    }
                }
                obj
            }
        )
    }

    // 生成结构体的字段读取循环，单独抽取以降低函数嵌套层次
    private func genStructFieldLoop(deserTokens: Tokens): Tokens {
        quote(
            while (reader.peek() != EndObject) {
                let name = reader.readName()
                match (name) {
                    $(deserTokens)
                    case _ => reader.skip()
                }
            }
        )
    }

    private func genDeserializeForStruct(deserTokens: Tokens): Tokens {
        let fieldLoop = genStructFieldLoop(deserTokens)
        quote(
            public static func fromJson(reader: JsonReader): $(classId) {
                var obj = $(classId)()
                while (let Some(v) <- reader.peek()) {
                    match (v) {
                        case BeginObject =>
                            reader.startObject()
                            $(fieldLoop)
                            reader.endObject()
                            break
                        case _ => throw Exception("the token is not start object")
                    }
                }
                obj
            }
        )
    }

    /**
     * 生成 fromJson / read 反序列化方法令牌
     *
     * @return 反序列化方法令牌
     */
    func genDeserializeFunc(): Tokens {
        let deserTokens = getAllDeserializeTokens()
        if (isClass) {
            var res = quote(
                protected static func read(obj: $(classId), name: String, reader: JsonReader): Bool {
                    match (name) {
                        $(deserTokens)
                        case _ => return true
                    }
                    return false
                }
            )
            if (subTypeField != "") {
                res += genDeserializeForSubTypeField()
            } else if (subTypeAs.isSome()) {
                res += genDeserializeForSubTypeAs()
            } else {
                res += genDeserializeForClass()
            }
            res
        } else {
            // struct is inmutable
            genDeserializeForStruct(deserTokens)
        }
    }

    /**
     * 生成 schemaInfos / toSchema / toJsonSchema 方法令牌
     *
     * @return schema 方法令牌
     */
    func genToSchemaFunc(): Tokens {
        var tokens = Tokens()
        for (f in this.fields) {
            if (f.info.jsonKeyName() == "") {
                continue
            }
            let ts = f.genSchemaTokens()
            if (ts.size == 0) {
                continue
            }
            if (tokens.size > 0) {
                tokens += Token(TokenKind.COMMA)
                tokens += Token(TokenKind.NL)
            }
            tokens += ts
        }
        var arrTokens = Tokens()
        if (tokens.size != 0) {
            arrTokens = quote([$tokens])
        }
        var callSuperTokens = Tokens()
        if (superClass != "") {
            let superId = Token(TokenKind.IDENTIFIER, superClass)
            callSuperTokens = quote(arr.add(all:$(superId).schemaInfos()))
        }
        quote(
            protected static func schemaInfos(): Array<JsonSchemaInfo> {
                let arr = ArrayList<JsonSchemaInfo>($arrTokens)
                $callSuperTokens
                arr.toArray()
            }

            public static func toSchema(): JsonSchemaType {
                JsonSchemaType.Obj($(classId).schemaInfos())
            }

            public static func toJsonSchema(): JsonSerializable {
                toSchema().toJson(description: $description)
            }
        )
    }

    /**
     * 解析 Json 宏，生成带序列化、反序列化和 schema 方法的类/结构体声明
     *
     * @param attr 宏属性令牌，可为空
     * @param input 类或结构体声明令牌
     * @return 处理后的声明令牌
     */
    public static func parse(attr: ?Tokens, input: Tokens): Tokens {
        let (decl, pos) = parseDeclFragment(input)
        let classGen = ClassGenentor("Json", decl)

        let ident = decl.identifier
        let classInfo = JsonClassInfo(attr, ident, classGen.variables, classGen.isClass, classGen.isOpen)
        let superTokens = quote(JsonSerializable & JsonDeserializable<$(classInfo.classId)> & Jsonable)

        let serTokens = classInfo.genSerializeFunc()
        let deserTokens = classInfo.genDeserializeFunc()
        let schemaTokens = classInfo.genToSchemaFunc()
        let bindTokens = quote(
            $(serTokens)
            $(deserTokens)
            $(schemaTokens)
        )
        let tokens = classGen.genTokens(superTokens, bindTokens)
        JsonInfoCache.clear()

        tokens + Token(TokenKind.NL) + input[pos..]
    }
}
