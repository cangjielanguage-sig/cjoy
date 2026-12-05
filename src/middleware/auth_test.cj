/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.middleware

import cjoy.utils.constantTimeEqual

@Test
public class AuthMiddlewareRegressionTestCaseSuit {
    /**
     * 测试常量时间比较 - 相等值返回 true，不等值返回 false
     */
    @TestCase
    public func testConstantTimeEqual() {
        @Assert(constantTimeEqual("pw", "pw"))
        @Assert(!constantTimeEqual("pw", "px"))
        @Assert(!constantTimeEqual("pw", "pwx"))
        @Assert(constantTimeEqual("", ""))
        @Assert(!constantTimeEqual("", "x"))
    }

    /**
     * 测试主机允许列表 - IPv6 字面量与带端口主机按规范化结果比较
     */
    @TestCase
    public func testHostAllowList() {
        @Assert(isHostAllowed("[::1]", ["[::1]"]))
        @Assert(isHostAllowed("[::1]:8080", ["[::1]"]))
        @Assert(isHostAllowed("example.com:8080", ["example.com"]))
        @Assert(isHostAllowed("example.com:8080", ["EXAMPLE.COM:8080"]))
        @Assert(!isHostAllowed("evil.com", ["example.com"]))
        @Assert(!isHostAllowed("example.com:abc", ["example.com"]))
    }
}
