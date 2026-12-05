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

import std.io.ByteBuffer
import stdx.net.http.{WebSocket, WebSocketException, WebSocketFrame, WebSocketFrameType}
import cjoy.log.macros.*
import cjoy.framework.api.{JoyContext, JoyWebSocketHandler, JoyWebSocketMsgType, JoyWebSocketMessage, JoyWebSocketSession, JoyWebSocketCloseStatus, JoyRequestHandler}

// WebSocket 接收循环的会话状态（私有辅助类）
private class JoyWebSocketReceiveState {
    // 当前进行中的分片消息类型，None 表示没有待续帧的分片消息
    var fragmentedMsgType: ?JoyWebSocketMsgType = None
    var closeFrameReceived = false
    var onCloseInvoked = false
    var protocolError = false
}

/**
 * 将 HTTP 请求升级为 WebSocket 连接并驱动接收循环的请求处理器
 */
public class JoyWebSocketUpgradeHandler <: JoyRequestHandler {
    /**
     * 创建 WebSocket 升级处理器
     *
     * @param handler WebSocket 处理器，负责处理连接生命周期事件与消息
     */
    public JoyWebSocketUpgradeHandler(let handler: JoyWebSocketHandler) {}

    /**
     * 将请求升级为 WebSocket 连接，并在新任务中运行接收循环
     *
     * @param ctx 请求/响应上下文
     */
    public func handle(ctx: JoyContext): Unit {
        let websocket = WebSocket.upgradeFromServer(
            ctx.httpContext,
            subProtocols: handler.supportedSubProtocols(),
            origins: handler.supportedOrigins()
        )

        @JoyLogDebug("[WebSocket] upgrade websocket success from ${ctx.getClientIP()}")

        let ctxHttp = (ctx as JoyHttpContext).getOrThrow()
        let req = ctx.httpContext.request
        let session = JoyWebSocketSession(websocket, ctx.config, req.headers, req.url.queryForm.clone(),
            ctxHttp.copyParams(), ctxHttp.copyCtxParams(), ctxHttp._services)

        // 释放上下文与 HTTP 框架线程
        spawn {
            handleReceive(session, websocket)
        }
    }

    private func handleReceive(session: JoyWebSocketSession, websocket: WebSocket) {
        let buffer = ByteBuffer()
        let state = JoyWebSocketReceiveState()
        try {
            handler.onOpen(session)

            var isOpen = true
            while (isOpen) {
                let frame = websocket.read()
                isOpen = dispatchWebFrame(session, websocket, buffer, state, frame)
            }
        } catch (ex: Exception) {
            @JoyLogWarn("[WebSocket] handle websocket occurs an error, message=${ex.message}")
            handler.onError(session, ex)
        } finally {
            completeReceive(session, websocket, state)
        }
    }

    // 分发单个帧，返回是否继续接收
    private func dispatchWebFrame(session: JoyWebSocketSession, websocket: WebSocket, buffer: ByteBuffer,
        state: JoyWebSocketReceiveState, frame: WebSocketFrame): Bool {
        match (frame.frameType) {
            case ContinuationWebFrame =>
                return handleContinuation(session, buffer, state, frame)
            case TextWebFrame | BinaryWebFrame =>
                return handleNewMessage(session, buffer, state, frame)
            case CloseWebFrame =>
                state.closeFrameReceived = true
                state.onCloseInvoked = handleCloseWebFrame(session, frame)
                return false
            case PingWebFrame =>
                websocket.writePongFrame(frame.payload)
                return true
            case _ => return true
        }
    }

    // 处理续帧，返回是否继续接收
    private func handleContinuation(session: JoyWebSocketSession, buffer: ByteBuffer,
        state: JoyWebSocketReceiveState, frame: WebSocketFrame): Bool {
        if (let Some(fragType) <- state.fragmentedMsgType) {
            handleContinuationWebFrame(session, buffer, fragType, frame)
            if (frame.fin) {
                // 分片消息结束，清除状态
                state.fragmentedMsgType = None
            }
            return true
        }
        // 没有进行中的分片消息却收到续帧，违反协议
        @JoyLogWarn("[WebSocket] unexpected continuation frame")
        handler.onError(session, WebSocketException("unexpected continuation frame"))
        state.protocolError = true
        return false
    }

    // 处理新的文本或二进制消息帧，返回是否继续接收
    private func handleNewMessage(session: JoyWebSocketSession, buffer: ByteBuffer,
        state: JoyWebSocketReceiveState, frame: WebSocketFrame): Bool {
        if (state.fragmentedMsgType.isSome()) {
            // 上一条分片消息尚未结束又收到新消息，违反协议
            @JoyLogWarn("[WebSocket] new message received before fragmented message finished")
            handler.onError(session,
                WebSocketException("unexpected new message during fragmented message"))
            state.protocolError = true
            return false
        }
        let msgType = handleTextAndBinaryWebFrame(session, buffer, frame)
        if (!frame.fin) {
            // 非结束帧，记录分片类型等待续帧
            state.fragmentedMsgType = msgType
        }
        return true
    }

    // 接收循环结束后的清理：异常关闭通知与连接关闭
    private func completeReceive(session: JoyWebSocketSession, websocket: WebSocket,
        state: JoyWebSocketReceiveState): Unit {
        // 未收到关闭帧时（异常断开、协议错误等），以异常状态通知一次 onClose
        if (!state.closeFrameReceived && !state.onCloseInvoked) {
            handler.onClose(session, JoyWebSocketCloseStatus.ABNORMAL)
        }
        // 始终关闭连接，且每种分支只关闭一次
        if (state.protocolError) {
            session.close(JoyWebSocketCloseStatus.PROTOCOL_ERROR, "protocol error")
        } else if (state.closeFrameReceived) {
            // 对端发起关闭，回复关闭帧后关闭连接
            session.close()
        } else {
            websocket.closeConn()
        }
    }

    private func handleContinuationWebFrame(session: JoyWebSocketSession, buffer: ByteBuffer,
        msgType: JoyWebSocketMsgType, frame: WebSocketFrame): Unit {
        if (handler.mergeFrames()) {
            buffer.write(frame.payload)
            if (frame.fin) {
                handler.onMessage(session, JoyWebSocketMessage(msgType, true, buffer.bytes()))
                buffer.clear()
            }
        } else {
            handler.onMessage(session, JoyWebSocketMessage(msgType, frame.fin, frame.payload))
        }
    }

    private func handleTextAndBinaryWebFrame(session: JoyWebSocketSession, buffer: ByteBuffer, frame: WebSocketFrame): JoyWebSocketMsgType {
        let msgType = if (frame.frameType == TextWebFrame) {
            JoyWebSocketMsgType.WsText
        } else {
            JoyWebSocketMsgType.WsBinary
        }

        buffer.clear()
        if (handler.mergeFrames()) {
            if (frame.fin) {
                handler.onMessage(session, JoyWebSocketMessage(msgType, true, frame.payload))
            } else {
                buffer.write(frame.payload)
            }
        } else {
            handler.onMessage(session, JoyWebSocketMessage(msgType, frame.fin, frame.payload))
        }
        msgType
    }

    /**
     * 处理关闭帧并校验状态码
     *
     * @return 是否已调用 onClose
     */
    private func handleCloseWebFrame(session: JoyWebSocketSession, frame: WebSocketFrame): Bool {
        match {
            case frame.payload.size == 0 =>
                @JoyLogDebug("[WebSocket] receive empty close status")
                handler.onClose(session, JoyWebSocketCloseStatus.NORMAL)
                true
            case frame.payload.size <= 125 && frame.payload.size > 1 =>
                let statusCode = toUInt16(frame.payload[0..2])
                @JoyLogDebug("[WebSocket] receive close status code, ${statusCode}")
                if (isValidCloseStatus(statusCode)) {
                    handler.onClose(session, statusCode)
                    true
                } else {
                    @JoyLogWarn("[WebSocket] receive invalid close status code, ${statusCode}")
                    handler.onError(session, WebSocketException("invalid close status code: ${statusCode}"))
                    false
                }
            case _ =>
                @JoyLogWarn("[WebSocket] receive invalid close status code")
                handler.onError(session, WebSocketException("invalid close status code"))
                false
        }
    }

    /**
     * 校验 WebSocket 关闭状态码是否合法
     *
     * 1000-1011（排除 1004/1005/1006/1015）以及 3000-4999 为合法状态码
     *
     * @param code 关闭状态码
     * @return 如果合法返回 true
     */
    private static func isValidCloseStatus(code: UInt16): Bool {
        if (code >= 3000 && code <= 4999) {
            return true
        }
        if (code >= 1000 && code <= 1011) {
            return code != 1004 && code != 1005 && code != 1006 && code != 1015
        }
        return false
    }

    private static func toUInt16(bytes: Array<Byte>): UInt16 {
        var val: UInt16 = 0
        for (byte in bytes) {
            val = val << 8
            val = val | UInt16(byte)
        }
        val
    }
}
