/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.framework

import std.collection.{HashMap, ArrayList}
import std.io.{InputStream, ByteBuffer, copy, StringReader, BufferedInputStream, SeekPosition}
import std.fs.{Path, canonicalize, exists, File, OpenMode}
import std.net.IPAddress
import stdx.net.http.{HttpContext, RedirectHandler, HttpStatusCode, HttpResponseBuilder, HttpResponseWriter, Cookie}
import stdx.encoding.url.URL
import stdx.encoding.json.stream.{JsonDeserializable, JsonSerializable, JsonReader, JsonWriter}
import stdx.encoding.base64.fromBase64String
import cjoy.bind.JoyBindable
import cjoy.framework.api.{JoyContext, JoyConfig, JoyHttpConsts}
import cjoy.framework.chunked.{JoyChunkedWriter, JoySseEmitter}
import cjoy.framework.fs.JoyFileServer
import cjoy.multipart.{getMimeTypeByExt, escapeQuotes}
import cjoy.context.{ServiceContainer}

/**
 * 基于 stdx HttpContext 的 JoyContext 实现，封装请求与响应上下文
 */
public class JoyHttpContext <: JoyContext {
    let _httpContext: HttpContext
    public let _services: ServiceContainer
    private let _config: JoyConfig
    private let _paramMap: HashMap<String, String>
    private let _ctxParamMap: HashMap<String, Any>
    private let _requestBuffer: ByteBuffer = ByteBuffer()
    private var _cookieCache: HashMap<String, String> = HashMap()
    private var _parsedCookie: Bool = false
    private var _status: ?UInt16 = None
    private var _respBody: Any = Option<Any>.None
    private var _respContentType: ?String = None

    // 当前执行的处理链索引
    var _handleIndex: Int = 0

    public init(services: ServiceContainer, httpContext: HttpContext, paramMap: HashMap<String, String>, config: JoyConfig,
        ctxParamMap: HashMap<String, Any>) {
        _services = services
        _httpContext = httpContext
        _config = config
        _paramMap = paramMap
        _ctxParamMap = ctxParamMap
    }

    /**
     * 重置上下文状态，清空参数、Cookie 缓存与响应状态
     */
    public func reset(): Unit {
        _paramMap.clear()
        _ctxParamMap.clear()
        _cookieCache.clear()
        _requestBuffer.clear()
        _handleIndex = 0
        _respBody = Option<Any>.None
        _respContentType = None
        _status = None
        _parsedCookie = false
    }

    /**
     * 重置处理链索引
     */
    public func resetHandleIndex(): Unit {
        _handleIndex = 0
    }

    /**
     * 递增并返回处理链索引
     *
     * @return 递增后的处理链索引
     */
    public func addHandleIndex(): Int {
        _handleIndex += 1
        _handleIndex
    }

    /** 当前处理链索引。 @return 索引值 */
    public prop handleIndex: Int {
        get() {
            _handleIndex
        }
    }

    /**
     * 复制路径参数表
     *
     * @return the cloned path params map
     */
    public func copyParams(): HashMap<String, String> {
        _paramMap.clone()
    }

    /**
     * 复制上下文参数表
     *
     * @return the cloned context params map
     */
    public func copyCtxParams(): HashMap<String, Any> {
        _ctxParamMap.clone()
    }

    /** 获取底层的 HTTP 上下文。 @return HTTP 上下文 */
    public prop httpContext: HttpContext {
        get() {
            _httpContext
        }
    }

    /** 获取引擎配置。 @return 引擎配置 */
    public prop config: JoyConfig {
        get() {
            _config
        }
    }

    /** 获取从请求 URL 中提取的路径参数。 @return 路径参数映射 */
    public prop params: HashMap<String, String> {
        get() {
            _paramMap
        }
    }

    /** 获取请求中的 Cookie 映射（首次访问时解析）。 @return Cookie 映射 */
    public prop cookies: HashMap<String, String> {
        get() {
            if (_parsedCookie) {
                return _cookieCache
            }
            let cookies = _httpContext.request.headers.get(JoyHttpConsts.HEADER_COOKIE)
            for (c in cookies) {
                let arr = c.split(";")
                for (a in arr) {
                    let firstEq = a.indexOf(b'=') ?? 0
                    if (firstEq > 0) {
                        let key = a[0..firstEq].trimAscii()
                        let value = a[firstEq + 1..].trimAscii()
                        _cookieCache.add(key, value)
                    }
                }
            }
            _parsedCookie = true
            _cookieCache
        }
    }

    /** 获取 HTTP 请求方法（GET、POST 等）。 @return 请求方法 */
    public prop method: String {
        get() {
            _httpContext.request.method
        }
    }

    /** 获取 HTTP 响应状态码（默认 200）。 @return 响应状态码 */
    public prop respStatus: UInt16 {
        get() {
            match (_status) {
                case Some(s) => s
                case _ => HttpStatusCode.STATUS_OK
            }
        }
    }

    /** 获取 HTTP 响应体字符串。 @return 响应体字符串 */
    public prop respBody: String {
        get() {
            match (_respBody) {
                case str: String => str
                case bytes: Array<Byte> => String.fromUtf8(bytes)
                case _ => ""
            }
        }
    }

    /** 获取 HTTP 请求路径。 @return 请求路径 */
    public prop path: String {
        get() {
            _httpContext.request.url.path
        }
    }

    /** 获取完整的 HTTP 请求 URL。 @return 请求 URL */
    public prop url: URL {
        get() {
            _httpContext.request.url
        }
    }

    /** 向上下文参数表写入一个值。 @param key 参数名 @param value 参数值 */
    public func set(key: String, value: Any): Unit {
        _ctxParamMap.add(key, value)
    }

    /** 从上下文参数表读取一个值。 @param key 参数名 @return 转换后的值，不存在或类型不匹配时返回 None */
    public func get<T>(key: String): ?T {
        (_ctxParamMap.get(key) ?? Option<Any>.None) as T
    }

    /** 从上下文参数表移除一个值。 @param key 参数名 */
    public func remove(key: String): Unit {
        _ctxParamMap.remove(key)
    }

    /** 获取指定路径参数。 @param name 参数名 @return 参数值，不存在时返回 None */
    public func getParam(name: String): ?String {
        _paramMap.get(name)
    }

    /** 写入一个路径参数。 @param name 参数名 @param value 参数值 */
    public func addParam(name: String, value: String): Unit {
        _paramMap.add(name, value)
    }

    /** 获取指定 URL 查询参数。 @param name 查询参数名 @return 参数值，不存在时返回 None */
    public func getQuery(name: String): ?String {
        _httpContext.request.url.queryForm.get(name)
    }

    /** 获取指定 URL 查询参数，不存在时返回默认值。 @param name 查询参数名 @param defaultValue 默认值 @return 参数值或默认值 */
    public func getQuery(name: String, defaultValue: String): String {
        let val = _httpContext.request.url.queryForm.get(name)
        val ?? defaultValue
    }

    /** 获取指定 URL 查询参数的所有值。 @param name 查询参数名 @return 参数值列表 */
    public func getQueryList(name: String): ArrayList<String> {
        _httpContext.request.url.queryForm.getAll(name)
    }

    /** 获取指定表单字段。 @param name 表单字段名 @return 字段值，不存在时返回 None */
    public func getPostForm(name: String): ?String {
        _httpContext.request.form.get(name)
    }

    /** 获取指定表单字段，不存在时返回默认值。 @param name 表单字段名 @param defaultValue 默认值 @return 字段值或默认值 */
    public func getPostForm(name: String, defaultValue: String): String {
        let val = _httpContext.request.form.get(name)
        val ?? defaultValue
    }

    /** 获取指定表单字段的所有值。 @param name 表单字段名 @return 字段值列表 */
    public func getPostFormList(name: String): ArrayList<String> {
        _httpContext.request.form.getAll(name)
    }

    private func copyRequestBody(): Unit {
        // 不能依赖 bodySize 判断请求体是否存在：chunked 请求的 bodySize 为 None，
        // Expect: 100-continue 请求的 bodySize 为 0，但两者都可能带有请求体。
        if (_requestBuffer.length == 0) {
            copy(_httpContext.request.body, to: _requestBuffer)
        }
    }

    /** 将请求体反序列化为 JSON 对象。 @return 反序列化结果，请求体为空或 Content-Type 非 JSON 时返回 None */
    public func readJson<T>(): ?T where T <: JsonDeserializable<T> {
        copyRequestBody()
        if (_requestBuffer.length == 0) {
            return None
        }
        if (!getContentType().startsWith(JoyHttpConsts.MIME_APP_JSON)) {
            return None
        }
        let buffer = BufferedInputStream(_requestBuffer)
        let reader = JsonReader(buffer)
        let res = T.fromJson(reader)
        _requestBuffer.seek(SeekPosition.Begin(0))
        res
    }

    /** 读取原始请求体字节。 @return 请求体字节数组 */
    public func readRawData(): Array<Byte> {
        copyRequestBody()
        _requestBuffer.bytes()
    }

    /** 将请求体读取为字符串。 @return 请求体字符串 */
    public func readString(): String {
        copyRequestBody()
        let reader = StringReader(BufferedInputStream(_requestBuffer))
        let res = reader.readToEnd()
        _requestBuffer.seek(SeekPosition.Begin(0))
        res
    }

    /** 将请求体绑定为字符串。 @return 请求体字符串，请求体为空时返回 None */
    public func bindStringBody(): ?String {
        copyRequestBody()
        if (_requestBuffer.length == 0) {
            return None
        }
        let reader = StringReader(BufferedInputStream(_requestBuffer))
        let res = reader.readToEnd()
        _requestBuffer.seek(SeekPosition.Begin(0))
        res
    }

    /** 将 URL 查询参数绑定为指定类型。 @return 绑定后的对象，查询参数为空时返回 None */
    public func bindQuery<T>(): ?T where T <: JoyBindable<T> {
        if (_httpContext.request.url.queryForm.isEmpty()) {
            return None
        }
        T.bind(_httpContext.request.url.queryForm, "", None, None)
    }

    /** 将表单字段绑定为指定类型。 @return 绑定后的对象，表单为空时返回 None */
    public func bindPostForm<T>(): ?T where T <: JoyBindable<T> {
        if (_httpContext.request.form.isEmpty()) {
            return None
        }
        T.bind(_httpContext.request.form, "", None, None)
    }

    /** 将请求头绑定为指定类型。 @return 绑定后的对象，请求头为空时返回 None */
    public func bindHeader<T>(): ?T where T <: JoyBindable<T> {
        if (_httpContext.request.headers.isEmpty()) {
            return None
        }
        T.bind(_httpContext.request.headers, "", None, None)
    }

    /** 将 JSON 请求体绑定为指定类型。 @return 绑定后的对象，请求体为空或 Content-Type 非 JSON 时返回 None */
    public func bindJsonBody<T>(): ?T where T <: JsonDeserializable<T> {
        readJson<T>()
    }

    /** 设置 JSON 响应体与 Content-Type，并返回当前上下文。 @param body 可序列化的响应对象 @return 当前上下文 */
    public func json<T>(body: T): JoyContext where T <: JsonSerializable {
        let buffer = ByteBuffer()
        let writer = JsonWriter(buffer)
        writer.writeValue(body)
        writer.flush()
        _respBody = buffer.bytes()
        _httpContext.responseBuilder.body(buffer)
        contentType(JoyHttpConsts.MIME_APP_JSON_UTF8)
        this
    }

    /** 设置 JSON 字符串响应体与 Content-Type，并返回当前上下文。 @param body JSON 字符串 @return 当前上下文 */
    public func json(body: String): JoyContext {
        _respBody = body
        string(JoyHttpConsts.MIME_APP_JSON_UTF8, body)
        this
    }

    /** 设置指定 Content-Type 的文本响应体，并返回当前上下文。 @param contentType 响应的 Content-Type @param body 响应体字符串 @return 当前上下文 */
    public func string(contentType: String, body: String): JoyContext {
        _respBody = body
        _httpContext.responseBuilder.body(body)
        this.contentType(contentType)
        this
    }

    /** 设置纯文本 UTF-8 响应体，并返回当前上下文。 @param body 响应体字符串 @return 当前上下文 */
    public func string(body: String): JoyContext {
        _respBody = body
        string(JoyHttpConsts.MIME_TEXT_PLAIN_UTF8, body)
        this
    }

    /**
     * 使用文本/纯文本正文和 OK(200) 状态码进行回复
     *
     * @param body 字符串正文
     */
    public func text(body: String): JoyContext {
        _respBody = body
        string(JoyHttpConsts.MIME_TEXT_PLAIN_UTF8, body)
        this
    }

    /**
     * 使用 HTML 正文和 OK(200) 状态码进行回复
     *
     * @param body HTML 正文字符串
     */
    public func html(body: String): JoyContext {
        _respBody = body
        string("text/html; charset=utf-8", body)
        this
    }

    /** 设置二进制响应体，并返回当前上下文。 @param body 响应体字节数组 @return 当前上下文 */
    public func data(body: Array<Byte>): JoyContext {
        _respBody = body
        _httpContext.responseBuilder.body(body)
        this
    }

    /** 从输入流读取响应体，并返回当前上下文。 @param body 响应体输入流 @return 当前上下文 */
    public func data(body: InputStream): JoyContext {
        let buffer = ByteBuffer()
        copy(body, to: buffer)
        let bytes = buffer.bytes()

        _respBody = bytes
        _httpContext.responseBuilder.body(bytes)
        this
    }

    /** 将指定文件作为响应体返回，文件不存在时返回 404。 @param filePath 文件路径 @return 当前上下文 */
    public func file(filePath: String): JoyContext {
        // canonicalize 对不存在的路径会抛异常，所以必须先判断存在性
        if (!exists(filePath)) {
            notFound()
        } else {
            let fp = canonicalize(filePath)
            JoyFileServer.serveFile(this, fp)
        }
        this
    }

    /** 以附件形式返回指定文件，文件不存在时返回 404。 @param filePath 文件路径 @return 当前上下文 */
    public func attachment(filePath: String): JoyContext {
        if (!exists(filePath)) {
            notFound()
        } else {
            let fp = canonicalize(filePath)
            let filename = fp.fileName
            let contentType = getMimeTypeByExt(".${fp.extensionName}") ?? JoyHttpConsts.MIME_APP_OCTET_STREAM
            header(JoyHttpConsts.HEADER_CONTENT_DISPOSITION, "attachment; filename=\"${escapeQuotes(filename)}\"")
            header(JoyHttpConsts.HEADER_CONTENT_TYPE, contentType)
            header(JoyHttpConsts.HEADER_TRANSFER_ENCODING, "chunked")

            try (file = File(fp, OpenMode.Read)) {
                let writer = HttpResponseWriter(_httpContext)
                let buf = Array<UInt8>(1024, repeat: 0)
                while (true) {
                    let readLen = file.read(buf)
                    if (readLen > 0) {
                        writer.write(buf[..readLen])
                    } else {
                        break
                    }
                }
            }
        }
        this
    }

    /** 设置响应 Content-Type（仅首次生效），并返回当前上下文。 @param contentType 响应的 Content-Type @return 当前上下文 */
    public func contentType(contentType: String): JoyContext {
        if (_respContentType.isNone()) {
            _respContentType = contentType
            _httpContext.responseBuilder.header(JoyHttpConsts.HEADER_CONTENT_TYPE, contentType)
        }
        this
    }

    /** 按配置中的代理头获取客户端 IP，未找到时回退到远端地址。 @return 客户端 IP 字符串 */
    public func getClientIP(): String {
        for (x in _config.remoteIPHeaders) {
            if (let Some(value) <- getHeader(x)) {
                // X-Forwarded-For 可能是 "client, proxy1, proxy2" 形式，取第一个
                let first = value.split(",")[0].trimAscii()
                if (let Some(ip) <- IPAddress.tryParse(first)) {
                    return ip.toString()
                }
            }
        }
        getRemoteIP()
    }

    /** 获取直连远端地址的 IP 部分。 @return 远端 IP 字符串 */
    public func getRemoteIP(): String {
        let remoteAddr = _httpContext.request.remoteAddr
        // IPv6 地址格式为 "[::1]:port"
        if (remoteAddr.startsWith("[")) {
            if (let Some(end) <- remoteAddr.indexOf(b']')) {
                if (end > 0) {
                    return remoteAddr[1..end]
                }
            }
        }
        // IPv4 地址格式为 "127.0.0.1:port" 或 "127.0.0.1"
        if (let Some(idx) <- remoteAddr.lastIndexOf(b':')) {
            if (idx > 0) {
                return remoteAddr[0..idx]
            }
        }
        remoteAddr
    }

    /** 获取请求 Content-Type 头，不存在时返回空字符串。 @return Content-Type 字符串 */
    public func getContentType(): String {
        _httpContext.request.headers.getFirst(JoyHttpConsts.HEADER_CONTENT_TYPE) ?? ""
    }

    /** 获取指定请求头的第一个值。 @param name 头名称 @return 头值，不存在时返回 None */
    public func getHeader(name: String): ?String {
        _httpContext.request.headers.getFirst(name)
    }

    /** 获取指定请求头的所有值。 @param name 头名称 @return 头值集合 */
    public func getHeaderList(name: String): Collection<String> {
        _httpContext.request.headers.get(name)
    }

    /** 设置响应状态码，并返回当前上下文。 @param status HTTP 状态码 @return 当前上下文 */
    public func status(status: UInt16): JoyContext {
        _httpContext.responseBuilder.status(status)
        _status = status
        this
    }

    /** 将响应状态码设为 200 OK，并返回当前上下文。 @return 当前上下文 */
    public func ok(): JoyContext {
        status(HttpStatusCode.STATUS_OK)
    }

    /** 写入一个响应头，并返回当前上下文。 @param name 头名称 @param value 头值 @return 当前上下文 */
    public func header(name: String, value: String): JoyContext {
        _httpContext.responseBuilder.header(name, value)
        this
    }

    /** 获取指定请求 Cookie 的值。 @param name Cookie 名称 @return Cookie 值，不存在时返回 None */
    public func getCookie(name: String): ?String {
        this.cookies.get(name)
    }

    /** 写入一个 Set-Cookie 响应头，并返回当前上下文。 @param cookie Cookie 对象 @return 当前上下文 */
    public func cookie(cookie: Cookie): JoyContext {
        _httpContext.responseBuilder.header(JoyHttpConsts.HEADER_SET_COOKIE, cookie.toSetCookieString())
        this
    }

    /** 发送重定向响应。 @param status 重定向状态码 @param location 目标地址 */
    public func redirect(status: UInt16, location: String): Unit {
        _status = status
        RedirectHandler(location, status).handle(_httpContext)
    }

    /** 调用配置的 404 处理器返回未找到响应。 */
    public func notFound(): Unit {
        _config.notFoundHandler.handle(this)
    }

    /** 创建分块响应写入器。 @return 分块写入器 */
    public func chunkedWriter(): JoyChunkedWriter {
        JoyChunkedWriter(_httpContext)
    }

    /** 创建 SSE 事件发射器。 @return SSE 事件发射器 */
    public func eventEmitter(): JoySseEmitter {
        JoySseEmitter(_httpContext)
    }

    /** 解析 Basic 认证头，返回用户名和密码。 @return 用户名和密码元组，认证头缺失或格式错误时返回 None */
    public func basicAuth(): ?(String, String) {
        let auth = getHeader(JoyHttpConsts.HEADER_AUTHORIZATION)
        if (auth.isNone()) {
            return None
        }

        let b64 = auth.getOrThrow().split(" ")
        if (b64.size != 2 || b64[0].trimAscii().toAsciiLower() != "basic") {
            return None
        }

        let decode = fromBase64String(b64[1])
        if (decode.isNone()) {
            return None
        }

        let upStr = String.fromUtf8(decode.getOrThrow())
        // 用户名不能包含冒号，但密码可以，只能在第一个冒号处拆分
        let pos = upStr.indexOf(b':') ?? return None
        (upStr[..pos], upStr[pos + 1..])
    }

    /**
     * 通过名称从服务容器获取服务
     *
     * @param name 服务名称
     * @return 服务实例，未找到时返回 None
     */
    public func getService<T>(name: String): ?T {
        _services.getService<T>(name)
    }
}
