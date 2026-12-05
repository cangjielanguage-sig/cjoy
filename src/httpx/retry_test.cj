/*
 * Copyright (c) 2026 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 *
 */

package cjoy.httpx

import std.collection.ArrayList
import std.io.{ByteBuffer, SeekPosition}
import std.unittest.testmacro.*
import stdx.net.http.{HttpResponseBuilder, HttpStatusCode}
import cjoy.context.{Context, MapContext}


/**
 * 按预设状态码依次响应的模拟客户端，记录每次调用与产生的响应对象
 */
class MockRetryHttpClient <: JoyHttpClient {
    let _statuses: Array<UInt16>
    var callCount: Int = 0
    let responses = ArrayList<JoyHttpResponse>()

    init(statuses: Array<UInt16>) {
        _statuses = statuses
    }

    public func send(ctx: Context, request: JoyHttpRequest): JoyHttpResponse {
        let status = if (callCount < _statuses.size) {
            _statuses[callCount]
        } else {
            _statuses[_statuses.size - 1]
        }
        callCount++
        let rsp = JoyHttpResponse(HttpResponseBuilder().status(status).body("body-${status}").build())
        responses.add(rsp)
        rsp
    }
}

/**
 * RetryClient 相关修复的验证测试
 */
@Test
public class RetryClientRegressionTestCaseSuit {
    /**
     * 修复 7：503 属于可重试状态；被丢弃的响应必须先排空释放连接
     */
    @TestCase
    public func testTransientServiceUnavailableIsRetriedAndDrained() {
        let mock = MockRetryHttpClient([HttpStatusCode.STATUS_SERVICE_UNAVAILABLE, HttpStatusCode.STATUS_OK])
        let client = RetryClient(mock, maxRetries: 3)
        let rsp = client.send(MapContext(), JoyHttpRequest.of("/retry"))

        @Assert(rsp.status, HttpStatusCode.STATUS_OK)
        @Assert(mock.callCount, 2)
        @Assert(mock.responses.size, 2)
        // 第一次的 503 响应已被 close（排空），最终成功响应保持打开
        @Assert(mock.responses[0].isClosed(), true)
        @Assert(mock.responses[1].isClosed(), false)
    }

    /**
     * 修复 7：流式请求体不可重放，遇到可重试响应时直接返回而不重试
     */
    @TestCase
    public func testStreamingBodyIsNotRetried() {
        let mock = MockRetryHttpClient([HttpStatusCode.STATUS_SERVICE_UNAVAILABLE, HttpStatusCode.STATUS_OK])
        let client = RetryClient(mock, maxRetries: 3)
        let body = ByteBuffer()
        body.write("hello".toArray())
        body.seek(SeekPosition.Begin(0))
        let request = JoyHttpRequest.of("/retry").post().body(body)
        let rsp = client.send(MapContext(), request)

        @Assert(rsp.status, HttpStatusCode.STATUS_SERVICE_UNAVAILABLE)
        @Assert(mock.callCount, 1)
    }

    /**
     * 修复 7：所有尝试都失败时抛出文档约定的异常，且尝试次数等于 maxRetries
     */
    @TestCase
    public func testFinalFailureThrowsDocumentedException() {
        let mock = MockRetryHttpClient([
            HttpStatusCode.STATUS_BAD_GATEWAY,
            HttpStatusCode.STATUS_SERVICE_UNAVAILABLE,
            HttpStatusCode.STATUS_GATEWAY_TIMEOUT
        ])
        let client = RetryClient(mock, maxRetries: 3)
        var threw = false
        try {
            client.send(MapContext(), JoyHttpRequest.of("/retry"))
        } catch (e: Exception) {
            threw = true
            @Assert(e.message.contains("reach max retries"), true)
        }
        @Assert(threw, true)
        @Assert(mock.callCount, 3)
    }
}
