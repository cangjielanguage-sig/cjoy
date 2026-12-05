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

import std.deriving.Derive
import std.convert.Parsable
import cjoy.log.macros.*

@Derive[ToString]
public struct JoySSEvent {
    /**
     * 事件 ID（对应 id 字段）
     */
    public prop id: String {
        get() {
            _id
        }
    }

    /**
     * 事件类型（对应 event 字段）
     */
    public prop event: String {
        get() {
            _event
        }
    }

    /**
     * 事件数据（多条 data 行以换行符连接）
     */
    public prop data: String {
        get() {
            _data
        }
    }

    /**
     * 重连时间（对应 retry 字段，单位毫秒；无效值记为 0）
     */
    public prop retry: UInt {
        get() {
            _retry
        }
    }

    /**
     * 最后一条注释行的内容（以冒号开头的行）
     */
    public prop comment: String {
        get() {
            _comment
        }
    }

    var _id: String = ""
    var _event: String = ""
    var _data: String = ""
    var _retry: UInt = 0
    var _comment: String = ""

}

/**
 * 服务器发送事件（SSE）流迭代器，按空行分隔逐条解析事件
 */
public class JoySSEventStream <: Iterator<JoySSEvent> {
    JoySSEventStream(private let httpStream: JoyHttpStream) {}

    // 流结束前是否已分发末尾未以空行结束的待处理事件
    private var eofDispatched = false

    /**
     * 精确移除字段名前缀，并仅去掉冒号后最多一个协议空格，保留其余空白字符
     *
     * @param text SSE 行文本
     * @param prefix 字段名前缀（含冒号）
     * @return 字段值
     */
    private static func fieldValue(text: String, prefix: String): String {
        // 不能使用 trimStart(String)：它按字符集移除字符，会错误吞掉重复的字符
        var value = text[prefix.size..]
        if (value.startsWith(" ")) {
            // SSE 规范规定冒号后最多移除一个空格
            value = value[1..]
        }
        value
    }

    /**
     * 从流中读取下一个 SSE 事件
     *
     * @return 下一个 SSE 事件，到达流末尾返回 None
     */
    public func next(): Option<JoySSEvent> {
        if (this.eofDispatched) {
            return None
        }
        var event = JoySSEvent()
        var firstDataLine = true
        var hasNonCommentField = false
        while (let Some(line) <- this.httpStream.next()) {
            match {
                case line.startsWith(":") =>
                    event._comment = fieldValue(line, ":")
                case line.startsWith("data:") =>
                    // 多条 data 行需用换行符连接，空值也要保留
                    if (!firstDataLine) {
                        event._data += "\n"
                    }
                    event._data += fieldValue(line, "data:")
                    firstDataLine = false
                    hasNonCommentField = true
                case line.startsWith("id:") =>
                    event._id = fieldValue(line, "id:")
                    hasNonCommentField = true
                case line.startsWith("event:") =>
                    event._event = fieldValue(line, "event:")
                    hasNonCommentField = true
                case line.startsWith("retry:") =>
                    event._retry = UInt.tryParse(fieldValue(line, "retry:")) ?? 0
                    hasNonCommentField = true
                case line.isEmpty() =>
                    // 空行表示一个事件结束；仅含注释的块不派发事件
                    if (hasNonCommentField) {
                        @JoyLogDebug("SSE stream event: ${event}")
                        return event
                    }
                    // 空块或仅注释块，重置状态继续读取
                    event = JoySSEvent()
                    firstDataLine = true
                    hasNonCommentField = false
                case _ =>
                    // SSE 规范：无法识别的字段行和裸行必须忽略，不能中断事件流
                    ()
            }
        }

        return dispatchAtEOF(event, hasNonCommentField)
    }

    /**
     * 流结束时派发末尾未以空行结束的待处理事件。
     *
     * @param event 待处理的 SSE 事件
     * @param hasNonCommentField 事件中是否包含非注释字段
     * @return 待派发事件，若无则返回 None
     */
    private func dispatchAtEOF(event: JoySSEvent, hasNonCommentField: Bool): Option<JoySSEvent> {
        // 流结束时如仍有未派发的事件（未以空行结束），先派发一次
        this.eofDispatched = true
        if (hasNonCommentField) {
            @JoyLogDebug("SSE stream event at EOF: ${event}")
            return event
        }
        @JoyLogDebug("SSE stream finished")
        return None
    }

    /**
     * 关闭 SSE 流
     */
    public func close(): Unit {
        this.httpStream.close()
    }
}
