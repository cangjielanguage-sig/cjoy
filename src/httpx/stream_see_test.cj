/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.httpx

import std.io.InputStream
import stdx.net.http.*
import cjoy.framework.chunked.JoySseBuilder

/** 用于捕获客户端构建器参数的辅助类 */
class VerifyCapture {
    var url: String = ""
    var verify: ?Bool = None
}

@Test
public class JoySSEventStreamCaseSuit {
    /**
     * 测试 SSE 事件流 - 验证单个事件单个字段的解析
     */
    @TestCase
    public func testOneEventOneField() {
        let httpStream = JoyHttpStream()
        httpStream.put(JoySseBuilder().id("test_id").build().toArray())

        let sse = JoySSEventStream(httpStream)
        let data = sse.next().getOrThrow()
        @Assert(data.id, "test_id")

        httpStream.markEOF()
        @Assert(sse.next().isNone())
    }

    /**
     * 测试 SSE 事件流 - 验证两个事件单个字段的解析
     */
    @TestCase
    public func testTwoEventOneField() {
        let httpStream = JoyHttpStream()
        httpStream.put(JoySseBuilder().id("test_id_1").build())
        httpStream.put(JoySseBuilder().id("test_id_2").build())
        let sse = JoySSEventStream(httpStream)

        var data = sse.next().getOrThrow()
        @Assert(data.id, "test_id_1")

        data = sse.next().getOrThrow()
        @Assert(data.id, "test_id_2")

        httpStream.markEOF()
        @Assert(sse.next().isNone())
    }

    /**
     * 测试 SSE 事件流 - 验证单个事件所有字段的解析
     */
    @TestCase
    public func testOneEventAllField() {
        let httpStream = JoyHttpStream()
        httpStream.put(
            JoySseBuilder().id("test_id").data("data").event("event").comment("comment").retry(1).build().toArray())

        let sse = JoySSEventStream(httpStream)
        let data = sse.next().getOrThrow()
        @Assert(data.id, "test_id")
        @Assert(data.data, "data")
        @Assert(data.event, "event")
        @Assert(data.comment, "comment")
        @Assert(data.retry, 1)

        httpStream.markEOF()
        @Assert(sse.next().isNone())
    }
}


// ---- 回归测试（合并自专项验证用例） ----


/**
 * 关闭时可观测的响应体输入流，用于验证流关闭会释放底层响应
 */
class CloseTrackingStream <: InputStream & Resource {
    private var closed = false

    public func read(buffer: Array<Byte>): Int64 {
        // 模拟长连接：关闭前一直阻塞读取
        while (!closed) {
            sleep(Duration.millisecond)
        }
        return 0
    }

    public func isClosed(): Bool {
        closed
    }

    public func close(): Unit {
        closed = true
    }
}

/**
 * 读取时抛出异常的响应体，用于验证读取错误不会被当作正常结束
 */
class FailingBodyStream <: InputStream & Resource {
    public func read(_: Array<Byte>): Int64 {
        throw Exception("read failed")
    }

    public func isClosed(): Bool {
        false
    }

    public func close(): Unit {
    }
}

/**
 * 有限长度响应体，用于验证非流式响应关闭时会读取到末尾而不直接关闭连接
 */
class FiniteBodyStream <: InputStream & Resource {
    private let data: Array<Byte>
    private var pos = 0
    private var closedFlag = false

    init(text: String) {
        data = text.toArray()
    }

    public func read(buffer: Array<Byte>): Int64 {
        if (pos >= data.size) {
            return 0
        }
        let n = if (buffer.size <= data.size - pos) {
            buffer.size
        } else {
            data.size - pos
        }
        for (i in 0..n) {
            buffer[i] = data[pos + i]
        }
        pos += n
        n
    }

    public func isClosed(): Bool {
        closedFlag
    }

    public func close(): Unit {
        closedFlag = true
    }
}

@Test
public class HttpStreamRegressionTestCaseSuit {
    /**
     * 构造一个包含指定 SSE 文本并已结束的事件流
     */
    private func sseStream(text: String): JoySSEventStream {
        let httpStream = JoyHttpStream()
        httpStream.put(text.toArray())
        httpStream.markEOF()
        JoySSEventStream(httpStream)
    }

    /**
     * 测试多行 data 以换行符连接
     */
    @TestCase
    public func testMultiLineDataJoinedByNewline() {
        let sse = sseStream("data:line1\ndata:line2\n\n")
        let event = sse.next().getOrThrow()
        @Assert(event.data, "line1\nline2")
    }

    /**
     * 测试 data 前缀后无空格时值不被 trimStart 错误吞掉
     */
    @TestCase
    public func testDataPrefixWithoutSpace() {
        let sse = sseStream("data:datadog\n\n")
        let event = sse.next().getOrThrow()
        @Assert(event.data, "datadog")
    }

    /**
     * 测试仅移除冒号后一个协议空格，其余空白字符保留
     */
    @TestCase
    public func testPreserveWhitespaceExceptOneProtocolSpace() {
        let sse = sseStream("data:  hello  \n\n")
        let event = sse.next().getOrThrow()
        @Assert(event.data, " hello  ")
    }

    /**
     * 测试空 data 值被保留
     */
    @TestCase
    public func testEmptyDataValuePreserved() {
        let sse = sseStream("data:\n\n")
        let event = sse.next().getOrThrow()
        @Assert(event.data, "")
    }

    /**
     * 测试仅含注释的块不产生事件
     */
    @TestCase
    public func testCommentOnlyBlockNoEvent() {
        let sse = sseStream(": ping\n\n")
        @Assert(sse.next().isNone())
    }

    /**
     * 测试注释块被跳过，后续事件正常派发
     */
    @TestCase
    public func testCommentBlockSkippedBeforeEvent() {
        let sse = sseStream(": ping\n\ndata:real\n\n")
        let event = sse.next().getOrThrow()
        @Assert(event.data, "real")
        @Assert(sse.next().isNone())
    }

    /**
     * 测试流结束时派发未以空行结束的待处理事件
     */
    @TestCase
    public func testPendingEventAtEofDispatched() {
        let sse = sseStream("data:tail\n")
        let event = sse.next().getOrThrow()
        @Assert(event.data, "tail")
        @Assert(sse.next().isNone())
    }

    /**
     * 测试无法识别的字段行和裸行被忽略，不影响后续事件解析
     */
    @TestCase
    public func testUnknownLinesIgnored() {
        let sse = sseStream("event: ping\ncustom:value\nbare line\ndata:real\n\n")
        let event = sse.next().getOrThrow()
        @Assert(event.data, "real")
        @Assert(event.event, "ping")
        @Assert(sse.next().isNone())
    }

    /**
     * 测试带 charset 参数的事件流内容类型被正确识别（忽略大小写）
     */
    @TestCase
    public func testEventStreamContentTypeWithCharset() {
        let rsp = HttpResponseBuilder().status(200)
            .header("content-type", "text/event-stream; charset=utf-8")
            .body("data:hello\n\n").build()
        let wrapped = JoyHttpResponse(rsp)
        let event = wrapped.eventStream.next().getOrThrow()
        @Assert(event.data, "hello")
        wrapped.close()
    }

    /**
     * 测试关闭响应流会释放底层响应体与连接
     */
    @TestCase
    public func testStreamCloseReleasesResponse() {
        let tracking = CloseTrackingStream()
        let rsp = HttpResponseBuilder().status(200).body(tracking).build()
        let stream = rsp.stream
        @Assert(!tracking.isClosed())
        stream.close()
        @Assert(tracking.isClosed())
    }

    /**
     * 测试重复关闭流不会重复触发关闭回调
     */
    @TestCase
    public func testStreamCloseIsIdempotent() {
        let tracking = CloseTrackingStream()
        let rsp = HttpResponseBuilder().status(200).body(tracking).build()
        let stream = rsp.stream
        stream.close()
        stream.close()
        @Assert(tracking.isClosed())
    }

    /**
     * 测试非流式响应关闭时读取响应体到末尾而不直接关闭底层连接
     */
    @TestCase
    public func testNonStreamCloseDrainsBody() {
        let body = FiniteBodyStream("finite")
        let rsp = HttpResponseBuilder().status(200).body(body).build()
        let wrapped = JoyHttpResponse(rsp)
        wrapped.close()
        @Assert(wrapped.isClosed())
        // 非流式响应只排空响应体，不关闭底层 body（连接归还连接池）
        @Assert(!body.isClosed())
    }

    /**
     * 测试读取响应体出错时向调用方抛出异常，而不是静默截断当作正常结束
     */
    @TestCase
    public func testStreamReadErrorPropagates() {
        let rsp = HttpResponseBuilder().status(200).body(FailingBodyStream()).build()
        let stream = rsp.stream
        var threw = false
        try {
            let _ = stream.next()
        } catch (_: Exception) {
            threw = true
        }
        @Assert(threw)
    }

    /**
     * 测试 HTTPS 验证默认开启并正确传递给构建器
     */
    @TestCase
    public func testVerifyDefaultsToTrue() {
        let box = VerifyCapture()
        let builderFn: (String, Bool) -> ClientBuilder = { url, verify =>
            box.url = url
            box.verify = verify
            defaultNoVerifyHttpCert(url, verify)
        }
        let client = JoyHttpClientService("https://example.com/", budilerFn: builderFn)
        @Assert(box.verify.getOrThrow())
        @Assert(box.url, "https://example.com/")
        client.close()
    }

    /**
     * 测试显式传入 verify:false 仍然生效（保留跳过验证的入口）
     */
    @TestCase
    public func testVerifyExplicitFalsePropagates() {
        let box = VerifyCapture()
        let builderFn: (String, Bool) -> ClientBuilder = { url, verify =>
            box.verify = verify
            defaultNoVerifyHttpCert(url, verify)
        }
        let client = JoyHttpClientService("https://example.com/", verify: false, budilerFn: builderFn)
        @Assert(!box.verify.getOrThrow())
        client.close()
    }

    /**
     * 测试不受支持的令牌位置在构造时抛出异常
     */
    @TestCase
    public func testUnsupportedTokenPositionThrows() {
        let http = JoyHttpClientService("http://127.0.0.1:1/")
        var threw = false
        try {
            let _ = TokenAuthClient(http, token: "abc", position: "query:token")
        } catch (_: IllegalArgumentException) {
            threw = true
        }
        @Assert(threw)
        http.close()
    }

    /**
     * 测试格式错误的令牌位置在构造时抛出异常
     */
    @TestCase
    public func testMalformedTokenPositionThrows() {
        let http = JoyHttpClientService("http://127.0.0.1:1/")
        var threw = false
        try {
            let _ = TokenAuthClient(http, token: "abc", position: "token")
        } catch (_: IllegalArgumentException) {
            threw = true
        }
        @Assert(threw)
        http.close()
    }
}
