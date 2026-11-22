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

package cjoy.fs

import std.collection.ArrayList
import std.fs.{Path, exists, File, OpenMode, FileInfo, Directory}
import std.io.SeekPosition
import std.time.DateTime
import stdx.net.http.{HttpStatusCode, HttpResponseWriter}
import cjoy.framework.{JoyContext, JoyHttpConsts}
import cjoy.multipart.{getMimeTypeByExt, JoyMultiPartWriter}

/**
 * HTTP 条件结果
 */
enum JoyCondResult {
    | MatchNone
    | MatchTrue
    | MatchFalse
}

/**
 * 用于提供静态文件的文件服务器
 *
 */
public class JoyFileServer {
    // 默认缓冲区大小
    private static const BUFFER_SIZE: Int = 32 * 1024 // 32KB

    // index.html 文件名
    private static const INDEX_PAGE: String = "index.html"

    /**
     * 从本地文件系统提供文件
     *
     * @param ctx joy 上下文
     * @param filePath 要提供服务的文件路径
     * @throws IOException 如果文件不存在
     */
    public static func serveFile(ctx: JoyContext, filePath: Path): Unit {
        if (!exists(filePath)) {
            writeError(ctx, "file not found", HttpStatusCode.STATUS_NOT_FOUND)
            return
        }

        let fileInfo = FileInfo(filePath)
        // 检查是否是目录
        if (fileInfo.isDirectory()) {
            serveDirectory(ctx, filePath, fileInfo)
            return
        }

        serveContent(ctx, filePath, None, None)
    }

    /**
     * 从提供的读取器提供内容
     *
     * @param ctx joy 上下文
     * @param filePath 要提供服务的文件路径
     * @param modTime 内容修改时间，None 表示使用文件修改时间
     * @param eTag 内容的 ETag，None 表示自动生成
     * @throws IOException 如果文件不存在
     */
    public static func serveContent(ctx: JoyContext, filePath: Path, modTime: ?DateTime, eTag: ?String): Unit {
        if (!exists(filePath)) {
            writeError(ctx, "file not found", HttpStatusCode.STATUS_NOT_FOUND)
            return
        }

        let fileInfo = FileInfo(filePath)

        // 获取文件大小
        let size = fileInfo.size
        if (size < 0) {
            writeError(ctx, "negative content size computed", HttpStatusCode.STATUS_INTERNAL_SERVER_ERROR)
            return
        }

        // 获取修改时间
        let fileModTime = fileInfo.lastModificationTime
        let realModTime = modTime ?? fileModTime

        // 生成ETag
        let realETag = eTag ?? JoyHttpEtag.generate(size, fileModTime)

        // 设置Last-Modified头
        if (let Some(mt) <- modTime) {
            setLastLastModified(ctx, mt)
        } else {
            setLastLastModified(ctx, fileModTime)
        }

        // 设置ETag头
        ctx.header(JoyHttpConsts.HEADER_ETAG, realETag)

        // 检查预条件，并取回实际需要处理的 Range 头（If-Range 不匹配时会被置空）
        let (done, rangeStr) = checkPreconditions(ctx, realModTime, realETag)
        if (done) {
            return
        }

        // Content-Type 必须根据文件扩展名判断，不能读取客户端请求头
        let contentType = getMimeTypeByExt(".${filePath.extensionName}") ?? JoyHttpConsts.MIME_APP_OCTET_STREAM

        if (rangeStr.isEmpty()) {
            sendWholeFile(ctx, filePath, size, contentType)
        } else {
            // 处理Range请求
            handleRangeRequest(ctx, filePath, rangeStr, size, contentType)
        }
    }

    /**
     * 使用 index.html 或目录列表服务目录
     *
     * @param ctx joy 上下文
     * @param dirPath 目录路径
     * @param fileInfo 目录文件信息
     * @throws IOException 如果目录不存在
     */
    private static func serveDirectory(ctx: JoyContext, dirPath: Path, fileInfo: FileInfo): Unit {
        // 检查URL路径是否以/结尾
        let requestPath = ctx.path
        if (!requestPath.endsWith("/")) {
            // 重定向到带斜杠的路径
            let newPath = if (requestPath.isEmpty()) {
                "/"
            } else {
                "${requestPath}/"
            }
            let query = ctx.url.query
            let location = if (query.isNone()) {
                newPath
            } else {
                "${newPath}?${query.getOrThrow()}"
            }
            ctx.header(JoyHttpConsts.HEADER_LOCATION, location)
            ctx.status(HttpStatusCode.STATUS_MOVED_PERMANENTLY)
            return
        }

        // 尝试查找index.html
        let indexPath = Path("${dirPath}/${INDEX_PAGE}")
        if (exists(indexPath)) {
            let indexFileInfo = FileInfo(indexPath)
            if (!indexFileInfo.isDirectory()) {
                serveContent(ctx, indexPath, None, None)
                return
            }
        }

        // 没有index.html，显示目录列表
        let fileModTime = fileInfo.lastModificationTime

        // 检查If-Modified-Since
        let condResult = checkIfIfModifiedSince(ctx, fileModTime)
        match (condResult) {
            case MatchFalse =>
                writeNotModified(ctx)
                return
            case _ => ()
        }

        setLastLastModified(ctx, fileModTime)
        ctx.header(JoyHttpConsts.HEADER_CONTENT_TYPE, "text/html; charset=utf-8")

        let writer = HttpResponseWriter(ctx.httpContext)
        let html = buildDirList(dirPath, requestPath)
        writer.write(html.toArray())
    }

    /**
     * 忽略 Range 头，返回完整文件
     */
    private static func sendWholeFile(ctx: JoyContext, filePath: Path, size: Int64, contentType: String): Unit {
        ctx.status(HttpStatusCode.STATUS_OK)
        ctx.header(JoyHttpConsts.HEADER_CONTENT_TYPE, contentType)
        ctx.header(JoyHttpConsts.HEADER_CONTENT_LENGTH, "${size}")
        sendFile(ctx, filePath, 0, size)
    }

    /**
     * 处理 Range 请求
     *
     * @param ctx joy 上下文
     * @param filePath 文件路径
     * @param rangeStr Range 头字符串
     * @param size 文件大小
     * @param contentType 内容类型
     */
    private static func handleRangeRequest(ctx: JoyContext, filePath: Path, rangeStr: String, size: Int64,
        contentType: String): Unit {
        // 空表示没有可切分的字节范围，按 RFC 7233 忽略 Range，返回 200 及空响应体
        if (size == 0) {
            sendWholeFile(ctx, filePath, size, contentType)
            return
        }

        // 解析 Range 头；解析失败且已写入 416 响应时直接返回
        let parsed = parseRanges(ctx, rangeStr, size)
        if (parsed.isNone()) {
            return
        }
        var ranges = parsed.getOrThrow()

        if (ranges.sumSize() > size) {
            // 所有范围的总字节数大于文件本身，可能是攻击或异常客户端，忽略 Range 请求
            ranges = JoyHttpRangs()
        }
        if (ranges.isEmpty()) {
            // 越界范围或总大小异常时按 RFC 忽略 Range，返回 200 完整文件
            sendWholeFile(ctx, filePath, size, contentType)
            return
        }

        if (ranges.size == 1) {
            sendSingleRange(ctx, filePath, ranges[0], size, contentType)
        } else {
            sendMultiRange(ctx, filePath, ranges, size, contentType)
        }
    }

    /**
     * 解析 Range 头；越界范围按 RFC 忽略，非法格式写入 416 响应
     *
     * @param ctx joy 上下文
     * @param rangeStr Range 头字符串
     * @param size 文件大小
     * @return 范围列表；已写入错误响应时返回 None
     */
    private static func parseRanges(ctx: JoyContext, rangeStr: String, size: Int64): Option<JoyHttpRangs> {
        try {
            return Some(JoyHttpRange.parse(rangeStr, size))
        } catch (e: IllegalArgumentException) {
            if (e.message.indexOf("overlap").isSome()) {
                // 一些客户端会在所有请求中添加 Range 头限制响应大小，此时忽略范围头部
                return Some(JoyHttpRangs())
            }
            ctx.header(JoyHttpConsts.HEADER_CONTENT_RANGE, "bytes */${size}")
            writeError(ctx, "Requested Range Not Satisfiable", HttpStatusCode.STATUS_REQUESTED_RANGE_NOT_SATISFIABLE)
            return None
        }
    }

    /**
     * 发送单部分 206 响应
     *
     * @param ctx joy 上下文
     * @param filePath 文件路径
     * @param r 字节范围
     * @param size 文件大小
     * @param contentType 内容类型
     */
    private static func sendSingleRange(ctx: JoyContext, filePath: Path, r: JoyHttpRange, size: Int64,
        contentType: String): Unit {
        // RFC 7233, Section 4.1:
        // 仅传输单个部件时，206 响应必须生成 Content-Range 头描述所选表示，
        // 且不能生成 multipart 响应，因为客户端可能不支持多部分响应。
        ctx.header(JoyHttpConsts.HEADER_CONTENT_TYPE, contentType)
        ctx.header(JoyHttpConsts.HEADER_CONTENT_LENGTH, "${r.length}")
        ctx.header(JoyHttpConsts.HEADER_ACCEPT_RANGES, "bytes")
        ctx.header(JoyHttpConsts.HEADER_CONTENT_RANGE, r.contentRange(size))
        ctx.status(HttpStatusCode.STATUS_PARTIAL_CONTENT)
        if (ctx.method != JoyHttpConsts.METHOD_HEAD) {
            sendFile(ctx, filePath, r.start, r.length)
        }
    }

    /**
     * 发送多部分 multipart/byteranges 响应头，并在非 HEAD 请求时写入响应体
     *
     * @param ctx joy 上下文
     * @param filePath 文件路径
     * @param ranges 字节范围列表
     * @param size 文件大小
     * @param contentType 内容类型
     */
    private static func sendMultiRange(ctx: JoyContext, filePath: Path, ranges: JoyHttpRangs, size: Int64,
        contentType: String): Unit {
        // 先确定边界，使 Content-Length（mimeSize）与 Content-Type 使用同一个边界值
        let boundaryWriter = JoyMultiPartWriter(CountingWriter())
        let boundary = boundaryWriter.boundary
        let sendSize = ranges.mimeSize(contentType, size, boundary: boundary)
        // HEAD 必须与 GET 返回相同的响应头
        ctx.header(JoyHttpConsts.HEADER_CONTENT_LENGTH, "${sendSize}")
        ctx.header(JoyHttpConsts.HEADER_ACCEPT_RANGES, "bytes")
        ctx.header(JoyHttpConsts.HEADER_CONTENT_TYPE, "multipart/byteranges; boundary=" + boundary)
        ctx.status(HttpStatusCode.STATUS_PARTIAL_CONTENT)
        if (ctx.method != JoyHttpConsts.METHOD_HEAD) {
            writeMultiPartBody(ctx, filePath, ranges, size, contentType, boundary)
        }
    }

    /**
     * 写入多部分响应体
     *
     * @param ctx joy 上下文
     * @param filePath 文件路径
     * @param ranges 字节范围列表
     * @param size 文件大小
     * @param contentType 内容类型
     * @param boundary multipart 边界值
     */
    private static func writeMultiPartBody(ctx: JoyContext, filePath: Path, ranges: JoyHttpRangs, size: Int64,
        contentType: String, boundary: String): Unit {
        let writer = JoyHttpResponseWriter(ctx)
        let mw = JoyMultiPartWriter(writer, boundry: boundary)
        func write(buf: Array<Byte>): Unit {
            mw.writePartData(buf)
        }

        try (file = File(filePath, OpenMode.Read)) {
            for (ra in ranges) {
                mw.createPart(ra.mimeHeaders(contentType, size))
                readFileToWriter(file, ra.start, ra.length, write)
            }
            // 关闭 multipart 写入器以写入结束边界
            mw.close()
        }
    }

    /**
     * 发送文件内容
     *
     * @param ctx joy 上下文
     * @param filePath 文件路径
     * @param offset 读取起始偏移量
     * @param length 读取长度
     */
    private static func sendFile(ctx: JoyContext, filePath: Path, offset: Int64, length: Int64): Unit {
        let writer = JoyHttpResponseWriter(ctx)
        func write(buf: Array<Byte>): Unit {
            writer.write(buf)
        }
        try (file = File(filePath, OpenMode.Read)) {
            readFileToWriter(file, offset, length, write)
        }
    }

    private static func readFileToWriter(file: File, offset: Int64, length: Int64, writer: (buf: Array<Byte>) -> Unit): Unit {
        let buf = Array<Byte>(BUFFER_SIZE, repeat: 0)
        // 跳转到offset (from beginning of file)
        if (offset > 0) {
            file.seek(SeekPosition.Begin(offset))
        }

        var remaining = length
        while (remaining > 0) {
            let readLen = if (remaining > BUFFER_SIZE) {
                BUFFER_SIZE
            } else {
                remaining
            }

            let actualRead = file.read(buf[..readLen])
            if (actualRead <= 0) {
                break
            }
            writer(buf[..actualRead])
            remaining -= actualRead
        }
    }

    /**
     * 构建目录列表 HTML
     *
     * @param dirPath 目录路径
     * @param requestPath 请求 URL 路径
     * @return HTML 字符串
     */
    static func buildDirList(dirPath: Path, requestPath: String): String {
        let sb = StringBuilder()

        // HTML头部
        sb.append("<!doctype html>\n")
        sb.append("<html>\n")
        sb.append("<head>\n")
        sb.append("<meta name=\"viewport\" content=\"width=device-width\">\n")
        sb.append("<title>Directory listing</title>\n")
        sb.append("</head>\n")
        sb.append("<body>\n")
        sb.append("<h1>Directory listing: ${escapeHtml(requestPath)}</h1>\n")
        sb.append("<pre>\n")

        // 添加父目录链接（如果不是根目录）
        if (requestPath != "/") {
            let parentPath = getParentPath(requestPath)
            sb.append("<a href=\"${parentPath}\">../</a>\n")
        }

        // 列出目录内容：子项链接基于当前请求目录（requestPath 已经以 '/' 结尾）
        let files = Directory.readFrom(dirPath)
        var dirUrl = requestPath
        if (!dirUrl.endsWith("/")) {
            dirUrl += "/"
        }
        for (file in files) {
            let name = file.name
            var path = dirUrl + name
            var label = name
            if (file.isDirectory()) {
                path += "/"
                label += "/"
            }
            sb.append("<a href=\"${escapeHtml(path)}\">${escapeHtml(label)}</a>\n")
        }

        sb.append("</pre>\n")
        sb.append("</body>\n")
        sb.append("</html>\n")

        sb.toString()
    }

    /**
     * 从 URL 路径获取父路径
     *
     * @param path URL 路径
     * @return 父路径
     */
    private static func getParentPath(path: String): String {
        if (path.isEmpty()) {
            return "/"
        }

        let trimmed = path.trimEnd("/")
        if (trimmed.isEmpty()) {
            return "/"
        }

        if (let Some(lastSlash) <- trimmed.lastIndexOf("/")) {
            if (lastSlash == 0) {
                return "/"
            }
            trimmed[..lastSlash]
        } else {
            "/"
        }
    }

    /**
     * 转义 HTML 特殊字符
     *
     * @param str 要转义的字符串
     * @return 转义后的字符串
     */
    private static func escapeHtml(str: String): String {
        str.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;").replace("'", "&#39;")
    }
}
