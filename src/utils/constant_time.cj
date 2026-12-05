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

/**
 * 常量时间比较两个字符串，避免通过比较耗时逐字节推断内容。
 *
 * @param a 待比较的字符串
 * @param b 待比较的字符串
 * @return 内容相同返回 true，否则返回 false
 */
protected func constantTimeEqual(a: String, b: String): Bool {
    let x = a.toArray()
    let y = b.toArray()
    var diff: Int64 = Int64(x.size ^ y.size)
    let n = if (x.size < y.size) { x.size } else { y.size }
    for (i in 0..n) {
        diff |= Int64(x[i] ^ y[i])
    }
    diff == 0
}

/**
 * 常量时间比较两个字节数组，避免通过比较耗时逐字节推断内容。
 *
 * @param a 待比较的字节数组
 * @param b 待比较的字节数组
 * @return 内容相同返回 true，否则返回 false
 */
protected func constantTimeEqualBytes(a: Array<Byte>, b: Array<Byte>): Bool {
    var diff: Int64 = Int64(a.size ^ b.size)
    let n = if (a.size < b.size) { a.size } else { b.size }
    for (i in 0..n) {
        diff |= Int64(a[i] ^ b[i])
    }
    diff == 0
}
