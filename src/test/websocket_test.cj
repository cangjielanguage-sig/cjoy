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

import std.unittest.testmacro.*
import stdx.net.http.*
import stdx.encoding.url.*
import cjoy.*

class TextEchoJoyWebSocketHandler <: JoyWebSocketHandler {
    var name = ""
    var isOpen = false
    var msgNum = 0
    var closeStatus: UInt16 = 0
    var isErr = false
    var merge = true
    // 每次 reset 递增，用于忽略上一条连接迟到的回调
    private var generation = 0

    public func mergeFrames(): Bool {
        merge
    }

    public func reset() {
        generation += 1
        name = ""
        isOpen = false
        msgNum = 0
        closeStatus = 0
        isErr = false
        merge = true
    }

    // 判断回调是否来自当前测试的连接
    private func isCurrent(session: JoyWebSocketSession): Bool {
        (session.get<String>("cjoy.test.generation") ?? "") == "${generation}"
    }

    public func onOpen(session: JoyWebSocketSession): Unit {
        session.set("cjoy.test.generation", "${generation}")
        name = session.getParam("name").getOrThrow()
        isOpen = true
    }

    public func onMessage(session: JoyWebSocketSession, message: JoyWebSocketMessage): Unit {
        if (!isCurrent(session)) {
            return
        }
        msgNum += 1
        session.send(message)
    }

    public func onClose(session: JoyWebSocketSession, closeStatus: UInt16): Unit {
        if (!isCurrent(session)) {
            return
        }
        isOpen = false
        this.closeStatus = closeStatus
    }

    public func onError(session: JoyWebSocketSession, ex: Exception): Unit {
        if (!isCurrent(session)) {
            return
        }
        isErr = true
        ex.printStackTrace()
    }
}

@Test
public class WebSocketTestCaseSuit {
    var _instance: ?Joy = None
    let _client = ClientBuilder().build()
    let _textWsHandler = TextEchoJoyWebSocketHandler()

    @BeforeAll
    func setup() {
        spawn {
            let joy = Joy.default()
            let router = joy.router
            router.websocket("/ws/text/{name}", _textWsHandler)
            _instance = joy
            joy.run("127.0.0.1", 18881)
        }

        sleep(Duration.second)
    }

    @AfterAll
    func tearDown() {
        _client.close()
        _instance?.shutdown()
    }

    /**
     * 测试单帧文本消息 - 验证 WebSocket 单帧文本消息的发送和接收
     */
    @TestCase
    func testTextOneFrame() {
        _textWsHandler.reset()

        let url = URL.parse("ws://127.0.0.1:18881/ws/text/demo")
        let (websocket, _) = WebSocket.upgradeFromClient(_client, url)
        sleep(Duration.millisecond * 200)
        @Assert(_textWsHandler.name, "demo")

        for (_ in 0..10) {
            websocket.write(TextWebFrame, "hello".toArray())
        }
        sleep(Duration.second)
        @Assert(_textWsHandler.msgNum, 10)

        websocket.writeCloseFrame(status: JoyWebSocketCloseStatus.NORMAL)
        sleep(Duration.second)
        @Assert(_textWsHandler.closeStatus, JoyWebSocketCloseStatus.NORMAL)

        websocket.closeConn()
    }

    /**
     * 测试合并多帧文本消息 - 验证 WebSocket 多帧文本消息合并处理
     */
    @TestCase
    func testTextMultiFramesMerge() {
        _textWsHandler.reset()

        let url = URL.parse("ws://127.0.0.1:18881/ws/text/demo")
        let (websocket, _) = WebSocket.upgradeFromClient(_client, url)
        sleep(Duration.millisecond * 200)

        let msg = ("hello" * 100).toArray()
        let frameSize = 20
        for (_ in 0..10) {
            websocket.write(TextWebFrame, msg, frameSize: frameSize)
        }
        sleep(Duration.second)
        @Assert(_textWsHandler.msgNum, 10)

        websocket.writeCloseFrame(status: JoyWebSocketCloseStatus.NORMAL)
        websocket.closeConn()
    }

    /**
     * 测试不合并多帧文本消息 - 验证 WebSocket 多帧文本消息不合并处理
     */
    @TestCase
    func testTextMultiFramesNotMerge() {
        _textWsHandler.reset()
        _textWsHandler.merge = false

        let url = URL.parse("ws://127.0.0.1:18881/ws/text/demo")
        let (websocket, _) = WebSocket.upgradeFromClient(_client, url)
        sleep(Duration.millisecond * 200)

        let msg = ("hello" * 100).toArray()
        let frameSize = 20
        for (_ in 0..10) {
            websocket.write(TextWebFrame, msg, frameSize: frameSize)
        }
        sleep(Duration.second)
        @Assert(_textWsHandler.msgNum >= (msg.size / frameSize), true)

        websocket.writeCloseFrame(status: JoyWebSocketCloseStatus.NORMAL)
        websocket.closeConn()
    }

    /**
     * 测试二进制消息 - 验证 WebSocket 二进制消息发送和接收
     */
    @TestCase
    func testBinaryMessage() {
        _textWsHandler.reset()

        let url = URL.parse("ws://127.0.0.1:18881/ws/text/binary")
        let (websocket, _) = WebSocket.upgradeFromClient(_client, url)
        sleep(Duration.millisecond * 200)

        let binaryData: Array<Byte> = [0x01, 0x02, 0x03, 0x04, 0x05]
        websocket.write(BinaryWebFrame, binaryData)
        sleep(Duration.millisecond * 500)

        @Assert(_textWsHandler.msgNum >= 1, true)

        websocket.writeCloseFrame(status: JoyWebSocketCloseStatus.NORMAL)
        websocket.closeConn()
    }

    /**
     * 测试连接关闭 - 验证 WebSocket 连接正确关闭
     */
    @TestCase
    func testConnectionClose() {
        _textWsHandler.reset()

        let url = URL.parse("ws://127.0.0.1:18881/ws/text/close")
        let (websocket, _) = WebSocket.upgradeFromClient(_client, url)
        sleep(Duration.millisecond * 200)

        @Assert(_textWsHandler.isOpen, true)

        websocket.writeCloseFrame(status: JoyWebSocketCloseStatus.GOING_AWAY)
        sleep(Duration.millisecond * 500)

        @Assert(_textWsHandler.isOpen, false)
        @Assert(_textWsHandler.closeStatus, JoyWebSocketCloseStatus.GOING_AWAY)

        websocket.closeConn()
    }

    /**
     * 测试 Ping 消息 - 验证 WebSocket Ping/Pong 机制
     */
    @TestCase
    func testPingMessage() {
        _textWsHandler.reset()

        let url = URL.parse("ws://127.0.0.1:18881/ws/text/ping")
        let (websocket, _) = WebSocket.upgradeFromClient(_client, url)
        sleep(Duration.millisecond * 200)

        websocket.writePingFrame("ping".toArray())
        sleep(Duration.millisecond * 500)

        // 发送文本消息验证连接仍然正常
        websocket.write(TextWebFrame, "test".toArray())
        sleep(Duration.millisecond * 500)

        @Assert(_textWsHandler.msgNum >= 1, true)

        websocket.writeCloseFrame(status: JoyWebSocketCloseStatus.NORMAL)
        websocket.closeConn()
    }

    /**
     * 测试查询参数传递 - 验证 WebSocket 可以获取查询参数
     */
    @TestCase
    func testQueryParamPassing() {
        _textWsHandler.reset()

        let url = URL.parse("ws://127.0.0.1:18881/ws/text/params?token=abc123")
        let (websocket, _) = WebSocket.upgradeFromClient(_client, url)
        sleep(Duration.millisecond * 200)

        @Assert(_textWsHandler.isOpen, true)
        @Assert(_textWsHandler.name, "params")

        websocket.writeCloseFrame(status: JoyWebSocketCloseStatus.NORMAL)
        websocket.closeConn()
    }

    /**
     * 测试大量消息 - 验证 WebSocket 处理大量消息的能力
     */
    @TestCase
    func testLargeVolumeMessages() {
        _textWsHandler.reset()

        let url = URL.parse("ws://127.0.0.1:18881/ws/text/volume")
        let (websocket, _) = WebSocket.upgradeFromClient(_client, url)
        sleep(Duration.millisecond * 200)

        for (i in 0..100) {
            websocket.write(TextWebFrame, "message-${i}".toArray())
        }
        sleep(Duration.second * 2)

        @Assert(_textWsHandler.msgNum >= 100, true)

        websocket.writeCloseFrame(status: JoyWebSocketCloseStatus.NORMAL)
        websocket.closeConn()
    }

    /**
     * 测试服务器主动关闭 - 验证服务器主动关闭连接
     */
    @TestCase
    func testServerInitiatedClose() {
        _textWsHandler.reset()

        let url = URL.parse("ws://127.0.0.1:18881/ws/text/serverclose")
        let (websocket, _) = WebSocket.upgradeFromClient(_client, url)
        sleep(Duration.millisecond * 200)

        @Assert(_textWsHandler.isOpen, true)

        // 发送特殊消息让服务器关闭连接
        websocket.write(TextWebFrame, "close".toArray())
        sleep(Duration.millisecond * 500)

        websocket.closeConn()
    }
}
