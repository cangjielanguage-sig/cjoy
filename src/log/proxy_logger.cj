/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.log

import stdx.log.{Logger, LogLevel, LogRecord, Attr}

/**
 * 日志记录器代理。
 *
 * <p>代理直接调用被委托日志记录器的属性与方法，自身不保存任何状态。
 * 当创建器在日志记录器已经创建之后才注册时，{@link JoyLoggerFactory} 会重新创建
 * 实际的日志记录器并重新委托给代理，从而让早期创建的日志记录器也能使用新的实现。</p>
 */
public class ProxyLogger <: Logger {
    private let _name: String
    private var _delegate: Logger

    /**
     * 创建日志记录器代理。
     *
     * @param name 日志记录器名称
     * @param delegate 被委托的实际日志记录器
     */
    public init(name: String, delegate: Logger) {
        _name = name
        _delegate = delegate
    }

    /**
     * 日志记录器名称。
     *
     * @return 日志记录器名称
     */
    public prop name: String {
        get() {
            _name
        }
    }

    /**
     * 日志级别，直接转发给被委托的日志记录器。
     *
     * @return 当前日志级别
     */
    public mut prop level: LogLevel {
        get() {
            _delegate.level
        }
        set(v) {
            _delegate.level = v
        }
    }

    /**
     * 返回携带额外属性的新代理，原代理保持不变。
     *
     * @param attrs 需要附加的日志属性
     * @return 新的日志记录器
     */
    public func withAttrs(attrs: Array<Attr>): Logger {
        ProxyLogger(_name, _delegate.withAttrs(attrs))
    }

    /**
     * 输出一条日志记录，转发给被委托的日志记录器。
     *
     * @param record 日志记录
     */
    public func log(record: LogRecord): Unit {
        _delegate.log(record)
    }

    /**
     * 判断被委托的日志记录器是否已关闭。
     *
     * @return 已关闭返回 true
     */
    public func isClosed(): Bool {
        _delegate.isClosed()
    }

    /**
     * 关闭被委托的日志记录器。
     */
    public func close(): Unit {
        _delegate.close()
    }

    /**
     * 重新设置被委托的日志记录器。
     *
     * @param logger 新创建的实际日志记录器
     */
    func reDelegate(logger: Logger): Unit {
        _delegate.close()
        _delegate = logger
    }
}
