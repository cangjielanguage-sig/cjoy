/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.framework.tree

/*
 * 原为 TreeNode 的 private static 辅助函数，拆分文件后放宽为 internal（包内可见）。
 */

/**
 * 查找两个字符串之间最长公共前缀的长度
 *
 * @param s1 要比较的第一个字符串
 * @param s2 要比较的第二个字符串
 * @return 最长公共前缀的长度
 */
internal func longestPrefix(s1: String, s2: String): Int {
    let len = min(s1.size, s2.size)
    var idx = 0
    for (i in 0..len) {
        if (s1[i] != s2[i]) {
            break
        } else {
            idx += 1
        }
    }
    idx
}

/**
 * 将 ASCII 大写字母转换为小写
 *
 * @param v 原始字节
 * @return 转换后的字节
 */
internal func lowerAsciiByte(v: Byte): Byte {
    if (v >= b'A' && v <= b'Z') {
        return UInt8(Int64(v) + 32)
    }
    v
}

/**
 * 判断字符串是否以指定前缀开头（仅 ASCII 字母大小写不敏感）
 *
 * @param s 要检查的字符串
 * @param prefix 前缀
 * @return 如果匹配返回 True，否则返回 False
 */
internal func startsWithIgnoreCase(s: String, prefix: String): Bool {
    if (s.size < prefix.size) {
        return false
    }
    for (i in 0..prefix.size) {
        if (lowerAsciiByte(s[i]) != lowerAsciiByte(prefix[i])) {
            return false
        }
    }
    true
}
