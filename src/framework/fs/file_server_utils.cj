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

import std.time.{DateTime, DateTimeFormat}
import stdx.net.http.HttpStatusCode
import cjoy.framework.api.{JoyContext, JoyHttpConsts}
import cjoy.utils.trimString

/**
 * 检查请求的所有条件头（If-Match、If-None-Match、If-Modified-Since 等）
 *
 * @param ctx joy 上下文
 * @param modTime 修改时间
 * @param eTag ETag
 * @return (done, rangeHeader) - done 表示响应已发送，rangeHeader 为实际需要处理的 Range 头
 */
func checkPreconditions(ctx: JoyContext, modTime: DateTime, eTag: String): (Bool, String) {
    // 处理 If-Match / If-Unmodified-Since，失败时已写入 412 响应
    if (!checkIfMatchPrecondition(ctx, modTime, eTag)) {
        return (true, "")
    }

    // 处理 If-None-Match / If-Modified-Since，失败时已写入 304 或 412 响应
    if (!checkIfNoneMatchPrecondition(ctx, modTime, eTag)) {
        return (true, "")
    }

    // 检查 If-Range：不匹配时忽略 Range 头
    let rangeHeader = ctx.getHeader(JoyHttpConsts.HEADER_RANGE) ?? ""
    if (!rangeHeader.isEmpty()) {
        match (checkIfRange(ctx, modTime, eTag)) {
            case JoyCondResult.MatchFalse => return (false, "")
            case _ => ()
        }
    }
    return (false, rangeHeader)
}

/**
 * 处理 If-Match 与 If-Unmodified-Since 条件
 *
 * @param ctx joy 上下文
 * @param modTime 修改时间
 * @param eTag ETag
 * @return 条件满足返回 true，否则返回 false（已写入 412 响应）
 */
private func checkIfMatchPrecondition(ctx: JoyContext, modTime: DateTime, eTag: String): Bool {
    match (checkIfMatch(ctx, eTag)) {
        case JoyCondResult.MatchFalse =>
            ctx.status(HttpStatusCode.STATUS_PRECONDITION_FAILED)
            return false
        case JoyCondResult.MatchNone =>
            match (checkIfUnmodifiedSince(ctx, modTime)) {
                case JoyCondResult.MatchFalse =>
                    ctx.status(HttpStatusCode.STATUS_PRECONDITION_FAILED)
                    return false
                case _ => ()
            }
        case _ => ()
    }
    return true
}

/**
 * 处理 If-None-Match 与 If-Modified-Since 条件
 *
 * @param ctx joy 上下文
 * @param modTime 修改时间
 * @param eTag ETag
 * @return 条件满足返回 true，否则返回 false（已写入 304 或 412 响应）
 */
private func checkIfNoneMatchPrecondition(ctx: JoyContext, modTime: DateTime, eTag: String): Bool {
    match (checkIfNoneMatch(ctx, eTag)) {
        case JoyCondResult.MatchFalse =>
            if (ctx.method == JoyHttpConsts.METHOD_GET || ctx.method == JoyHttpConsts.METHOD_HEAD) {
                writeNotModified(ctx)
            } else {
                ctx.status(HttpStatusCode.STATUS_PRECONDITION_FAILED)
            }
            return false
        case JoyCondResult.MatchNone =>
            match (checkIfIfModifiedSince(ctx, modTime)) {
                case JoyCondResult.MatchFalse =>
                    writeNotModified(ctx)
                    return false
                case _ => ()
            }
        case _ => ()
    }
    return true
}

/**
 * 检查 If-Match 头
 *
 * @param ctx joy 上下文
 * @param eTag 要检查的 ETag
 * @return 条件结果
 */
private func checkIfMatch(ctx: JoyContext, eTag: String): JoyCondResult {
    let ifMatch = ctx.getHeader(JoyHttpConsts.HEADER_IF_MATCH)
    if (ifMatch.isNone() || ifMatch.getOrThrow().isEmpty()) {
        return JoyCondResult.MatchNone
    }

    var value = trimString(ifMatch.getOrThrow())
    // 解析ETag列表
    while (true) {
        if (value.isEmpty()) {
            break
        }
        if (value[0] == b',') {
            value = value[1..]
            continue
        }
        // 检查是否为*
        if (value[0] == b'*') {
            return JoyCondResult.MatchTrue
        }
        // 扫描ETag
        let (tag, remain) = JoyHttpEtag.scan(value)
        if (tag.isEmpty()) {
            break
        }
        if (JoyHttpEtag.strongMatch(tag, eTag)) {
            return JoyCondResult.MatchTrue
        }
        value = remain
    }

    return JoyCondResult.MatchFalse
}

/**
 * 检查 If-None-Match 头
 *
 * @param ctx joy 上下文
 * @param eTag 要检查的 ETag
 * @return 条件结果
 */
private func checkIfNoneMatch(ctx: JoyContext, eTag: String): JoyCondResult {
    let ifNoneMatch = ctx.getHeader(JoyHttpConsts.HEADER_IF_NONE_MATCH)
    if (ifNoneMatch.isNone() || ifNoneMatch.getOrThrow().isEmpty()) {
        return JoyCondResult.MatchNone
    }

    var value = trimString(ifNoneMatch.getOrThrow())
    // 解析ETag列表
    while (true) {
        if (value.isEmpty()) {
            break
        }
        if (value[0] == b',') {
            value = value[1..]
            continue
        }
        // 检查是否为*
        if (value[0] == b'*') {
            return JoyCondResult.MatchFalse
        }

        // 扫描ETag
        let (tag, remain) = JoyHttpEtag.scan(value)
        if (tag.isEmpty()) {
            break
        }
        if (JoyHttpEtag.weakMatch(tag, eTag)) {
            return JoyCondResult.MatchFalse
        }
        value = remain
    }

    return JoyCondResult.MatchTrue
}

/**
 * 检查 If-Modified-Since 头
 *
 * @param ctx joy 上下文
 * @param modTime 修改时间
 * @return 条件结果
 */
func checkIfIfModifiedSince(ctx: JoyContext, modTime: DateTime): JoyCondResult {
    if (ctx.method != JoyHttpConsts.METHOD_GET && ctx.method != JoyHttpConsts.METHOD_HEAD) {
        return JoyCondResult.MatchNone
    }

    let ifModifiedSince = ctx.getHeader(JoyHttpConsts.HEADER_IF_MODIFIED_SINCE)
    if (ifModifiedSince.isNone()) {
        return JoyCondResult.MatchNone
    }

    let headerValue = ifModifiedSince.getOrThrow()
    if (headerValue.isEmpty()) {
        return JoyCondResult.MatchNone
    }

    // 解析HTTP时间格式
    let parsedTime = tryParseHttpTime(headerValue)
    if (parsedTime.isNone()) {
        return JoyCondResult.MatchNone
    }

    // 比较时间（忽略秒以下精度）
    let pt = parsedTime.getOrThrow()
    if (modTime.toUnixTimeStamp().toSeconds() <= pt.toUnixTimeStamp().toSeconds()) {
        return JoyCondResult.MatchFalse
    }

    return JoyCondResult.MatchTrue
}

/**
 * 检查 If-Unmodified-Since 头
 *
 * @param ctx joy 上下文
 * @param modTime 修改时间
 * @return 条件结果
 */
private func checkIfUnmodifiedSince(ctx: JoyContext, modTime: DateTime): JoyCondResult {
    let ifUnmodifiedSince = ctx.getHeader(JoyHttpConsts.HEADER_IF_UNMODIFIED_SINCE)
    if (ifUnmodifiedSince.isNone()) {
        return JoyCondResult.MatchNone
    }

    let headerValue = ifUnmodifiedSince.getOrThrow()
    if (headerValue.isEmpty()) {
        return JoyCondResult.MatchNone
    }

    // 解析HTTP时间格式
    let parsedTime = tryParseHttpTime(headerValue)
    if (parsedTime.isNone()) {
        return JoyCondResult.MatchNone
    }

    // （忽略秒以下精度）
    let pt = parsedTime.getOrThrow()
    if (modTime.toUnixTimeStamp().toSeconds() <= pt.toUnixTimeStamp().toSeconds()) {
        return JoyCondResult.MatchTrue
    }

    return JoyCondResult.MatchFalse
}

/**
 * 检查 If-Range 头
 *
 * @param ctx joy 上下文
 * @param modTime 修改时间
 * @param eTag ETag
 * @return 条件结果
 */
private func checkIfRange(ctx: JoyContext, modTime: DateTime, eTag: String): JoyCondResult {
    if (ctx.method != JoyHttpConsts.METHOD_GET && ctx.method != JoyHttpConsts.METHOD_HEAD) {
        return JoyCondResult.MatchNone
    }

    let ifRange = ctx.getHeader(JoyHttpConsts.HEADER_IF_RANGE)
    if (ifRange.isNone() || ifRange.getOrThrow().isEmpty()) {
        return JoyCondResult.MatchNone
    }

    let headerValue = ifRange.getOrThrow()

    // 尝试解析为ETag
    let (tag, _) = JoyHttpEtag.scan(headerValue)
    if (!tag.isEmpty()) {
        if (JoyHttpEtag.strongMatch(tag, eTag)) {
            return JoyCondResult.MatchTrue
        } else {
            return JoyCondResult.MatchFalse
        }
    }

    // 尝试解析为时间
    let parsedTime = tryParseHttpTime(headerValue)
    if (parsedTime.isNone()) {
        return JoyCondResult.MatchFalse
    }

    let pt = parsedTime.getOrThrow()
    // HTTP 日期只有秒级精度，必须使用秒进行比较
    if (modTime.toUnixTimeStamp().toSeconds() == pt.toUnixTimeStamp().toSeconds()) {
        return JoyCondResult.MatchTrue
    }

    return JoyCondResult.MatchFalse
}

/**
 * 把修改时间格式化并写入 Last-Modified 响应头。
 *
 * @param ctx joy 上下文
 * @param modTime 修改时间
 */
func setLastModified(ctx: JoyContext, modTime: DateTime): Unit {
    ctx.header(JoyHttpConsts.HEADER_LAST_MODIFIED, formatHttpTime(modTime))
}

/**
 * 将 DateTime 格式化为 HTTP 时间格式
 *
 * @param time 本地日期时间
 * @return 格式化的 HTTP 时间字符串
 */
private func formatHttpTime(time: DateTime): String {
    time.format(DateTimeFormat.RFC1123)
}

/**
 * 写入 304 Not Modified 响应
 *
 * @param ctx joy 上下文
 */
func writeNotModified(ctx: JoyContext): Unit {
    // RFC 7232 section 4.1:
    // a sender SHOULD NOT generate representation metadata other than
    // above listed fields unless said metadata exists for purpose of
    // guiding cache updates (e.g., Last-Modified might be useful if
    // response does not have an ETag field).

    // 清除Content-Type, Content-Length, Content-Encoding
    // 注意：仓颉的HTTP响应可能不允许直接删除头，这里需要特殊处理
    // 简化实现：直接返回304状态码

    ctx.status(HttpStatusCode.STATUS_NOT_MODIFIED)
}

/**
 * 写入错误响应
 *
 * @param ctx joy 上下文
 * @param text 错误文本
 * @param code HTTP 状态码
 */
func writeError(ctx: JoyContext, text: String, code: UInt16): Unit {
    ctx.status(code)
    ctx.string(JoyHttpConsts.MIME_TEXT_PLAIN_UTF8, text)
}
