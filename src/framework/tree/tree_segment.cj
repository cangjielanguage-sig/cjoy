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

import std.collection.ArrayList

/**
 * 表示路由模式的段，用于解析和匹配路由
 *
 * 说明：原先为 private，拆分为独立文件后需被 TreeNode 跨文件访问，故去掉 private 改为默认的 internal（包内可见）。
 */
class Segment {
    var typ: NodeType = NT_STATIC
    var key: String = ""
    var rex: String = ""
    var tail: Byte = b'\0'
    var startPos: Int = 0
    var endPos: Int = 0

    private static func normRexpat(rexpat: String): String {
        if (rexpat.isEmpty()) {
            return rexpat
        }

        var ret = rexpat
        if (rexpat[0] != b'^') {
            ret = "^" + ret
        }
        if (ret[ret.size - 1] != b'$') {
            ret = ret + "$"
        }
        return ret
    }

    /**
     * @throws IllegalArgumentException 如果缺少关闭分隔符 '}'
     */
    private static func findEndIdx(pattern: String, ps: Int): Int {
        // 读取到关闭的 }，考虑到在大括号计数 (cc) 中的打开和关闭
        var cc = 0
        var pe = ps

        let xpat = pattern[ps..pattern.size]
        for (i in 0..xpat.size) {
            if (xpat[i] == b'{') {
                cc += 1
            } else if (xpat[i] == b'}') {
                cc -= 1
                if (cc == 0) {
                    pe = ps + i
                    return pe
                }
            }
        }

        if (pe == ps) {
            throw IllegalArgumentException("route param closing delimiter '}' is missing")
        }
        pe
    }

    /**
     * 从给定模式解析下一个段
     *
     * @param pattern 要解析的路由模式
     * @return 解析的段
     * @throws IllegalArgumentException 如果模式无效
     */
    static func parseNext(pattern: String): Segment {
        let seg = Segment()
        seg.parse(pattern)
        seg
    }

    /**
     * 从给定模式解析段
     *
     * @param pattern 要解析的路由模式
     * @throws IllegalArgumentException 如果模式无效
     */
    private func parse(pattern: String): Unit {
        let ps = pattern.indexOf(b'{') ?? -1
        let ws = pattern.indexOf(b'*') ?? -1
        let len = pattern.size

        if (ps < 0 && ws < 0) {
            endPos = len
            return
        }

        if (ps >= 0 && ws >= 0 && ws < ps) {
            throw IllegalArgumentException("wildcard '*' must be the last pattern in a route, otherwise use a '{param}")
        }

        if (ps < 0) {
            if (ws < len - 1) {
                throw IllegalArgumentException(
                    "wildcard '*' must be the last value in a route. trim trailing text or use a '{param}' instead")
            }
            typ = NT_CATCH_ALL
            key = "*"
            startPos = ws
            endPos = len
            return
        }

        typ = NT_PARAM
        tail = b'/'
        startPos = ps
        endPos = findEndIdx(pattern, ps)
        key = pattern[(ps + 1)..endPos]
        endPos += 1
        if (endPos < len) {
            tail = pattern[endPos]
        }

        if (let idx <- key.indexOf(b':') && idx.isSome()) {
            typ = NT_REGEXP
            let idx_ = idx.getOrThrow()
            rex = key[(idx_ + 1)..key.size]
            key = key[0..idx_]
        }

        if (key == "") {
            throw IllegalArgumentException("param can't is {}")
        }

        rex = normRexpat(rex)
    }

    /**
     * 从路由模式解析参数键
     *
     * @param pattern 要解析的路由模式
     * @return 参数键数组
     * @throws IllegalArgumentException 如果模式包含重复参数键或无效
     */
    static func parseParamKeys(pattern: String): Array<String> {
        var pat = pattern
        var paramKeys = ArrayList<String>()
        while (true) {
            let seg = Segment.parseNext(pat)
            if (seg.typ == NT_STATIC) {
                return paramKeys.toArray()
            }
            if (paramKeys.contains(seg.key)) {
                throw IllegalArgumentException(
                    "routing pattern '${pattern}' contains duplicate param key, '${seg.key}'")
            }
            paramKeys.add(seg.key)
            pat = pat[seg.endPos..pat.size]
        }
        paramKeys.toArray()
    }
}
