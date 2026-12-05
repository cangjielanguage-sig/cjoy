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
import cjoy.utils.{MapToString, MapListGetFunc, randStr}
import cjoy.utils.ast.{parserAttrs, joinTokens}

class FuncInfo {
    let macroName: String

    let decl: FuncDecl

    var path: String = ""
    var produce: String = ""
    var methods: String = ""

    init(macroName: String, decl: FuncDecl) {
        this.macroName = macroName
        this.decl = decl
    }

    func parseAttr(attr: Tokens): Unit {
        let map: MapToString = parserAttrs(attr, validKeys: ["path", "produce", "methods"], macroName: macroName)
        this.path = map.getString("path") ?? ""
        this.produce = map.getString("produce") ?? ""
        this.methods = map.getString("methods") ?? ""
    }

    func getMethods(): Array<String> {
        if (methods.isEmpty()) {
            return [macroName.toAsciiUpper()]
        }

        let array = methods.split(",", removeEmpty: true)
        array |> map {a: String => a.toAsciiUpper().trimAscii()} |> collectArray
    }

    func getMethodStr(): String {
        if (methods.isEmpty()) {
            return macroName.toAsciiUpper()
        }
        methods
    }

    private func declVars(): (Tokens, Tokens) {
        // 变量定义
        let vars = ArrayList<Tokens>()
        // 函数的参数
        let params = ArrayList<Tokens>()
        for (fp in decl.funcParams) {
            let pid = fp.identifier
            let pname = pid.value
            let piOpt = ParamInfoCache.findByParamName(pname)
            let paramInfo = match (piOpt) {
                case Some(val) => val
                case _ =>
                    let val = createParamVarGenerator("")
                    val.parseFuncParam(fp)
                    val
            }

            vars.add(paramInfo.genTokens())
            if (paramInfo.initExpr.isSome()) {
                // 命名参数
                params.add(quote($(pid): $(pid)))
            } else {
                params.add(quote($(pid)))
            }
        }

        (joinTokens(vars, Token(TokenKind.NL)), joinTokens(params, Token(TokenKind.COMMA)))
    }

    /**
     * 根据被注解函数的返回类型生成调用代码。
     *
     * @param params 已解析的函数参数标记
     * @return 生成的方法调用及响应写入语句
     */
    private func callFunc(params: Tokens): Tokens {
        var ret = Tokens()
        let funcName = decl.identifier
        let delType = try {
            decl.declType
        } catch (_: Exception) {
            ret += quote(
                $(funcName)($(params))
            )
            return ret
        }

        let retType = delType.toTokens()[0].value
        if (delType is TupleType) {
            ret += handleTupleRet(delType, funcName, params)
        } else if (retType == "UInt16") {
            ret += quote(
                let statusCode = $(funcName)($(params))
                ctx.status(UInt16(statusCode))
            )
        } else if (retType != "Unit") {
            ret += handleSingeRet(funcName, params)
        } else {
            ret += quote(
                $(funcName)($(params))
            )
        }
        ret
    }

    /**
     * 生成二元组返回值的响应写入代码；元组元素不合法时报告错误。
     *
     * @param delType 二元组返回类型
     * @param funcName 被注解函数名
     * @param params 已解析的函数参数标记
     * @return 生成的响应写入语句
     * @throws Exception 如果元组不是两个元素
     */
    private func handleTupleRet(delType: TypeNode, funcName: Token, params: Tokens): Tokens {
        let tt = (delType as TupleType).getOrThrow()
        var ret = Tokens()
        if (tt.types.size != 2) {
        diagReport(DiagReportLevel.ERROR, decl.toTokens(),
            "返回类型必须是包含两个元素的元组，第一项为 Uint16，第二项为 String 或 JsonSerializable",
            "(status, body)")
            throw Exception(
                "return must is tuple with 2 element, first is Uint16, second is String or JsonSerializable")
        }
        let tfirstType = tt.types[0]
        // 判断第一个元素是否为 UInt16 状态码，不能使用 PrimitiveType，
        // 因为 Int64/Bool/Rune 等原生类型也会被判定为 PrimitiveType。
        let statusFirst = tfirstType.toTokens()[0].value == "UInt16"
        if (statusFirst) {
            ret += quote(
                let (statusCode, bodyRsp) = $(funcName)($(params))
            )
        } else {
            ret += quote(
                let (bodyRsp, statusCode) = $(funcName)($(params))
            )
        }
        if (produce == "json") {
            ret += quote(
                ctx.status(UInt16(statusCode)).json(bodyRsp) 
            )
        } else {
            ret += quote(
                ctx.status(UInt16(statusCode)).string(bodyRsp.toString()) 
            )
        }
        ret
    }

    private func handleSingeRet(funcName: Token, params: Tokens): Tokens {
        var ret = Tokens()
        ret += quote(let bodyRsp = $(funcName)($(params)))
        if (produce == "json") {
            ret += quote(
                ctx.json(bodyRsp) 
            )
        } else {
            ret += quote(
                ctx.string(bodyRsp.toString()) 
            )
        }
        ret
    }

    func genTokens(): Tokens {
        let handlerName = Token(TokenKind.IDENTIFIER, decl.identifier.value.toAsciiTitle() + "Handler" + randStr(3))

        let (vars, params) = declVars()
        let callfunc = callFunc(params)
        quote(
            public class $(handlerName) <: JoyRequestHandler {
                public static let INSTANCE = $(handlerName)()
                init() {
                    JoyHandlers.addHandler($(path), $(getMethods()), this)
                }
                public func handle(ctx: JoyContext): Unit {
                    $(vars)
                    $(callfunc)
                }
            }
       )
    }

    func sendMessage(): Tokens {
        let funcName = decl.identifier.value
        let handlerName = Token(TokenKind.IDENTIFIER, funcName + "Handler" + randStr(2))

        let (vars, params) = declVars()
        let callfunc = callFunc(params)
        let funcTokens: Tokens = quote(
            public func $handlerName(ctx: JoyContext): Unit {
                $(vars)
                $(callfunc)
            }
        )

        setItem("handler.func", funcTokens)
        setItem("handler.name", handlerName.value)
        setItem("handler.path", path)
        setItem("handler.methods", getMethodStr())
        Tokens()
    }
}

/**
 * 解析路由函数注解并生成处理器代码。
 *
 * @param macroName 宏名称（HTTP 方法）
 * @param attr 注解属性标记
 * @param input 被注解函数标记
 * @return 生成的处理器代码标记
 * @throws Exception 如果注解目标不是函数
 */
func parseFunc(macroName: String, attr: Tokens, input: Tokens): Tokens {
    let decl = parseDecl(input)
    if (!(decl is FuncDecl)) {
        throw Exception("${macroName} macro only using for func")
    }

    let funcInfo = FuncInfo(macroName, (decl as FuncDecl).getOrThrow())
    funcInfo.parseAttr(attr)
    if (insideParentContext("Controller")) {
        let tokens = funcInfo.sendMessage()
        ParamInfoCache.clear()
        tokens
    } else {
        let tokens = funcInfo.genTokens()
        ParamInfoCache.clear()
        tokens
    }
}
