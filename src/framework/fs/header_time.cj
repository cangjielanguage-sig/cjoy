/*
 * Copyright (c) 2026 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 *
 */

package cjoy.framework.fs

import std.time.{DateTime, TimeParseException}

/**
 * ANSIC 格式："Mon Jan 02 15:04:05 2006"
 * 对应 Go 的 time.ANSIC 常量
 * 此格式可能无法解析像 Go 一样的单位数日期值
 */
const ANSIC_PATTERN: String = "www MMM dd HH:mm:ss yyyy"

/**
 * RFC1123 去掉时区后缀后的格式："Mon, 02 Jan 2006 15:04:05"
 */
const RFC1123_PATTERN: String = "www, dd MMM yyyy HH:mm:ss"

/**
 * RFC850 去掉时区后缀后的格式："Monday, 02-Jan-06 15:04:05"
 */
const RFC850_PATTERN: String = "wwww, dd-MMM-yy HH:mm:ss"

/**
 * 去掉 HTTP 时间字符串末尾的时区标识（如 GMT/UTC）。
 * Cangjie 的 DateTimeFormat 不能正确解析字面量 "GMT"，因此先剥离后缀，
 * 再用不含时区 token 的格式串解析。
 *
 * @param text 原始时间字符串
 * @return 去掉时区后缀（若有）的字符串
 */
private func stripTimeZoneSuffix(text: String): String {
    let trimmed = text.trimEnd()
    for (zone in [" GMT", " UTC"]) {
        if (trimmed.endsWith(zone)) {
            return trimmed[0..(trimmed.size - zone.size)].trimEnd()
        }
    }
    trimmed
}

/**
 * 用给定的一组格式串尝试解析时间字符串。
 *
 * @param text 要解析的时间字符串
 * @param patterns 候选格式串
 * @return 解析成功返回 Some(DateTime)，否则返回 None
 */
private func parseWithPatterns(text: String, patterns: Array<String>): Option<DateTime> {
    for (pattern in patterns) {
        try {
            return Some(DateTime.parse(text, pattern))
        } catch (_: TimeParseException) {
            // 尝试下一个格式
        } catch (_: IllegalArgumentException) {
            // 尝试下一个格式
        }
    }
    None
}

/**
 * 解析 HTTP 时间头（如 Date: 头）
 * 尝试 HTTP/1.1 允许的三种格式：RFC1123、RFC850 和 ANSIC
 *
 * @param text 要解析的时间字符串
 * @return 解析成功返回 DateTime
 * @throws TimeParseException 如果所有格式解析尝试都失败
 */
public func parseHttpTime(text: String): DateTime {
    let patterns = [ANSIC_PATTERN, RFC1123_PATTERN, RFC850_PATTERN]

    // 先直接解析（ANSIC 等无时区后缀的格式）
    match (parseWithPatterns(text, patterns)) {
        case Some(dt) => return dt
        case None => ()
    }

    // 去掉末尾时区标识后再解析（RFC1123/RFC850 带 GMT 后缀）
    let stripped = stripTimeZoneSuffix(text)
    if (stripped != text) {
        match (parseWithPatterns(stripped, patterns)) {
            case Some(dt) => return dt
            case None => ()
        }
    }

    throw TimeParseException("Failed to parse time: ${text}")
}

/**
 * 尝试解析 HTTP 时间头字符串
 * 尝试 HTTP/1.1 允许的三种格式
 *
 * @param text 要解析的时间字符串
 * @return 解析成功返回 Option<DateTime>，失败返回 None
 */
public func tryParseHttpTime(text: String): Option<DateTime> {
    try {
        Some(parseHttpTime(text))
    } catch (_: TimeParseException) {
        None
    }
}
