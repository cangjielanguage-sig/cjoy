/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.validation

import std.unittest.testmacro.*
import cjoy.macros.*


/**
 * 用于嵌套验证测试的普通 bean
 */
@Valid
class ValidationChildBean {
    @NotEmpty[msg = "name required"]
    var name: String = "child"
}

/**
 * 字段名不是 Any，但声明类型为 Any 的字段
 */
@Valid
class ValidationAnyFieldBean {
    @NotEmpty[msg = "payload should not be empty"]
    var payload: Any = "hello"

    @NestedValid
    var child: ValidationChildBean = ValidationChildBean()
}

/**
 * 字段名叫 Any，但声明类型为 String 的字段
 */
@Valid
class ValidationNamedAnyBean {
    @Length[min = 1, max = 5]
    var Any: String = "abc"
}

/**
 * 修复验证：按字段声明类型（而非字段名）决定是否为 Any 生成动态匹配校验
 */
@Test
public class ValidationRegressionTestCaseSuit {
    /**
     * Any 类型字段按运行时类型校验
     */
    @TestCase
    public func testAnyTypedFieldValidated(): Unit {
        let bean = ValidationAnyFieldBean()
        bean.validate("", false, [])

        bean.payload = ""
        var threw = false
        try {
            bean.validate("", false, [])
        } catch (e: JoyValidationException) {
            threw = true
        }
        @Assert(threw, true)
    }

    /**
     * 名字叫 Any 的 String 字段仍按声明类型校验
     */
    @TestCase
    public func testFieldNamedAnyUsesDeclaredType(): Unit {
        let bean = ValidationNamedAnyBean()
        bean.Any = "abc"
        bean.validate("", false, [])

        bean.Any = "abcdefgh"
        var threw = false
        try {
            bean.validate("", false, [])
        } catch (e: JoyValidationException) {
            threw = true
        }
        @Assert(threw, true)
    }

    /**
     * 普通嵌套 bean 的校验不受影响
     */
    @TestCase
    public func testNestedBeanValidationStillWorks(): Unit {
        let bean = ValidationAnyFieldBean()
        bean.child.name = ""
        var threw = false
        try {
            bean.validate("", false, [])
        } catch (e: JoyValidationException) {
            threw = true
        }
        @Assert(threw, true)
    }
}
