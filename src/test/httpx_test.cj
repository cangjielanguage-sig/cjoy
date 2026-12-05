/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.test

import std.collection.*
import stdx.net.http.*
import stdx.encoding.url.*
import cjoy.*
import cjoy.macros.*
import cjoy.json.*
import cjoy.middleware.{BasicAuth, TokenAuth}
import cjoy.context.*
import cjoy.httpx.*
import cjoy.multipart.*

@Json
class TestJsonData {
    public var a: String = ""
    public var b: String = ""
}

@Handler[path = "/httpx_handler", methods = "GET,POST,PUT,DELETE,PATCH"]
private func handler(ctx: JoyContext): Unit {
    var content = "httpx_handler"
    content += ctx.getQuery("q1", "")
    content += ctx.getHeader("h1") ?? ""
    content += ctx.getPostForm("p1", "")
    if (let Some(u) <- ctx.readJson<TestJsonData>()) {
        content += u.a
        content += u.b
    }
    ctx.string(content)
}

@Get[path = "/sse"]
private func sseHandler(ctx: JoyContext): Unit {
    let emitter = ctx.eventEmitter()
    for (num in 1..=10) {
        emitter.sendEvent(JoySseBuilder().data("${num}"))
    }
}

@Handler[path = "/method_echo", methods = "GET,POST,PUT,DELETE,PATCH"]
private func methodEcho(ctx: JoyContext): Unit {
    ctx.string(ctx.method)
}

@Get[path = "/basic_auth"]
private func basicAuth(ctx: JoyContext): Unit {
    ctx.string("basic_auth")
}

@Get[path = "/token_auth"]
private func tokenAuth(ctx: JoyContext): Unit {
    ctx.string("token_auth")
}

@Post[path = "/multpart"]
private func multpart(ctx: JoyContext): Unit {
    var content = ""
    try (form = JoyMultiPartForm.create(ctx, JoyMultiPartConfig())) {
        form.parse()
        let a: ?String = form.getPart("f1")?.text ?? ""
        content += (a ?? "")
        let b: ?String = form.getPart("f2")?.fileName ?? ""
        content += (b ?? "")
    }
    ctx.string(content)
}

@Test
public class JoyHttpClientServiceTestCaseSuit {
    var _instance: ?Joy = None
    let _ctx = MapContext()
    let _client = JoyHttpClientService("http://127.0.0.1:18881/")

    @BeforeAll
    func setup() {
        let basicAuth = BasicAuth("test", HashMap<String, String>([("demo", "demo-password")]))
        let tokenAuth = TokenAuth("abcd")
        spawn {
            let joy = Joy.default()
            let router = joy.router
            router.group("/basic_auth").use(basicAuth)
            router.group("/token_auth").use(tokenAuth)
            _instance = joy
            JoyHandlers.registerTo(joy)
            joy.run("127.0.0.1", 18881)
        }
        sleep(Duration.second)
    }

    @AfterAll
    func tearDown() {
        _client.destroy()
        _instance?.shutdown()
    }

    /**
     * 测试 HTTP GET 请求 - 验证简单的 GET 请求功能
     */
    @TestCase
    public func testGetOk() {
        try (rsp = _client.get(_ctx, "/httpx_handler")) {
            assertResponse(rsp)
        }
    }

    private func assertResponse(rsp: JoyHttpResponse): Unit {
        @Assert(rsp.status, 200)
        @Assert(rsp.text, "httpx_handler")
    }

    private func assertResponse(rsp: JoyHttpResponse, exp: String): Unit {
        @Assert(rsp.status, 200)
        @Assert(rsp.text, exp)
    }

    /**
     * 测试 HTTP POST 请求 - 验证简单的 POST 请求功能
     */
    @TestCase
    public func testPostOk() {
        try (rsp = _client.post(_ctx, "/httpx_handler", Option<Any>.None)) {
            assertResponse(rsp)
        }
    }

    /**
     * 测试 HTTP PUT 请求 - 验证简单的 PUT 请求功能
     */
    @TestCase
    public func testPutOk() {
        try (rsp = _client.put(_ctx, "/httpx_handler", Option<Any>.None)) {
            assertResponse(rsp)
        }
    }

    /**
     * 测试 HTTP PATCH 请求 - 验证简单的 PATCH 请求功能
     */
    @TestCase
    public func testPatchOk() {
        try (rsp = _client.patch(_ctx, "/httpx_handler", Option<Any>.None)) {
            assertResponse(rsp)
        }
    }

    /**
     * 测试 HTTP DELETE 请求 - 验证简单的 DELETE 请求功能
     */
    @TestCase
    public func testDeleteOk() {
        try (rsp = _client.delete(_ctx, "/httpx_handler")) {
            assertResponse(rsp)
        }
    }

    /**
     * 测试 POST 请求发送 JSON 数据 - 验证使用 json() 方法发送 JSON 数据
     */
    @TestCase
    public func testPostWithJson() {
        try (rsp = _client.send(_ctx, JoyHttpRequest.of("/httpx_handler").post().json(TestJsonData(a: "a", b: "b")))) {
            assertResponse(rsp, "httpx_handlerab")
        }
    }

    /**
     * 测试 POST 请求发送 JSON 数据2 - 验证直接传递对象作为请求体
     */
    @TestCase
    public func testPostWithJson2() {
        try (rsp = _client.send(_ctx, JoyHttpRequest.of("/httpx_handler").post().body(TestJsonData(a: "a", b: "b")))) {
            assertResponse(rsp, "httpx_handlerab")
        }
    }

    /**
     * 测试 POST 请求发送 JSON 数据3 - 验证使用 JsonRequest 包装对象
     */
    @TestCase
    public func testPostWithJson3() {
        try (rsp = _client.send(_ctx,
            JoyHttpRequest.of("/httpx_handler").post().body(JsonRequest(TestJsonData(a: "a", b: "b"))))) {
            assertResponse(rsp, "httpx_handlerab")
        }
    }

    /**
     * 测试 POST 请求发送 JSON 数据4 - 验证发送 JSON 字符串作为请求体
     */
    @TestCase
    public func testPostWithJson4() {
        try (rsp = _client.send(_ctx,
            JoyHttpRequest.of("/httpx_handler").post().body(JsonRequest(JsonTool.toJson(TestJsonData(a: "a", b: "b")))))) {
            assertResponse(rsp, "httpx_handlerab")
        }
    }

    /**
     * 测试 POST 请求发送多部分表单数据 - 验证发送包含字段和文件的多部分表单数据
     */
    @TestCase
    public func testPostMultiPart() {
        try (rsp = _client.send(
            _ctx,
            JoyHttpRequest.of("/multpart").multiPart(
                {
                    writer: JoyMultiPartWriter =>
                        writer.writeField("f1", "text")
                        writer.writeFile("f2", 'file.txt', "file contents".toArray())
                }
            ))) {
            assertResponse(rsp, "textfile.txt")
        }
    }

    /**
     * 测试 GET 请求带查询参数 - 验证发送查询参数的 GET 请求
     */
    @TestCase
    public func testGetWithQuery() {
        try (rsp = _client.get(_ctx, "/httpx_handler", HashMap<String, ToString>([("q1", "v1")]))) {
            assertResponse(rsp, "httpx_handlerv1")
        }
    }

    /**
     * 测试 GET 请求带自定义头部 - 验证发送自定义头部的 GET 请求
     */
    @TestCase
    public func testGetWithHeader() {
        let h = HttpHeaders()
        h.add("h1", "v1")
        try (rsp = _client.get(_ctx, "/httpx_handler", h)) {
            assertResponse(rsp, "httpx_handlerv1")
        }
    }

    /**
     * 测试 POST 请求发送表单数据 - 验证发送表单数据的 POST 请求
     */
    @TestCase
    public func testPostForm() {
        let f = Form()
        f.add("p1", "v1")
        try (rsp = _client.postform(_ctx, "/httpx_handler", f)) {
            assertResponse(rsp, "httpx_handlerv1")
        }
    }

    /**
     * 测试 POST 请求发送表单数据2 - 验证使用 postform 方法发送表单数据
     */
    @TestCase
    public func testPostForm2() {
        try (rsp = _client.send(_ctx, JoyHttpRequest.of("/httpx_handler").postform("p1", "v1"))) {
            assertResponse(rsp, "httpx_handlerv1")
        }
    }

    /**
     * 测试表单请求不会把原始 HTTP 方法覆盖为 POST
     */
    @TestCase
    public func testFormPreservesHttpMethod() {
        try (rsp = _client.send(_ctx,
            JoyHttpRequest.of("/method_echo").method("PATCH").postform("p1", "v1"))) {
            @Assert(rsp.status, 200)
            @Assert(rsp.text, "PATCH")
        }
    }

    /**
     * 测试 SSE 事件流 - 验证服务器发送事件的流式响应
     */
    @TestCase
    public func testGetStream() {
        try (rsp = _client.get(_ctx, "/sse")) {
            var num = 0
            for (evt in rsp.eventStream) {
                println(evt.data)
                num++
            }
            @Assert(num, 10)
        }
    }

    /**
     * 测试基本认证 - 验证使用 BasicAuthClient 进行身份验证
     */
    @TestCase
    public func testBasicAuth() {
        let c = BasicAuthClient(_client, username: "demo", password: "demo-password")
        let tc = RetryClient(c)
        try (rsp = tc.get(_ctx, "/basic_auth")) {
            assertResponse(rsp, "basic_auth")
        }
    }

    /**
     * 测试令牌认证 - 验证使用 TokenAuthClient 进行身份验证
     */
    @TestCase
    public func testTokenAuth() {
        let c = TokenAuthClient(_client, token: "abcd")
        try (rsp = c.get(_ctx, "/token_auth")) {
            assertResponse(rsp, "token_auth")
        }
    }
}
