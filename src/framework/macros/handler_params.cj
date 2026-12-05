/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

macro package cjoy.framework.macros

import std.ast.*
import std.collection.*
import cjoy.utils.{MapToString, MapListGetFunc}
import cjoy.utils.ast.{parserAttrs, TypeNodeInfo}

open class ParamInfo {
    let macroName: String

    // 内容中的参数名称
    var name: String = ""

    // 声明参数的名称
    var pname: Token = Token()

    // 参数的类型信息
    var typeNode: TypeNodeInfo

    // 查询、postform、header 的默认值
    var defValue: String = ""

    var paramType: ?TypeNode = None

    // 日期时间的格式
    var timeformat: String = ""

    // 是否有具有默认值的函数参数的变量初始化节点
    var initExpr: ?Expr = None

    init(macroName: String) {
        this.macroName = macroName
        let supportTypes = "String, PrimitiveType, T <: JsonDeserializable, Option<T> where T <: JsonDeserializable>, Option<String>, ArrayList<String>, Array<String>"
        this.typeNode = TypeNodeInfo(supportTypes)
    }

    func parse(input: Tokens): Unit {
        let funcParam = FuncParam(input)
        parseFuncParam(funcParam)
    }

    func getName(): String {
        if (name != "") {
            return name
        }
        return pname.value
    }

    /**
     * 生成参数绑定语句。
     *
     * @return 生成的绑定语句标记
     * @throws Exception 如果未使用参数宏注解且参数不是 JoyContext ctx
     */
    public open func genTokens(): Tokens {
        if (typeNode.vtype.value == "JoyContext") {
            if (pname.value == "ctx") {
                Tokens()
            } else {
                quote(let $(pname) = ctx)
            }
        } else {
            throw Exception(
                "必须为参数 `${getName()}: ${typeNode.vtype.value}` 使用宏，如 @PathParam, @QueryParam")
        }
    }

    func getDefValue(): Tokens {
        if (defValue != "") {
            return quote($(defValue))
        }
        return quote(Option<String>.None)
    }

    func getTimeformat(): Tokens {
        if (timeformat != "") {
            return quote($(timeformat))
        }
        return quote(Option<String>.None)
    }

    func getType(): Tokens {
        match (paramType.getOrThrow()) {
            case x: PrefixType => quote(Option<$(x.baseType)>)
            case _ => paramType.getOrThrow().toTokens()
        }
    }

    func parseFuncParam(funcParam: FuncParam): Unit {
        pname = funcParam.identifier
        try {
            this.initExpr = funcParam.expr
        } catch (e: ASTException) {
        }
        this.paramType = funcParam.paramType
        typeNode.parse(funcParam.toTokens(), this.paramType.getOrThrow())
    }

    func parseAttr(attr: Tokens): Unit {
        let map: MapToString = parserAttrs(attr, validKeys: ["name", "timeformat", "default"], macroName: macroName)
        this.name = map.getString("name") ?? ""
        this.timeformat = map.getString("timeformat") ?? ""
        this.defValue = map.getString("default") ?? ""
    }
}

class PathParamVarGenerator <: ParamInfo {
    init() {
        super("PathParam")
    }

    public override func genTokens(): Tokens {
        let msg = "@PathParam ${pname.value} bind value failed, expected path parameter with a value"
        if (let Some(expr) <- this.initExpr) {
            quote(let $(pname) = $(getType()).bind(ctx.params, $(getName()), $(getDefValue()), $(getTimeformat())) ?? $expr )
        } else {
            quote(let $(pname) = $(getType()).bind(ctx.params, $(getName()), $(getDefValue()), $(getTimeformat())).getOrThrow({=>throw Exception($(msg))}) )
        }
    }
}

class QueryParamVarGenerator <: ParamInfo {
    init() {
        super("QueryParam")
    }

    public override func genTokens(): Tokens {
        let msg = "@QueryParam ${pname.value} bind value failed, expected query parameter with a value"
        if (let Some(expr) <- this.initExpr) {
            quote(let $(pname) = $(getType()).bind(ctx.httpContext.request.url.queryForm, $(getName()), $(getDefValue()), $(getTimeformat())) ?? $expr)
        } else {
            quote(let $(pname) = $(getType()).bind(ctx.httpContext.request.url.queryForm, $(getName()), $(getDefValue()), $(getTimeformat())).getOrThrow({=>throw Exception($(msg))}))
        }
    }
}

class PostFormParamVarGenerator <: ParamInfo {
    init() {
        super("PostFormParam")
    }

    public override func genTokens(): Tokens {
        let msg = "@PostFormParam ${pname.value} bind value failed, expected form parameter with a value"
        if (let Some(expr) <- this.initExpr) {
            quote(let $(pname) = $(getType()).bind(ctx.httpContext.request.form, $(getName()), $(getDefValue()), $(getTimeformat())) ?? $expr)
        } else {
            quote(let $(pname) = $(getType()).bind(ctx.httpContext.request.form, $(getName()), $(getDefValue()), $(getTimeformat())).getOrThrow({=>throw Exception($(msg))}))
        }
    }
}

class HeaderParamVarGenerator <: ParamInfo {
    init() {
        super("HeaderParam")
    }

    public override func genTokens(): Tokens {
        let msg = "@HeaderParam ${pname.value} bind value failed, expected request header with a value"
        if (let Some(expr) <- this.initExpr) {
            quote(let $(pname) = $(getType()).bind(ctx.httpContext.request.headers, $(getName()), $(getDefValue()), $(getTimeformat())) ?? $expr)
        } else {
            quote(let $(pname) = $(getType()).bind(ctx.httpContext.request.headers, $(getName()), $(getDefValue()), $(getTimeformat())).getOrThrow({=>throw Exception($(msg))}))
        }
    }
}

class CookieParamVarGenerator <: ParamInfo {
    init() {
        super("CookieParam")
    }

    public override func genTokens(): Tokens {
        let msg = "@CookieParam ${pname.value} bind value failed, expected cookie with a value"
        if (let Some(expr) <- this.initExpr) {
            quote(let $(pname) = $(getType()).bind(ctx.cookies, $(getName()), $(getDefValue()), $(getTimeformat())) ?? $expr)
        } else {
            quote(let $(pname) = $(getType()).bind(ctx.cookies, $(getName()), $(getDefValue()), $(getTimeformat())).getOrThrow({=>throw Exception($(msg))}))
        }
    }
}

class ContextParamVarGenerator <: ParamInfo {
    init() {
        super("ContextParam")
    }

    public override func genTokens(): Tokens {
        if (typeNode.vtype.value == "Option") {
            if (let Some(expr) <- this.initExpr) {
                quote(let $(pname): ?$(typeNode.genericType)= ctx.getCtxParam<$(typeNode.genericType)>($(getName())) ?? $expr)
            } else {
                quote(let $(pname): ?$(typeNode.genericType)= ctx.getCtxParam<$(typeNode.genericType)>($(getName())))
            }
        } else {
            let msg = "@ContextParam ${pname.value} bind value failed, expected context parameter with a value"
            if (let Some(expr) <- this.initExpr) {
                quote(let $(pname): $(typeNode.vtype)= ctx.getCtxParam<$(typeNode.vtype)>($(getName())) ?? $expr)
            } else {
                quote(let $(pname): $(typeNode.vtype)= ctx.getCtxParam<$(typeNode.vtype)>($(getName())).getOrThrow({=>throw Exception($(msg))}))
            }
        }
    }
}

class BodyParamVarGenerator <: ParamInfo {
    init() {
        super("BodyParam")
    }

    public override func genTokens(): Tokens {
        // body param
        if (typeNode.isStringType() || typeNode.isOptionStringType()) {
            if (let Some(expr) <- this.initExpr) {
                return quote(let $(pname) = ctx.bindStringBody() ?? $expr)
            } else {
                return quote(let $(pname) = ctx.readString())
            }
        }
        if (typeNode.vtype.value == "Option") {
            if (let Some(expr) <- this.initExpr) {
                quote(let $(pname): ?$(typeNode.genericType) = ctx.readJson<$(typeNode.genericType)>() ?? $expr)
            } else {
                quote(let $(pname): ?$(typeNode.genericType) = ctx.readJson<$(typeNode.genericType)>())
            }
        } else {
            let msg = "@BodyParam ${pname.value} bind value failed, expected request body with a value"
            if (let Some(expr) <- this.initExpr) {
                quote(let $(pname): $(typeNode.vtype) = ctx.readJson<$(typeNode.vtype)>() ?? $expr)
            } else {
                quote(let $(pname): $(typeNode.vtype) = ctx.readJson<$(typeNode.vtype)>().getOrThrow({=>throw Exception($(msg))}))
            }
        }
    }
}

class QueryBindParamVarGenerator <: ParamInfo {
    init() {
        super("QueryBindParam")
    }

    public override func genTokens(): Tokens {
        if (typeNode.vtype.value == "Option") {
            if (let Some(expr) <- this.initExpr) {
                quote(let $(pname): ?$(typeNode.genericType) = ctx.bindQuery<$(typeNode.genericType)>() ?? $expr)
            } else {
                quote(let $(pname): ?$(typeNode.genericType) = ctx.bindQuery<$(typeNode.genericType)>())
            }
        } else {
            let msg = "@QueryBindParam ${pname.value} bind value failed, expected query parameter with a value"
            if (let Some(expr) <- this.initExpr) {
                quote(let $(pname): $(typeNode.vtype) = ctx.bindQuery<$(typeNode.vtype)>() ?? $expr)
            } else {
                quote(let $(pname): $(typeNode.vtype) = ctx.bindQuery<$(typeNode.vtype)>().getOrThrow({=>throw Exception($(msg))}))
            }
        }
    }
}

class PostFormBindParamVarGenerator <: ParamInfo {
    init() {
        super("PostFormBindParam")
    }

    public override func genTokens(): Tokens {
        if (typeNode.vtype.value == "Option") {
            if (let Some(expr) <- this.initExpr) {
                quote(let $(pname): ?$(typeNode.genericType) = ctx.bindPostForm<$(typeNode.genericType)>() ?? $expr)
            } else {
                quote(let $(pname): ?$(typeNode.genericType) = ctx.bindPostForm<$(typeNode.genericType)>())
            }
        } else {
            let msg = "@PostFormBindParam ${pname.value} bind value failed, expected form parameter with a value"
            if (let Some(expr) <- this.initExpr) {
                quote(let $(pname): $(typeNode.vtype) = ctx.bindPostForm<$(typeNode.vtype)>() ?? $expr)
            } else {
                quote(let $(pname): $(typeNode.vtype) = ctx.bindPostForm<$(typeNode.vtype)>().getOrThrow({=>throw Exception($(msg))}))
            }
        }
    }
}

class HeaderBindParamVarGenerator <: ParamInfo {
    init() {
        super("HeaderBindParam")
    }

    public override func genTokens(): Tokens {
        if (typeNode.vtype.value == "Option") {
            if (let Some(expr) <- this.initExpr) {
                quote(let $(pname): ?$(typeNode.genericType) = ctx.bindHeader<$(typeNode.genericType)>() ?? $expr)
            } else {
                quote(let $(pname): ?$(typeNode.genericType) = ctx.bindHeader<$(typeNode.genericType)>())
            }
        } else {
            let msg = "@HeaderBindParam ${pname.value} bind value failed, expected request header with a value"
            if (let Some(expr) <- this.initExpr) {
                quote(let $(pname): $(typeNode.vtype) = ctx.bindHeader<$(typeNode.vtype)>() ?? $expr)
            } else {
                quote(let $(pname): $(typeNode.vtype) = ctx.bindHeader<$(typeNode.vtype)>().getOrThrow({=>throw Exception($(msg))}))
        }
        }
    }
}

func createParamVarGenerator(name: String): ParamInfo {
    match (name) {
        case "PathParam" => PathParamVarGenerator()
        case "QueryParam" => QueryParamVarGenerator()
        case "PostFormParam" => PostFormParamVarGenerator()
        case "ContextParam" => ContextParamVarGenerator()
        case "HeaderParam" => HeaderParamVarGenerator()
        case "CookieParam" => CookieParamVarGenerator()
        case "BodyParam" => BodyParamVarGenerator()
        case "QueryBindParam" => QueryBindParamVarGenerator()
        case "PostFormBindParam" => PostFormBindParamVarGenerator()
        case "HeaderBindParam" => HeaderBindParamVarGenerator()
        case _ => ParamInfo("")
    }
}

class ParamInfoCache {
    static let PARAMS: ArrayList<ParamInfo> = ArrayList()

    static func clear(): Unit {
        PARAMS.clear()
    }

    static func addCache(info: ParamInfo): Unit {
        PARAMS.add(info)
    }

    static func findByParamName(name: String): ?ParamInfo {
        PARAMS |> filter {it: ParamInfo => it.pname.value == name} |> first
    }
}

func parseParam(name: String, input: Tokens): Unit {
    parseParam(name, None, input)
}

func parseParam(name: String, attr: ?Tokens, input: Tokens): Unit {
    let paramInfo: ParamInfo = createParamVarGenerator(name)
    paramInfo.parse(input)
    if (let Some(a) <- attr) {
        paramInfo.parseAttr(a)
    }
    ParamInfoCache.addCache(paramInfo)
}
