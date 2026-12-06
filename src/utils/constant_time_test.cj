/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.utils

import std.unittest.testmacro.*

@Test
public class ConstantTimeTestCaseSuit {
    /**
     * 测试字节数组常量时间比较 - 相等、不等、长度不同与空数组
     */
    @TestCase
    public func testConstantTimeEqualBytes() {
        let a: Array<Byte> = [1, 2, 3, 4]
        let same: Array<Byte> = [1, 2, 3, 4]
        let different: Array<Byte> = [1, 2, 4, 3]
        let longer: Array<Byte> = [1, 2, 3, 4, 5]
        let empty: Array<Byte> = []

        @Assert(constantTimeEqualBytes(a, same))
        @Assert(!constantTimeEqualBytes(a, different))
        @Assert(!constantTimeEqualBytes(a, longer))
        @Assert(!constantTimeEqualBytes(longer, a))
        @Assert(constantTimeEqualBytes(empty, empty))
        @Assert(!constantTimeEqualBytes(empty, a))
    }
}
