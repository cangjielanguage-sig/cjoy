/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.utils.ast

import std.ast.*
import std.collection.{ArrayList, map, any, collectArrayList}

/**
 * 用于宏代码生成的类/结构体生成器
 * 提取和分析类/结构体成员信息
 * 字段名即生成令牌时要填充的槽位：typeDecl/superTypes/body 为原始声明信息，
 * isClass/isOpen/variables/constructors/funcs 为提取出的成员信息
 */
protected class ClassGenentor {
    /** 原始类/结构体声明 */
    public let typeDecl: Decl
    /** 直接父类型列表 */
    public let superTypes: ArrayList<TypeNode>
    /** 类/结构体主体 */
    public let body: Body
    /** 是否为 class（否则为 struct） */
    public let isClass: Bool
    /** 声明是否带有 open 修饰符 */
    public let isOpen: Bool
    /** 非静态成员变量 */
    public let variables: ArrayList<VarDecl>
    /** 构造函数声明 */
    public let constructors: ArrayList<FuncDecl>
    /** 非静态成员函数 */
    public let funcs: ArrayList<FuncDecl>

    /**
     * 从类/结构体声明创建新的 ClassGenentor
     *
     * @param macroName 使用此生成器的宏名称
     * @param typeDecl 类或结构体声明
     * @throws 如果 typeDecl 不是 ClassDecl 或 StructDecl
     */
    public init(macroName: String, typeDecl: Decl) {
        this.typeDecl = typeDecl
        this.isOpen = typeDecl.modifiers |> any {t => t.keyword.value == "open"}
        match (typeDecl) {
            case vd: ClassDecl =>
                isClass = true
                superTypes = vd.superTypes
                body = vd.body
                this.variables = getMemberVariables(vd.body)
                this.funcs = getMemberFuncs(vd.body)
                this.constructors = getConstructors(typeDecl.identifier.value, body)
            case vd: StructDecl =>
                isClass = false
                superTypes = vd.superTypes
                body = vd.body
                this.variables = getMemberVariables(vd.body)
                this.funcs = getMemberFuncs(vd.body)
                this.constructors = getConstructors(typeDecl.identifier.value, body)
            case _ =>
                diagReport(DiagReportLevel.ERROR, typeDecl.toTokens(),
                    "@${macroName} macro only using for struct or class", "")
                throw Exception("${macroName} macro only using for struct or class")
        }
    }

    /**
     * 从主体提取非静态成员变量
     *
     * @param body 类/结构体主体
     * @return 非静态变量声明列表
     */
    private static func getMemberVariables(body: Body): ArrayList<VarDecl> {
        let result = ArrayList<VarDecl>()
        for (decl in body.decls) {
            match (decl) {
                case vd: VarDecl =>
                    let isStatic = decl.modifiers |> any {t => t.keyword.kind == TokenKind.STATIC}
                    if (!isStatic) {
                        result.add(vd)
                    }
                case _ => ()
            }
        }
        return result
    }

    /**
     * 从主体提取构造函数
     *
     * @param typeName 类/结构体名称
     * @param body 类/结构体主体
     * @return 构造函数声明列表（init 或以类型命名的）
     */
    private static func getConstructors(typeName: String, body: Body): ArrayList<FuncDecl> {
        let result = ArrayList<FuncDecl>()
        for (decl in body.decls) {
            match (decl) {
                case vd: FuncDecl =>
                    let isStatic = decl.modifiers |> any {t => t.keyword.kind == TokenKind.STATIC}
                    if (!isStatic && (vd.identifier.value == "init" || vd.identifier.value == typeName)) {
                        result.add(vd)
                    }
                case _ => ()
            }
        }
        return result
    }

    /**
     * 从主体提取非静态成员函数
     *
     * @param body 类/结构体主体
     * @return 非静态函数声明列表
     */
    private static func getMemberFuncs(body: Body): ArrayList<FuncDecl> {
        let result = ArrayList<FuncDecl>()
        for (decl in body.decls) {
            match (decl) {
                case vd: FuncDecl =>
                    let isStatic = decl.modifiers |> any {t => t.keyword.kind == TokenKind.STATIC}
                    if (!isStatic) {
                        result.add(vd)
                    }
                case _ => ()
            }
        }
        return result
    }

    /**
     * 从成员变量构建构造函数令牌
     *
     * @return 构造函数令牌
     */
    func buildCtorFunc(): Tokens {
        let params = ArrayList<Tokens>()
        let paramsWithDefVal = ArrayList<Tokens>()

        for (varDecl in variables) {
            let v = Token(TokenKind.IDENTIFIER, varDecl.identifier.value)
            let type_ = varDecl.declType.toTokens()
            try {
                let expr = varDecl.expr
                paramsWithDefVal.add(quote($v!: $type_ = $expr))
            } catch (_: ASTException) {
                if (let Some(x) <- getDefValueOfType(varDecl.declType)) {
                    paramsWithDefVal.add(quote($v!: $type_ = $x))
                } else {
                    params.add(quote($v!: $type_))
                }
            }
        }

        params.add(all: paramsWithDefVal)
        let comma = Token(TokenKind.COMMA)

        let ctorBody: Tokens = joinTokens(
            variables |>
                map {
                varDecl: VarDecl =>
                let id = Token(TokenKind.IDENTIFIER, varDecl.identifier.value)
                return quote(this.$id = $id)
            } |> collectArrayList,
            Token(TokenKind.NL)
        )
        return quote(
            public init($(joinTokens(params, comma))) {
                $ctorBody
            }
        )
    }

    /**
     * 生成类/结构体声明令牌
     *
     * @param newSupper 要添加的额外父类型令牌
     * @param funcs 要添加到主体中的函数令牌
     * @param createCtor 为 true 时根据成员变量自动生成构造函数，默认为 true
     * @return 完整的类/结构体声明令牌
     */
    public func genTokens(newSupper: Tokens, funcs: Tokens, createCtor!: Bool = true): Tokens {
        let ctor = if (createCtor) {
            buildCtorFunc()
        } else {
            Tokens()
        }
        let genericTypeParam = getGenericTypeParamsTokens(typeDecl)
        let genericConstraint = getGenericConstraintsTokens(typeDecl)

        let classOrStruct = if (isClass) {
            Token(TokenKind.CLASS)
        } else {
            Token(TokenKind.STRUCT)
        }

        let allSuperTypes = if (superTypes.isEmpty()) {
            newSupper
        } else {
            quote($(superTypes.toTokens()) & $(newSupper.toTokens()))
        }

        return quote(
            $(typeDecl.modifiers) $classOrStruct $(typeDecl.identifier) $genericTypeParam <: $allSuperTypes $genericConstraint {
                $(body.decls)
                $ctor
                $funcs
            }
        )
    }
}
