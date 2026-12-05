/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.framework.fs

import std.collection.ArrayList
import std.convert.RadixConvertible
import std.io.OutputStream
import stdx.net.http.HttpHeaders
import cjoy.framework.api.JoyHttpConsts
import cjoy.utils.{StrExt, trimString}
import cjoy.multipart.JoyMultiPartWriter

/**
 * 表示 HTTP 字节范围请求
 */
class JoyHttpRange {
    private static let PREFIX = "bytes="

    /**
     * 创建新的 HTTP 范围实例
     *
     * @param start 范围的起始位置
     * @param length 范围的长度
     */
    public JoyHttpRange(let start!: Int = 0, let length!: Int = 0) {}

    /**
     * 获取给定大小的内容范围字符串
     *
     * @param size 内容的总大小
     * @return 内容范围字符串
     */
    public func contentRange(size: Int): String {
        "bytes ${start}-${start + length - 1}/${size}"
    }

    /**
     * 获取范围的 MIME 头
     *
     * @param contentType 内容类型
     * @param size 内容的总大小
     * @return 范围的 HTTP 头
     */
    public func mimeHeaders(contentType: String, size: Int): HttpHeaders {
        let headers = HttpHeaders()
        headers.add(JoyHttpConsts.HEADER_CONTENT_TYPE, contentType)
        headers.add(JoyHttpConsts.HEADER_CONTENT_RANGE, contentRange(size))
        headers
    }

    /**
     * 解析 HTTP Range 头字符串
     *
     * @param str 要解析的 Range 头字符串
     * @param size 内容的总大小
     * @return 解析后的 HTTP 范围列表
     * @throws IllegalArgumentException 如果范围字符串格式非法
     * @throws JoyHttpRangeNotSatisfiableException 如果所有范围均无法满足
     */
    public static func parse(str: String, size: Int): JoyHttpRanges {
        if (str.isEmpty() || !str.startsWith(PREFIX)) {
            throw IllegalArgumentException("invalid http range, ${str}")
        }

        let remain = trimString(str[PREFIX.size..])
        if (remain.isEmpty()) {
            throw IllegalArgumentException("invalid http range, ${str}")
        }

        let res: JoyHttpRanges = JoyHttpRanges()
        var noOverlap = false
        for (s in remain.split(",")) {
            let x = trimString(s)
            if (x.isEmpty()) {
                continue
            }

            let (start, end, ok) = x.cut(b'-')
            if (!ok) {
                throw IllegalArgumentException("invalid http range, ${str}")
            }
            let startStr = trimString(start)
            let endStr = trimString(end)
            if (startStr.isEmpty()) {
                res.add(parseSuffixRange(endStr, size, str))
            } else if (let Some(r) <- parseSingleRange(startStr, endStr, size, str)) {
                res.add(r)
            } else {
                // 起始位置超出内容大小，记录为越界范围
                noOverlap = true
            }
        }

        if (res.isEmpty()) {
            if (noOverlap) {
                throw JoyHttpRangeNotSatisfiableException()
            } else {
                throw IllegalArgumentException("invalid range: ${str}")
            }
        }
        res
    }

    /**
     * 解析后缀范围（如 bytes=-500）
     *
     * @param end 后缀字节数字符串（已去除空白）
     * @param size 内容的总大小
     * @param str 原始 Range 头，用于构造异常信息
     * @return 解析后的 HTTP 范围
     */
    private static func parseSuffixRange(end: String, size: Int, str: String): JoyHttpRange {
        if (end.isEmpty() || end[0] == b'-') {
            throw IllegalArgumentException("invalid http range, ${str}")
        }
        var i = Int.parse(end, radix: 10)
        if (i <= 0) {
            throw IllegalArgumentException("invalid http range, ${str}")
        }
        // 请求的字节数超过内容大小时截断到内容末尾
        if (i > size) {
            i = size
        }
        if (i == 0) {
            // 内容为空时任何后缀范围都无法满足（RFC 7233 要求 416）
            throw JoyHttpRangeNotSatisfiableException()
        }
        JoyHttpRange(start: size - i, length: i)
    }

    /**
     * 解析明确的起止范围（如 bytes=0-499 或 bytes=500-）
     *
     * @param start 起始位置字符串（已去除空白）
     * @param end 结束位置字符串（已去除空白，可为空）
     * @param size 内容的总大小
     * @param str 原始 Range 头，用于构造异常信息
     * @return 解析后的 HTTP 范围；起始位置超出内容长度时返回 None
     */
    private static func parseSingleRange(start: String, end: String, size: Int, str: String): Option<JoyHttpRange> {
        var istart = Int.parse(start, radix: 10)
        if (istart < 0) {
            throw IllegalArgumentException("invalid http range, ${str}")
        }
        // first-byte-pos 大于等于内容长度时该范围无法满足
        if (istart >= size) {
            return None
        }

        var ilen = 0
        if (end.isEmpty()) {
            ilen = size - istart
        } else {
            var iend = Int.parse(end, radix: 10)
            if (istart > iend) {
                throw IllegalArgumentException("invalid http range, ${str}")
            }
            if (iend >= size) {
                iend = size - 1
            }
            ilen = iend - istart + 1
        }
        if (ilen <= 0) {
            throw IllegalArgumentException("invalid http range, ${str}")
        }
        Some(JoyHttpRange(start: istart, length: ilen))
    }
}

/**
 * 表示 Range 请求的所有范围均无法满足（RFC 7233 要求返回 416）
 */
public class JoyHttpRangeNotSatisfiableException <: Exception {
    /**
     * 创建不可满足范围异常。
     */
    public init() {
        super("invalid range: failed to overlap")
    }
}

/**
 * HTTP 范围列表的类型别名（拼写沿用既有 API）。
 */
type JoyHttpRanges = ArrayList<JoyHttpRange>

/**
 * JoyHttpRanges 的扩展函数
 */
extend JoyHttpRanges {
    /**
     * 计算所有范围的总大小
     *
     * @return 所有范围的总大小
     */
    func sumSize(): Int {
        var size = 0
        for (hr in this) {
            size += hr.length
        }
        return size
    }

    /**
     * 计算范围作为 multipart/byteranges 时的 MIME 大小
     *
     * @param contentType 响应的内容类型
     * @param size 内容的总大小
     * @param boundary 可选的 multipart 边界；传入时使用该边界计算大小，保证与实际响应的边界一致
     * @return 范围的 MIME 大小
     */
    func mimeSize(contentType: String, size: Int, boundary!: ?String = None): Int {
        let writer = CountingWriter()
        var encSize = 0
        try (mw = JoyMultiPartWriter(writer, boundry: boundary)) {
            for (ra in this) {
                mw.createPart(ra.mimeHeaders(contentType, size))
                encSize += ra.length
            }
        }
        encSize += writer.len
        encSize
    }
}

/**
 * 追踪写入字节数的计数器
 */
class CountingWriter <: OutputStream {
    var len = 0

    /**
     * 将给定缓冲区计入已写入字节数，不实际输出数据。
     *
     * @param buffer 要计入的字节缓冲区
     */
    public func write(buffer: Array<Byte>): Unit {
        len += buffer.size
    }
}
