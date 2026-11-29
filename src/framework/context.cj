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

    // the index of executing handler chain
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
     * reset the context state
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
     * reset the handler chain index
     */
    public func resetHandleIndex(): Unit {
        _handleIndex = 0
    }

    /**
     * increment and return the handler chain index
     *
     * @return the new handler chain index
     */
    public func addHandleIndex(): Int {
        _handleIndex += 1
        _handleIndex
    }

    public prop handleIndex: Int {
        get() {
            _handleIndex
        }
    }

    /**
     * copy the path params
     *
     * @return the cloned path params map
     */
    public func copyParams(): HashMap<String, String> {
        _paramMap.clone()
    }

    /**
     * copy the context params
     *
     * @return the cloned context params map
     */
    public func copyCtxParams(): HashMap<String, Any> {
        _ctxParamMap.clone()
    }

    public prop httpContext: HttpContext {
        get() {
            _httpContext
        }
    }

    public prop config: JoyConfig {
        get() {
            _config
        }
    }

    public prop params: HashMap<String, String> {
        get() {
            _paramMap
        }
    }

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

    public prop method: String {
        get() {
            _httpContext.request.method
        }
    }

    public prop respStatus: UInt16 {
        get() {
            match (_status) {
                case Some(s) => s
                case _ => HttpStatusCode.STATUS_OK
            }
        }
    }

    public prop respBody: String {
        get() {
            match (_respBody) {
                case str: String => str
                case bytes: Array<Byte> => String.fromUtf8(bytes)
                case _ => ""
            }
        }
    }

    public prop path: String {
        get() {
            _httpContext.request.url.path
        }
    }

    public prop url: URL {
        get() {
            _httpContext.request.url
        }
    }

    public func set(key: String, value: Any): Unit {
        _ctxParamMap.add(key, value)
    }

    public func get<T>(key: String): ?T {
        (_ctxParamMap.get(key) ?? Option<Any>.None) as T
    }

    public func remove(key: String): Unit {
        _ctxParamMap.remove(key)
    }

    public func getParam(name: String): ?String {
        _paramMap.get(name)
    }

    public func addParam(name: String, value: String): Unit {
        _paramMap.add(name, value)
    }

    public func getQuery(name: String): ?String {
        _httpContext.request.url.queryForm.get(name)
    }

    public func getQuery(name: String, defaultValue: String): String {
        let val = _httpContext.request.url.queryForm.get(name)
        val ?? defaultValue
    }

    public func getQueryList(name: String): ArrayList<String> {
        _httpContext.request.url.queryForm.getAll(name)
    }

    public func getPostForm(name: String): ?String {
        _httpContext.request.form.get(name)
    }

    public func getPostForm(name: String, defaultValue: String): String {
        let val = _httpContext.request.form.get(name)
        val ?? defaultValue
    }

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

    public func readRawData(): Array<Byte> {
        copyRequestBody()
        _requestBuffer.bytes()
    }

    public func readString(): String {
        copyRequestBody()
        let reader = StringReader(BufferedInputStream(_requestBuffer))
        let res = reader.readToEnd()
        _requestBuffer.seek(SeekPosition.Begin(0))
        res
    }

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

    public func bindQuery<T>(): ?T where T <: JoyBindable<T> {
        if (_httpContext.request.url.queryForm.isEmpty()) {
            return None
        }
        T.bind(_httpContext.request.url.queryForm, "", None, None)
    }

    public func bindPostForm<T>(): ?T where T <: JoyBindable<T> {
        if (_httpContext.request.form.isEmpty()) {
            return None
        }
        T.bind(_httpContext.request.form, "", None, None)
    }

    public func bindHeader<T>(): ?T where T <: JoyBindable<T> {
        if (_httpContext.request.headers.isEmpty()) {
            return None
        }
        T.bind(_httpContext.request.headers, "", None, None)
    }

    public func bindJsonBody<T>(): ?T where T <: JsonDeserializable<T> {
        readJson<T>()
    }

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

    public func json(body: String): JoyContext {
        _respBody = body
        string(JoyHttpConsts.MIME_APP_JSON_UTF8, body)
        this
    }

    public func string(contentType: String, body: String): JoyContext {
        _respBody = body
        _httpContext.responseBuilder.body(body)
        this.contentType(contentType)
        this
    }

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

    public func data(body: Array<Byte>): JoyContext {
        _respBody = body
        _httpContext.responseBuilder.body(body)
        this
    }

    public func data(body: InputStream): JoyContext {
        let buffer = ByteBuffer()
        copy(body, to: buffer)
        let bytes = buffer.bytes()

        _respBody = bytes
        _httpContext.responseBuilder.body(bytes)
        this
    }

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

    public func contentType(contentType: String): JoyContext {
        if (_respContentType.isNone()) {
            _respContentType = contentType
            _httpContext.responseBuilder.header(JoyHttpConsts.HEADER_CONTENT_TYPE, contentType)
        }
        this
    }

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

    public func getContentType(): String {
        _httpContext.request.headers.getFirst(JoyHttpConsts.HEADER_CONTENT_TYPE) ?? ""
    }

    public func getHeader(name: String): ?String {
        _httpContext.request.headers.getFirst(name)
    }

    public func getHeaderList(name: String): Collection<String> {
        _httpContext.request.headers.get(name)
    }

    public func status(status: UInt16): JoyContext {
        _httpContext.responseBuilder.status(status)
        _status = status
        this
    }

    public func ok(): JoyContext {
        status(HttpStatusCode.STATUS_OK)
    }

    public func header(name: String, value: String): JoyContext {
        _httpContext.responseBuilder.header(name, value)
        this
    }

    public func getCookie(name: String): ?String {
        this.cookies.get(name)
    }

    public func cookie(cookie: Cookie): JoyContext {
        _httpContext.responseBuilder.header(JoyHttpConsts.HEADER_SET_COOKIE, cookie.toSetCookieString())
        this
    }

    public func redirect(status: UInt16, location: String): Unit {
        _status = status
        RedirectHandler(location, status).handle(_httpContext)
    }

    public func notFound(): Unit {
        _config.notFoundHandler.handle(this)
    }

    public func chunkedWriter(): JoyChunkedWriter {
        JoyChunkedWriter(_httpContext)
    }

    public func eventEmitter(): JoySseEmitter {
        JoySseEmitter(_httpContext)
    }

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
