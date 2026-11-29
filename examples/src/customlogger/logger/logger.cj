/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights resvered.
 */

package examples.customlogger.logger

import std.collection.ArrayList
import std.time.DateTime
import stdx.log.*
import cjoy.JoyLoggerFactory

/**
 * 把 LogValue 渲染为文本的 Writer。
 *
 * 自定义 Logger 需要把 Attr 的值转换成字符串，这里通过实现 stdx.log.LogWriter
 * 直接写入 StringBuilder。
 */
class AttrWriter <: LogWriter {
    private let _sb: StringBuilder

    init(sb: StringBuilder) {
        _sb = sb
    }

    public func writeNone(): Unit {
        _sb.append("null")
    }

    public func writeInt(v: Int64): Unit {
        _sb.append(v.toString())
    }

    public func writeBool(v: Bool): Unit {
        _sb.append(v.toString())
    }

    public func writeFloat(v: Float64): Unit {
        _sb.append(v.toString())
    }

    public func writeString(v: String): Unit {
        _sb.append(v)
    }

    public func writeDateTime(v: DateTime): Unit {
        _sb.append(v.toString())
    }

    public func writeDuration(v: Duration): Unit {
        _sb.append(v.toString())
    }

    public func writeException(v: Exception): Unit {
        _sb.append(v.toString())
    }

    public func writeKey(v: String): Unit {
        _sb.append(v)
        _sb.append("=")
    }

    public func writeValue(v: LogValue): Unit {
        v.writeTo(this)
    }

    public func startArray(): Unit {
        _sb.append("[")
    }

    public func endArray(): Unit {
        _sb.append("]")
    }

    public func startObject(): Unit {
        _sb.append("{")
    }

    public func endObject(): Unit {
        _sb.append("}")
    }
}

/**
 * 自定义日志实现。
 *
 * 实现 stdx.log.Logger，把日志输出为自定义的文本格式，
 * 演示如何把 CJoy 的日志适配到其它日志框架。
 *
 * 示例输出：2026-01-01T00:00:00+08:00|CUSTOM|INFO|examples.customlogger.access >> msg
 */
public class CustomLogger <: Logger {
    let _name: String
    var _level: LogLevel = LogLevel.INFO
    let _attrs = ArrayList<Attr>()
    var _closed = false

    /**
     * 创建自定义日志实例。
     *
     * @param name 日志名称，通常是模块名或组件名
     */
    public init(name: String) {
        _name = name
    }

    /**
     * 日志名称。
     *
     * @return 日志名称
     */
    public prop name: String {
        get() {
            _name
        }
    }

    /**
     * 日志级别，默认 INFO。
     */
    public mut prop level: LogLevel {
        get() {
            _level
        }
        set(v) {
            _level = v
        }
    }

    /**
     * 返回携带附加属性与当前级别的新日志实例。
     *
     * @param attrs 需要附加的日志属性
     * @return 新的日志实例，属性为空时返回自身
     */
    public func withAttrs(attrs: Array<Attr>): Logger {
        if (attrs.isEmpty()) {
            return this
        }
        let logger = CustomLogger(_name)
        logger._level = _level
        logger._attrs.add(all: _attrs)
        logger._attrs.add(all: attrs)
        logger
    }

    /**
     * 输出一条日志记录。
     *
     * @param record 日志记录，包含时间、级别、消息与属性
     */
    public func log(record: LogRecord): Unit {
        if (_closed || record.level < _level) {
            return
        }
        let sb = StringBuilder()
        sb.append(record.time.toString())
        sb.append("|CUSTOM|")
        sb.append(record.level.toString())
        sb.append("|")
        sb.append(_name)
        sb.append(" >> ")
        sb.append(record.message)
        appendAttrs(sb, record.attrs)
        println(sb.toString())
    }

    /**
     * 日志实例是否已关闭。
     *
     * @return 已关闭返回 true
     */
    public func isClosed(): Bool {
        _closed
    }

    /**
     * 关闭日志实例，关闭后不再输出日志。
     */
    public func close(): Unit {
        _closed = true
    }

    /**
     * 追加日志属性到输出缓冲区。
     *
     * @param sb 输出缓冲区
     * @param attrs 日志属性
     */
    private func appendAttrs(sb: StringBuilder, attrs: Array<Attr>): Unit {
        if (attrs.isEmpty()) {
            return
        }
        let writer = AttrWriter(sb)
        sb.append(" ")
        for (idx in 0..attrs.size) {
            if (idx > 0) {
                sb.append(",")
            }
            let (key, value) = attrs[idx]
            sb.append(key)
            sb.append("=")
            value.writeTo(writer)
        }
    }
}

// 必须在 main 方法最开始调用，保证之后创建的 Logger 都使用自定义实现。
let _: Unit = JoyLoggerFactory.registerCreator({
        name: String => CustomLogger(name)
    })