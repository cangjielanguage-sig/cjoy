/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

macro package cjoy.ioc.macros

import std.ast.*
import std.collection.{map, collectArray}
import cjoy.utils.ast.{ClassGenentor, parserAttrs, }
import cjoy.utils.{MapToString, MapListGetFunc}

/**
 * @Controller 宏的类信息，在 Bean 工厂基础上生成 Restful 处理器注册令牌
 */
class ControllerClassInfo <: ComponentClassInfo {
    // Restful API 的基路径
    private let _path: String

    /**
     * 创建控制器类信息并解析 path 属性
     *
     * @param attr 宏属性令牌，可为空
     * @param classId 类的标识符令牌
     * @param initFunc 构造函数声明，可为空
     * @param fn 用于解析宏属性的函数
     */
    init(attr: ?Tokens, classId: Token, initFunc: ?FuncDecl, fn: (attr: Tokens) -> MapToString) {
        super(attr, classId, initFunc, fn)
        if (attr.isSome()) {
            _path = _attrMap.getString("path") ?? ""
        } else {
            _path = ""
        }
    }

    func getHanldersTokens(): (Tokens, Tokens) {
        let methods = ["Get", "Post", "Put", "Patch", "Delete", "Head", "Handler"]
        var handlerFuns = Tokens()
        var register = Tokens()
        for (m in methods) {
            let msgs = getChildMessages(m)
            for (msg in msgs) {
                handlerFuns += msg.getTokens("handler.func")
                let name = msg.getString("handler.name")
                let path = getPath(msg.getString("handler.path"))
                let methods = getMethods(msg.getString("handler.methods"))
                let bt = Token(TokenKind.IDENTIFIER, _beanType)
                let hn = Token(TokenKind.IDENTIFIER, name)
                let pfName = m + "." + _beanName + "." + name
                let err = "not found bean by name `${_beanName}` for type `${_beanType}`"
                register += quote(
                        let _: Unit = BeanFactoryManager.registerPostFunc($pfName) {=>
                            let bean = BeanFactoryManager.getApplicationContext().getBean<$bt>($_beanName).getOrThrow({=>IocException($err)})
                            JoyHandlers.addHandler($(path), $methods, bean.$hn)
                        }
                    )
            }
        }
        (handlerFuns, register)
    }

    func getPath(path: String): String {
        _path.trimEnd("/") + path
    }

    func getMethods(methods: String): Array<String> {
        let array = methods.split(",", removeEmpty: true)
        array |> map {a: String => a.toAsciiUpper().trimAscii()} |> collectArray
    }
}

/**
 * 解析 @Controller 宏，生成 Bean 工厂及处理器注册令牌
 *
 * @param attr 宏属性令牌，可为空
 * @param input 宏输入令牌，应为类或结构体声明
 * @return 装饰后的类声明及工厂、处理器注册令牌
 */
func parseController(attr: ?Tokens, input: Tokens): Tokens {
    let (decl, pos) = parseDeclFragment(input)
    let classGen = ClassGenentor("Component", decl)
    let ident = decl.identifier
    let classInfo = ControllerClassInfo(attr, ident, getInitFunc(classGen)) {
        attr: Tokens => parserAttrs(attr, validKeys: ["name", "scope", "extends", "path"], macroName: "Controller")
    }
    let superTokens = quote(BeanLifecycle)
    let (handlerFuns, register) = classInfo.getHanldersTokens()
    let otherTokens = register + Token(TokenKind.NL) + classInfo.getSubMacroTokens()
    let tokens = classGen.genTokens(superTokens, handlerFuns, createCtor: false)

    tokens + Token(TokenKind.NL) + input[pos..] + Token(TokenKind.NL) + classInfo.getFactoryTokens() + otherTokens
}
