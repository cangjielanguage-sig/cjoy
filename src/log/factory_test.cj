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

import std.collection.{ArrayList, HashMap}
import std.unittest.testmacro.*
import stdx.log.{Logger, LogLevel, LogRecord, Attr}

/**
 * 测试用日志记录器，把日志消息与收到的级别收集到内存中。
 */
class TrackingLogger <: Logger {
    let messages = ArrayList<String>()
    private var _level = LogLevel.INFO

    /**
     * 日志级别。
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
     * 忽略附加属性，直接返回自身。
     *
     * @param attrs 日志属性
     * @return 自身
     */
    public func withAttrs(attrs: Array<Attr>): Logger {
        this
    }

    /**
     * 收集日志消息。
     *
     * @param record 日志记录
     */
    public func log(record: LogRecord): Unit {
        messages.add(record.message)
    }

    /**
     * 测试用日志记录器始终保持可用。
     *
     * @return 恒为 false
     */
    public func isClosed(): Bool {
        false
    }

    /**
     * 测试用日志记录器无需释放资源。
     */
    public func close(): Unit {}
}

@Test
public class ProxyLoggerTestCaseSuit {
    /**
     * 记录创建器已经创建的日志记录器，便于测试断言
     */
    private let holders = HashMap<String, TrackingLogger>()

    /**
     * 创建会把实例记录到 holders 的创建器
     *
     * @return 日志记录器创建器
     */
    private func trackingCreator(): LoggerCreatorFunc {
        {name: String =>
            let logger = TrackingLogger()
            holders.add(name, logger)
            logger
        }
    }

    /**
     * 未注册创建器时，创建的日志记录器应是一个代理对象
     */
    @TestCase
    public func testCreateLoggerIsProxyWithoutCreator(): Unit {
        let old = JoyLoggerFactory._creator
        JoyLoggerFactory._creator = None
        let logger = JoyLoggerFactory.createLogger("cjoy.test.proxy.nocreator")
        @Assert(logger is ProxyLogger, true)
        JoyLoggerFactory._creator = old
    }

    /**
     * 缓存命中时应返回同一个代理对象
     */
    @TestCase
    public func testCreateLoggerReturnsCachedProxy(): Unit {
        let old = JoyLoggerFactory._creator
        JoyLoggerFactory._creator = None
        let first = JoyLoggerFactory.createLogger("cjoy.test.proxy.cached")
        let second = JoyLoggerFactory.createLogger("cjoy.test.proxy.cached")
        @Assert(refEq(first, second), true)
        @Assert(refEq(JoyLoggerFactory.getLogger("cjoy.test.proxy.cached").getOrThrow(), first), true)
        JoyLoggerFactory._creator = old
    }

    /**
     * 注册创建器后，此前创建的代理应重新委托给新创建的日志记录器，日志写入新实现
     */
    @TestCase
    public func testRegisterCreatorReDelegatesExistingProxy(): Unit {
        let old = JoyLoggerFactory._creator
        let name = "cjoy.test.proxy.redelegate"
        JoyLoggerFactory._creator = None
        let logger = JoyLoggerFactory.createLogger(name)
        JoyLoggerFactory.registerCreator(trackingCreator())
        logger.info("after register", [])
        @Assert(logger is ProxyLogger, true)
        let target = holders.get(name).getOrThrow()
        @Assert(target.messages.size, 1)
        @Assert(target.messages[0], "after register")
        JoyLoggerFactory._creator = old
    }

    /**
     * 通过代理设置的级别应直接作用在被委托的日志记录器上
     */
    @TestCase
    public func testLevelForwardedToDelegate(): Unit {
        let old = JoyLoggerFactory._creator
        let name = "cjoy.test.proxy.level"
        JoyLoggerFactory._creator = None
        let logger = JoyLoggerFactory.createLogger(name)
        logger.level = LogLevel.WARN
        @Assert(logger.level, LogLevel.WARN)
        JoyLoggerFactory._creator = old
    }

    /**
     * 重新委托后，级别读取与设置都应作用在新委托的日志记录器上
     */
    @TestCase
    public func testLevelFollowsReDelegation(): Unit {
        let old = JoyLoggerFactory._creator
        let name = "cjoy.test.proxy.level.redelegate"
        JoyLoggerFactory._creator = None
        let logger = JoyLoggerFactory.createLogger(name)
        JoyLoggerFactory.registerCreator(trackingCreator())
        let target = holders.get(name).getOrThrow()
        @Assert(logger.level, target.level)
        logger.level = LogLevel.ERROR
        @Assert(target.level, LogLevel.ERROR)
        JoyLoggerFactory._creator = old
    }

    /**
     * 由创建器直接创建的日志记录器不会包装成代理
     */
    @TestCase
    public func testCreatorLoggerIsNotProxy(): Unit {
        let old = JoyLoggerFactory._creator
        JoyLoggerFactory.registerCreator(trackingCreator())
        let logger = JoyLoggerFactory.createLogger("cjoy.test.proxy.direct")
        @Assert(logger is ProxyLogger, false)
        @Assert(logger is TrackingLogger, true)
        JoyLoggerFactory._creator = old
    }
}
