/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.oauth2

import std.collection.HashMap
import stdx.encoding.url.{URL, Form}
import cjoy.framework.JoyContext
import cjoy.json.*
import cjoy.log.macros.*

/**
 * 构造响应参数的 Form：写入 state 与 String/Int64 类型的响应数据。
 *
 * @param req 授权请求，提供 state
 * @param data 响应数据
 * @return 已完成百分号编码准备的 Form
 */
func buildResponseForm(req: AuthorizeRequest, data: HashMap<String, JsonSerializable>): Form {
    let q = Form()
    if (req.state != "") {
        q.add(OAuthConsts.PARAM_STATE, req.state)
    }
    for ((k, v) in data) {
        match (v) {
            case x: String => q.add(k, x)
            case x: Int64 => q.add(k, "${x}")
            case _ => ()
        }
    }
    q
}

/**
 * 返回 URL 中去掉 '#' 片段后的部分。
 *
 * @param url URL 字符串
 * @return 不含片段的 URL 前缀
 */
func urlWithoutFragment(url: String): String {
    match (url.indexOf(b'#')) {
        case Some(p) => url[..p]
        case None => url
    }
}

/**
 * 返回 URL 中从 '#' 开始的片段（含 '#'），没有片段时返回空串。
 *
 * @param url URL 字符串
 * @return URL 片段
 */
func urlFragment(url: String): String {
    match (url.indexOf(b'#')) {
        case Some(p) => url[p..]
        case None => ""
    }
}

/**
 * 合并原有查询串与新增的已编码响应参数。
 *
 * @param original 原有查询串（已编码）
 * @param added 新增响应参数（已编码）
 * @return 合并后的查询串
 */
func mergeEncodedQueries(original: String, added: String): String {
    if (original == "") {
        added
    } else {
        "${original}&${added}"
    }
}

/**
 * 将已编码的查询串附加到 URL，保留原有查询参数与片段。
 * URL.replace(query:) 会对传入值二次编码，故此处手工拼接。
 *
 * @param url 已清空查询串的 URL
 * @param encodedQuery 已编码的完整查询串
 * @return 带查询串与片段的完整 URL
 */
func appendEncodedQuery(url: String, encodedQuery: String): String {
    let base = urlWithoutFragment(url)
    let qm = match (base.indexOf(b'?')) {
        case Some(_) => ""
        case None => "?"
    }
    "${base}${qm}${encodedQuery}${urlFragment(url)}"
}

/**
 * 构建重定向地址：将 state 与响应数据编码到查询串或 URL 片段中。
 *
 * 本函数为纯函数，仅依赖传入的参数，便于单独复用与测试；
 * OAuth2Server.getRedirectURI 仅保留一层薄包装以兼容既有调用方式。
 *
 * @param req 授权请求，提供响应类型、重定向地址与 state
 * @param data 需要写入重定向地址的响应数据
 * @return 完整的重定向地址
 * @throws OAuthException 响应类型不支持时抛出
 */
func buildRedirectURI(req: AuthorizeRequest, data: HashMap<String, JsonSerializable>): String {
    var url = URL.parse(req.redirectURI)
    match (req.responseType) {
        case "code" =>
            // 保留注册 redirect_uri 中已有的查询参数，只追加 state 与响应数据。
            let queryStr = mergeEncodedQueries(
                url.queryForm.toEncodeString(), buildResponseForm(req, data).toEncodeString())
            // URL.replace(query:) 会对已编码串二次编码，故手工拼接，保留片段不变。
            let base = url.replace(query: "").toString()
            return appendEncodedQuery(base, queryStr)
        case "token" =>
            // 片段中的参数同样要通过 Form 编码，防止 state 中的 &/= 注入伪造的令牌参数。
            // Form.toEncodeString() 已完成百分号编码；URL.replace(fragment:) 会对 '%' 再次编码，
            // 造成双重编码（%26 -> %2526），因此这里直接拼接已经编码好的片段。
            let base = url.replace(query: "").toString()
            return "${urlWithoutFragment(base)}#${buildResponseForm(req, data).toEncodeString()}"
        case _ =>
            @JoyLogError("[OAuth2] unsupported_response_type, invalid response type ${req.responseType}")
            throw OAuthException(OAuthErrors.UNSUPPORTED_RESP_TYPE)
    }
    url.toString()
}

/**
 * 构造错误响应数据，并触发内部错误与响应错误钩子。
 *
 * 本函数为纯函数，钩子以参数形式传入，避免依赖服务器私有字段。
 *
 * @param ctx HTTP 上下文
 * @param ei 原始错误信息
 * @param internalErrorHandleFunc 内部错误处理函数
 * @param responseErrorHandleFunc 响应错误处理函数
 * @return 错误码、错误描述等组成的响应数据
 */
func buildErrorData(
    ctx: JoyContext,
    ei: ErrorInfo,
    internalErrorHandleFunc: InternalErrorHandleFunc,
    responseErrorHandleFunc: ResponseErrorHandleFunc
): HashMap<String, JsonSerializable> {
    var err = ei
    if (err.code == "") {
        internalErrorHandleFunc(ctx, err)
        err = OAuthErrors.SERVER_ERROR
    }

    let er = ErrorResponse(err)
    responseErrorHandleFunc(ctx, er)

    let data = HashMap<String, JsonSerializable>([
        (OAuthConsts.PARAM_ERROR, er.errorInfo.code),
        (OAuthConsts.PARAM_ERROR_DESCRIPTION, er.errorInfo.description)
    ])
    if (er.error != "") {
        data.add(OAuthConsts.PARAM_ERROR, er.error)
    }
    if (er.uri != "") {
        data.add(OAuthConsts.PARAM_ERROR_URI, er.uri)
    }
    for ((k, v) in er.header) {
        ctx.header(k, v)
    }
    ctx.status(err.statusCode)
    data
}

/**
 * 校验并读取授权请求中的 client_id。
 *
 * 本函数为纯函数，仅依赖 HTTP 上下文。
 *
 * @param ctx HTTP 上下文
 * @return 非空的客户端 ID
 * @throws OAuthException 缺少或为空时抛出
 */
func validateClientId(ctx: JoyContext): String {
    let clientId = ctx.getForm(OAuthConsts.PARAM_CLIENT_ID).getOrThrow {
        =>
            @JoyLogError("[OAuth2] invalid request, client_id is not existed")
            OAuthException(OAuthErrors.INVALID_REQ)
    }

    if (clientId == "") {
        @JoyLogError("[OAuth2] invalid request, clientId is empty")
        throw OAuthException(OAuthErrors.INVALID_REQ)
    }
    clientId
}
