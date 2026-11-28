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

import std.unittest.testmacro.*
import stdx.net.http.*
import stdx.encoding.url.URL


/**
 * onOpen 抛异常的处理器，用于验证异常时仍会关闭连接
 */
class WsThrowOnOpenHandler <: JoyWebSocketHandler {
    var errorCalled = false
    var closeCount = 0

    public func onOpen(session: JoyWebSocketSession): Unit {
        throw Exception("open failed")
    }

    public func onMessage(session: JoyWebSocketSession, message: JoyWebSocketMessage): Unit {
    }

    public func onClose(session: JoyWebSocketSession, closeStatus: UInt16): Unit {
        closeCount += 1
    }

    public func onError(session: JoyWebSocketSession, ex: Exception): Unit {
        errorCalled = true
    }
}

/**
 * 记录回调次数的处理器，用于验证帧与关闭状态处理
 */
class WsTrackHandler <: JoyWebSocketHandler {
    var errorCalled = false
    var messageCount = 0
    var closeCount = 0
    var lastCloseStatus: UInt16 = 0
    // 每次 reset 递增，用于忽略上一条连接迟到的回调
    private var generation = 0

    public func reset(): Unit {
        generation += 1
        errorCalled = false
        messageCount = 0
        closeCount = 0
        lastCloseStatus = 0
    }

    // 判断回调是否来自当前测试的连接
    private func isCurrent(session: JoyWebSocketSession): Bool {
        (session.get<String>("cjoy.test.generation") ?? "") == "${generation}"
    }

    public func onOpen(session: JoyWebSocketSession): Unit {
        session.set("cjoy.test.generation", "${generation}")
    }

    public func onMessage(session: JoyWebSocketSession, message: JoyWebSocketMessage): Unit {
        if (!isCurrent(session)) {
            return
        }
        messageCount += 1
    }

    public func onClose(session: JoyWebSocketSession, closeStatus: UInt16): Unit {
        if (!isCurrent(session)) {
            return
        }
        closeCount += 1
        lastCloseStatus = closeStatus
    }

    public func onError(session: JoyWebSocketSession, ex: Exception): Unit {
        if (!isCurrent(session)) {
            return
        }
        errorCalled = true
    }
}

@Test
public class WebSocketRegressionTestCaseSuit {
    var _instance: ?Joy = None
    let _client = ClientBuilder().build()
    let _throwHandler = WsThrowOnOpenHandler()
    let _protoHandler = WsTrackHandler()
    let _abruptHandler = WsTrackHandler()

    @BeforeAll
    func setup() {
        spawn {
            let joy = Joy.default()
            let router = joy.router
            router.websocket("/fix/throw_open", _throwHandler)
            router.websocket("/fix/protocol", _protoHandler)
            router.websocket("/fix/abrupt", _abruptHandler)
            _instance = joy
            joy.run("127.0.0.1", 31891)
        }
        sleep(Duration.second)
    }

    @AfterAll
    func tearDown() {
        _client.close()
        _instance?.shutdown()
    }

    /**
     * 连接指定路径的 WebSocket
     */
    private func connect(path: String): WebSocket {
        let url = URL.parse("ws://127.0.0.1:31891${path}")
        let (websocket, _) = WebSocket.upgradeFromClient(_client, url)
        websocket
    }

    /**
     * 测试 onOpen 抛异常时调用 onError 并关闭连接
     */
    @TestCase
    public func testOnOpenThrowClosesConnection() {
        let ws = connect("/fix/throw_open")
        sleep(Duration.millisecond * 300)
        @Assert(_throwHandler.errorCalled)
        @Assert(_throwHandler.closeCount > 0)
        ws.closeConn()
    }

    /**
     * 测试正常的多帧消息仍然可以正确合并（不会因为分片状态跟踪而误报协议错误）
     */
    @TestCase
    public func testFragmentedMessageStillAssembles() {
        _protoHandler.reset()
        let ws = connect("/fix/protocol")
        sleep(Duration.millisecond * 200)
        let msg = ("hello" * 20).toArray()
        ws.write(TextWebFrame, msg, frameSize: 10)
        sleep(Duration.millisecond * 300)
        @Assert(!_protoHandler.errorCalled)
        @Assert(_protoHandler.messageCount, 1)
        ws.closeConn()
    }

    /**
     * 测试无效关闭状态码触发 onError 且不触发 onClose
     */
    @TestCase
    public func testInvalidCloseCodeTriggersError() {
        _protoHandler.reset()
        let ws = connect("/fix/protocol")
        sleep(Duration.millisecond * 200)
        // 1004 为保留状态码，标准库允许发送，服务端应判为协议错误
        ws.writeCloseFrame(status: 1004)
        sleep(Duration.millisecond * 300)
        @Assert(_protoHandler.errorCalled)
        @Assert(_protoHandler.closeCount, 0)
        ws.closeConn()
    }

    /**
     * 测试异常断连时 onClose 恰好被调用一次，状态为 1006
     */
    @TestCase
    public func testAbruptDisconnectCallsOnCloseOnce() {
        _abruptHandler.reset()
        let ws = connect("/fix/abrupt")
        sleep(Duration.millisecond * 200)
        ws.closeConn()
        sleep(Duration.millisecond * 300)
        @Assert(_abruptHandler.closeCount, 1)
        @Assert(_abruptHandler.lastCloseStatus, JoyWebSocketCloseStatus.ABNORMAL)
    }
}
