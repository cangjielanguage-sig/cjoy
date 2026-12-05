/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.framework.api

/**
 * HTTP 常量，包括方法名称、内容类型和头名称
 */
public struct JoyHttpConsts {
    // HTTP 请求方法
    /** POST 方法。 */
    public static const METHOD_POST: String = "POST"
    /** GET 方法。 */
    public static const METHOD_GET: String = "GET"
    /** PUT 方法。 */
    public static const METHOD_PUT: String = "PUT"
    /** PATCH 方法。 */
    public static const METHOD_PATCH: String = "PATCH"
    /** DELETE 方法。 */
    public static const METHOD_DELETE: String = "DELETE"
    /** HEAD 方法。 */
    public static const METHOD_HEAD: String = "HEAD"
    /** OPTIONS 方法。 */
    public static const METHOD_OPTIONS: String = "OPTIONS"

    // 内容类型（Content-Type）
    /** JSON 内容类型。 */
    public static const MIME_APP_JSON: String = "application/json"
    /** JSON 内容类型（UTF-8 字符集）。 */
    public static const MIME_APP_JSON_UTF8: String = "application/json; charset=utf-8"
    /** SSE 事件流内容类型。 */
    public static const MIME_TEXT_EVENT_STREAM: String = "text/event-stream"
    /** 纯文本内容类型。 */
    public static const MIME_TEXT_PLAIN: String = "text/plain"
    /** 纯文本内容类型（UTF-8 字符集）。 */
    public static const MIME_TEXT_PLAIN_UTF8: String = "text/plain; charset=utf-8"
    /** 二进制流内容类型。 */
    public static const MIME_APP_OCTET_STREAM: String = "application/octet-stream"
    /** 表单 URL 编码内容类型。 */
    public static const MIME_APP_FORM_URL_ENCODED: String = "application/x-www-form-urlencoded"

    // HTTP 头名称
    /** HTTP 头名称常量："Accept"。 */
    public static const HEADER_ACCEPT: String = "Accept"
    /** HTTP 头名称常量："Accept-CH"。 */
    public static const HEADER_ACCEPT_CH: String = "Accept-CH"
    /** HTTP 头名称常量："Accept-Charset"。 */
    public static const HEADER_ACCEPT_CHARSET: String = "Accept-Charset"
    /** HTTP 头名称常量："Accept-Encoding"。 */
    public static const HEADER_ACCEPT_ENCODING: String = "Accept-Encoding"
    /** HTTP 头名称常量："Accept-Language"。 */
    public static const HEADER_ACCEPT_LANGUAGE: String = "Accept-Language"
    /** HTTP 头名称常量："Accept-CH-Lifetime"。 */
    public static const HEADER_ACCEPT_CH_LIFETIME: String = "Accept-CH-Lifetime"
    /** HTTP 头名称常量："Accept-Patch"。 */
    public static const HEADER_ACCEPT_PATCH: String = "Accept-Patch"
    /** HTTP 头名称常量："Accept-Push-Policy"。 */
    public static const HEADER_ACCEPT_PUSH_POLICY: String = "Accept-Push-Policy"
    /** HTTP 头名称常量："Accept-Signature"。 */
    public static const HEADER_ACCEPT_SIGNATURE: String = "Accept-Signature"
    /** HTTP 头名称常量："Accept-Ranges"。 */
    public static const HEADER_ACCEPT_RANGES: String = "Accept-Ranges"
    /** HTTP 头名称常量："Access-Control-Allow-Private-Network"。 */
    public static const HEADER_ACCESS_CONTROL_ALLOW_PRIVATE_NETWORK: String = "Access-Control-Allow-Private-Network"
    /** HTTP 头名称常量："Access-Control-Request-Private-Network"。 */
    public static const HEADER_ACCESS_CONTROL_REQUEST_PRIVATE_NETWORK: String = "Access-Control-Request-Private-Network"
    /** HTTP 头名称常量："Access-Control-Allow-Credentials"。 */
    public static const HEADER_ACCESS_CONTROL_ALLOW_CREDENTIALS: String = "Access-Control-Allow-Credentials"
    /** HTTP 头名称常量："Access-Control-Allow-Headers"。 */
    public static const HEADER_ACCESS_CONTROL_ALLOW_HEADERS: String = "Access-Control-Allow-Headers"
    /** HTTP 头名称常量："Access-Control-Allow-Methods"。 */
    public static const HEADER_ACCESS_CONTROL_ALLOW_METHODS: String = "Access-Control-Allow-Methods"
    /** HTTP 头名称常量："Access-Control-Allow-Origin"。 */
    public static const HEADER_ACCESS_CONTROL_ALLOW_ORIGIN: String = "Access-Control-Allow-Origin"
    /** HTTP 头名称常量："Access-Control-Expose-Headers"。 */
    public static const HEADER_ACCESS_CONTROL_EXPOSE_HEADERS: String = "Access-Control-Expose-Headers"
    /** HTTP 头名称常量："Access-Control-Max-Age"。 */
    public static const HEADER_ACCESS_CONTROL_MAX_AGE: String = "Access-Control-Max-Age"
    /** HTTP 头名称常量："Access-Control-Request-Headers"。 */
    public static const HEADER_ACCESS_CONTROL_REQUEST_HEADERS: String = "Access-Control-Request-Headers"
    /** HTTP 头名称常量："Access-Control-Request-Method"。 */
    public static const HEADER_ACCESS_CONTROL_REQUEST_METHOD: String = "Access-Control-Request-Method"
    /** HTTP 头名称常量："Alt-Svc"。 */
    public static const HEADER_ALT_SVC: String = "Alt-Svc"
    /** HTTP 头名称常量："Allow"。 */
    public static const HEADER_ALLOW: String = "Allow"
    /** HTTP 头名称常量："Age"。 */
    public static const HEADER_AGE: String = "Age"
    /** HTTP 头名称常量："Authorization"。 */
    public static const HEADER_AUTHORIZATION: String = "Authorization"

    /** HTTP 头名称常量："Cache-Control"。 */
    public static const HEADER_CACHE_CONTROL: String = "Cache-Control"
    /** HTTP 头名称常量："Content-DPR"。 */
    public static const HEADER_CONTENT_DPR: String = "Content-DPR"
    /** HTTP 头名称常量："Connection"。 */
    public static const HEADER_CONNECTION: String = "Connection"
    /** HTTP 头名称常量："Content-Disposition"。 */
    public static const HEADER_CONTENT_DISPOSITION: String = "Content-Disposition"
    /** HTTP 头名称常量："Content-Encoding"。 */
    public static const HEADER_CONTENT_ENCODING: String = "Content-Encoding"
    /** HTTP 头名称常量："Content-Language"。 */
    public static const HEADER_CONTENT_LANGUAGE: String = "Content-Language"
    /** HTTP 头名称常量："Content-Length"。 */
    public static const HEADER_CONTENT_LENGTH: String = "Content-Length"
    /** HTTP 头名称常量："Content-Location"。 */
    public static const HEADER_CONTENT_LOCATION: String = "Content-Location"
    /** HTTP 头名称常量："Content-Type"。 */
    public static const HEADER_CONTENT_TYPE: String = "Content-Type"
    /** HTTP 头名称常量："Content-Range"。 */
    public static const HEADER_CONTENT_RANGE: String = "Content-Range"
    /** HTTP 头名称常量："Cookie"。 */
    public static const HEADER_COOKIE: String = "Cookie"
    /** HTTP 头名称常量："Content-Security-Policy"。 */
    public static const HEADER_CONTENT_SECURITY_POLICY: String = "Content-Security-Policy"
    /** HTTP 头名称常量："Content-Security-Policy-Report-Only"。 */
    public static const HEADER_CONTENT_SECURITY_POLICY_REPORT_ONLY: String = "Content-Security-Policy-Report-Only"
    /** HTTP 头名称常量："Clear-Site-Data"。 */
    public static const HEADER_CLEAR_SITE_DATA: String = "Clear-Site-Data"
    /** HTTP 头名称常量："Cross-Origin-Resource-Policy"。 */
    public static const HEADER_CROSS_ORIGIN_RESOURCE_POLICY: String = "Cross-Origin-Resource-Policy"

    /** HTTP 头名称常量："DPR"。 */
    public static const HEADER_DPR: String = "DPR"
    /** HTTP 头名称常量："DNT"。 */
    public static const HEADER_DNT: String = "DNT"
    /** HTTP 头名称常量："Date"。 */
    public static const HEADER_DATE: String = "Date"

    /** HTTP 头名称常量："Expires"。 */
    public static const HEADER_EXPIRES: String = "Expires"
    /** HTTP 头名称常量："Early-Data"。 */
    public static const HEADER_EARLY_DATA: String = "Early-Data"
    /** HTTP 头名称常量："ETag"。 */
    public static const HEADER_ETAG: String = "ETag"
    /** HTTP 头名称常量："Expect-CT"。 */
    public static const HEADER_EXPECT_CT: String = "Expect-CT"
    /** HTTP 头名称常量："Expect"。 */
    public static const HEADER_EXPECT: String = "Expect"

    /** HTTP 头名称常量："From"。 */
    public static const HEADER_FROM: String = "From"
    /** HTTP 头名称常量："Forwarded"。 */
    public static const HEADER_FORWARDED: String = "Forwarded"

    /** HTTP 头名称常量："Keep-Alive"。 */
    public static const HEADER_KEEP_ALIVE: String = "Keep-Alive"
    /** HTTP 头名称常量："Origin"。 */
    public static const HEADER_ORIGIN: String = "Origin"
    /** HTTP 头名称常量："Host"。 */
    public static const HEADER_HOST: String = "Host"

    /** HTTP 头名称常量："If-Match"。 */
    public static const HEADER_IF_MATCH: String = "If-Match"
    /** HTTP 头名称常量："If-Modified-Since"。 */
    public static const HEADER_IF_MODIFIED_SINCE: String = "If-Modified-Since"
    /** HTTP 头名称常量："If-None-Match"。 */
    public static const HEADER_IF_NONE_MATCH: String = "If-None-Match"
    /** HTTP 头名称常量："If-Unmodified-Since"。 */
    public static const HEADER_IF_UNMODIFIED_SINCE: String = "If-Unmodified-Since"
    /** HTTP 头名称常量："If-Range"。 */
    public static const HEADER_IF_RANGE: String = "If-Range"
    /** HTTP 头名称常量："Index"。 */
    public static const HEADER_INDEX: String = "Index"

    /** HTTP 头名称常量："Last-Modified"。 */
    public static const HEADER_LAST_MODIFIED: String = "Last-Modified"
    /** HTTP 头名称常量："Large-Allocation"。 */
    public static const HEADER_LARGE_ALLOCATION: String = "Large-Allocation"
    /** HTTP 头名称常量："Link"。 */
    public static const HEADER_LINK: String = "Link"
    /** HTTP 头名称常量："Last-Event-ID"。 */
    public static const HEADER_LAST_EVENT_ID: String = "Last-Event-ID"
    /** HTTP 头名称常量："Location"。 */
    public static const HEADER_LOCATION: String = "Location"

    /** HTTP 头名称常量："Referer"。 */
    public static const HEADER_REFERER: String = "Referer"
    /** HTTP 头名称常量："Referrer-Policy"。 */
    public static const HEADER_REFERRER_POLICY: String = "Referrer-Policy"
    /** HTTP 头名称常量："Pragma"。 */
    public static const HEADER_PRAGMA: String = "Pragma"
    /** HTTP 头名称常量："Proxy-Authenticate"。 */
    public static const HEADER_PROXY_AUTHENTICATE: String = "Proxy-Authenticate"
    /** HTTP 头名称常量："Proxy-Authorization"。 */
    public static const HEADER_PROXY_AUTHORIZATION: String = "Proxy-Authorization"
    /** HTTP 头名称常量："Ping-From"。 */
    public static const HEADER_PING_FROM: String = "Ping-From"
    /** HTTP 头名称常量："Ping-To"。 */
    public static const HEADER_PING_TO: String = "Ping-To"
    /** HTTP 头名称常量："Push-Policy"。 */
    public static const HEADER_PUSH_POLICY: String = "Push-Policy"
    /** HTTP 头名称常量："Permissions-Policy"。 */
    public static const HEADER_PERMISSIONS_POLICY: String = "Permissions-Policy"
    /** HTTP 头名称常量："Public-Key-Pins"。 */
    public static const HEADER_PUBLIC_KEY_PINS: String = "Public-Key-Pins"
    /** HTTP 头名称常量："Public-Key-Pins-Report-Only"。 */
    public static const HEADER_PUBLIC_KEY_PINS_REPORT_ONLY: String = "Public-Key-Pins-Report-Only"
    /** HTTP 头名称常量："Report-To"。 */
    public static const HEADER_REPORT_TO: String = "Report-To"
    /** HTTP 头名称常量："Retry-After"。 */
    public static const HEADER_RETRY_AFTER: String = "Retry-After"
    /** HTTP 头名称常量："Range"。 */
    public static const HEADER_RANGE: String = "Range"

    /** HTTP 头名称常量："User-Agent"。 */
    public static const HEADER_USER_AGENT: String = "User-Agent"
    /** HTTP 头名称常量："Upgrade"。 */
    public static const HEADER_UPGRADE: String = "Upgrade"
    /** HTTP 头名称常量："Upgrade-Insecure-Requests"。 */
    public static const HEADER_UPGRADE_INSECURE_REQUESTS: String = "Upgrade-Insecure-Requests"
    /** HTTP 头名称常量："Viewport-Width"。 */
    public static const HEADER_VIEWPORT_WIDTH: String = "Viewport-Width"
    /** HTTP 头名称常量："Via"。 */
    public static const HEADER_VIA: String = "Via"
    /** HTTP 头名称常量："Vary"。 */
    public static const HEADER_VARY: String = "Vary"
    /** HTTP 头名称常量："WWW-Authenticate"。 */
    public static const HEADER_WWW_AUTHENTICATE: String = "WWW-Authenticate"
    /** HTTP 头名称常量："Warning"。 */
    public static const HEADER_WARNING: String = "Warning"
    /** HTTP 头名称常量："Width"。 */
    public static const HEADER_WIDTH: String = "Width"

    /** HTTP 头名称常量："NEL"。 */
    public static const HEADER_NEL: String = "NEL"
    /** HTTP 头名称常量："Max-Forwards"。 */
    public static const HEADER_MAX_FORWARDS: String = "Max-Forwards"

    /** HTTP 头名称常量："TE"。 */
    public static const HEADER_TE: String = "TE"
    /** HTTP 头名称常量："Tk"。 */
    public static const HEADER_TK: String = "Tk"
    /** HTTP 头名称常量："Trailer"。 */
    public static const HEADER_TRAILER: String = "Trailer"
    /** HTTP 头名称常量："Transfer-Encoding"。 */
    public static const HEADER_TRANSFER_ENCODING: String = "Transfer-Encoding"
    /** HTTP 头名称常量："Timing-Allow-Origin"。 */
    public static const HEADER_TIMING_ALLOW_ORIGIN: String = "Timing-Allow-Origin"

    /** HTTP 头名称常量："Sec-WebSocket-Accept"。 */
    public static const HEADER_SEC_WEBSOCKET_ACCEPT: String = "Sec-WebSocket-Accept"
    /** HTTP 头名称常量："Sec-WebSocket-Extensions"。 */
    public static const HEADER_SEC_WEBSOCKET_EXTENSIONS: String = "Sec-WebSocket-Extensions"
    /** HTTP 头名称常量："Sec-WebSocket-Key"。 */
    public static const HEADER_SEC_WEBSOCKET_KEY: String = "Sec-WebSocket-Key"
    /** HTTP 头名称常量："Sec-WebSocket-Protocol"。 */
    public static const HEADER_SEC_WEBSOCKET_PROTOCOL: String = "Sec-WebSocket-Protocol"
    /** HTTP 头名称常量："Sec-WebSocket-Version"。 */
    public static const HEADER_SEC_WEBSOCKET_VERSION: String = "Sec-WebSocket-Version"
    /** HTTP 头名称常量："Strict-Transport-Security"。 */
    public static const HEADER_STRICT_TRANSPORT_SECURITY: String = "Strict-Transport-Security"
    /** HTTP 头名称常量："Server"。 */
    public static const HEADER_SERVER: String = "Server"
    /** HTTP 头名称常量："Save-Data"。 */
    public static const HEADER_SAVE_DATA: String = "Save-Data"
    /** HTTP 头名称常量："Server-Timing"。 */
    public static const HEADER_SERVER_TIMING: String = "Server-Timing"
    /** HTTP 头名称常量："Signature"。 */
    public static const HEADER_SIGNATURE: String = "Signature"
    /** HTTP 头名称常量："Signed-Headers"。 */
    public static const HEADER_SIGNED_HEADERS: String = "Signed-Headers"
    /** HTTP 头名称常量："SourceMap"。 */
    public static const HEADER_SOURCE_MAP: String = "SourceMap"
    /** HTTP 头名称常量："Set-Cookie"。 */
    public static const HEADER_SET_COOKIE: String = "Set-Cookie"

    /** HTTP 头名称常量："X-Content-Type-Options"。 */
    public static const HEADER_X_CONTENT_TYPE_OPTIONS: String = "X-Content-Type-Options"
    /** HTTP 头名称常量："X-Download-Options"。 */
    public static const HEADER_X_DOWNLOAD_OPTIONS: String = "X-Download-Options"
    /** HTTP 头名称常量："X-Frame-Options"。 */
    public static const HEADER_X_FRAME_OPTIONS: String = "X-Frame-Options"
    /** HTTP 头名称常量："X-Powered-By"。 */
    public static const HEADER_X_POWERED_BY: String = "X-Powered-By"
    /** HTTP 头名称常量："X-XSS-Protection"。 */
    public static const HEADER_X_XSS_PROTECTION: String = "X-XSS-Protection"
    /** HTTP 头名称常量："X-Forwarded-For"。 */
    public static const HEADER_X_FORWARDED_FOR: String = "X-Forwarded-For"
    /** HTTP 头名称常量："X-Forwarded-Host"。 */
    public static const HEADER_X_FORWARDED_HOST: String = "X-Forwarded-Host"
    /** HTTP 头名称常量："X-Forwarded-Proto"。 */
    public static const HEADER_X_FORWARDED_PROTO: String = "X-Forwarded-Proto"
    /** HTTP 头名称常量："X-Forwarded-Protocol"。 */
    public static const HEADER_X_FORWARDED_PROTOCOL: String = "X-Forwarded-Protocol"
    /** HTTP 头名称常量："X-Forwarded-Ssl"。 */
    public static const HEADER_X_FORWARDED_SSL: String = "X-Forwarded-Ssl"
    /** HTTP 头名称常量："X-Url-Scheme"。 */
    public static const HEADER_X_URL_SCHEME: String = "X-Url-Scheme"
    /** HTTP 头名称常量："X-DNS-Prefetch-Control"。 */
    public static const HEADER_X_DNS_PREFETCH_CONTROL: String = "X-DNS-Prefetch-Control"
    /** HTTP 头名称常量："X-Pingback"。 */
    public static const HEADER_X_PINGBACK: String = "X-Pingback"
    /** HTTP 头名称常量："X-Request-ID"。 */
    public static const HEADER_X_REQUEST_ID: String = "X-Request-ID"
    /** HTTP 头名称常量："X-Requested-With"。 */
    public static const HEADER_X_REQUESTED_WITH: String = "X-Requested-With"
    /** HTTP 头名称常量："X-Robots-Tag"。 */
    public static const HEADER_X_ROBOTS_TAG: String = "X-Robots-Tag"
    /** HTTP 头名称常量："X-UA-Compatible"。 */
    public static const HEADER_X_UA_COMPATIBLE: String = "X-UA-Compatible"
    /** HTTP 头名称常量："X-Permitted-Cross-Domain-Policies"。 */
    public static const HEADER_X_PERMITTED_CROSS_DOMAIN_POLICIES: String = "X-Permitted-Cross-Domain-Policies"
}
