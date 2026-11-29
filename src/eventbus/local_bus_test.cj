/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.eventbus

import std.sync.{SyncCounter, AtomicInt64}
import std.collection.ArrayList
import cjoy.context.{Context, MapContext}
import cjoy.macros.*

@Test
public class LocalEventBusTestCase {
    /**
     * 测试单个订阅者 - 验证事件发布后订阅者能够接收到事件
     */
    @TestCase
    public func testOneSubscriber(): Unit {
        let bs = LocalEventBus()
        let counter = AtomicInt64(1)
        bs.onEvent("e1", "test", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })
        bs.fireEvent(MapContext(), Event.of("e1").addData("k1", "v1"))
        @Assert(counter.load(), 0)
    }

    /**
     * 测试两个订阅者 - 验证事件发布后多个订阅者都能接收到事件
     */
    @TestCase
    public func testTwoSubscriber(): Unit {
        let bs = LocalEventBus()
        let counter = AtomicInt64(2)
        bs.onEvent("e1", "test1", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })
        bs.onEvent("e1", "test2", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })
        bs.fireEvent(MapContext(), Event.of("e1").addData("k1", "v1"))
        @Assert(counter.load(), 0)
    }

    /**
     * 测试同名订阅者重复注册 - 验证新订阅者替换旧订阅者，事件只处理一次
     */
    @TestCase
    public func testDuplicateSubscriberName(): Unit {
        let bs = LocalEventBus()
        let calls = ArrayList<String>()
        bs.onEvent("e1", "same", {
            _: Context, evt: Event => calls.add("old")
        })
        bs.onEvent("e1", "same", {
            _: Context, evt: Event => calls.add("new")
        })
        bs.fireEvent(MapContext(), Event.of("e1"))
        @Assert(calls.toArray(), ["new"])
    }

    /**
     * 测试事件优先级 - 验证高优先级的订阅者会先接收到事件
     */
    @TestCase
    public func testPriority1(): Unit {
        let bs = LocalEventBus()
        let data = ArrayList<Int>()
        bs.onEvent(
            "e1",
            "test1",
            {
                _: Context, evt: Event => data.add(2)
            },
            2
        )
        bs.onEvent(
            "e1",
            "test2",
            {
                _: Context, evt: Event => data.add(1)
            },
            1
        )
        bs.fireEvent(MapContext(), Event.of("e1").addData("k1", "v1"))
        @Assert(data.toArray(), [2, 1])
    }

    /**
     * 测试事件终止 - 验证高优先级订阅者可以终止事件传递，低优先级订阅者不会接收到事件
     */
    @TestCase
    public func testPriority2(): Unit {
        let bs = LocalEventBus()
        let data = ArrayList<Int>()
        bs.onEvent(
            "e1",
            "test1",
            {
                _: Context, evt: Event =>
                evt.abort()
                data.add(2)
            },
            2
        )
        bs.onEvent(
            "e1",
            "test2",
            {
                _: Context, evt: Event => data.add(1)
            },
            1
        )
        bs.fireEvent(MapContext(), Event.of("e1").addData("k1", "v1"))
        @Assert(data.toArray(), [2])
    }

    /**
     * 测试事件匹配 - 验证只有匹配事件名称的订阅者会接收到事件
     */
    @TestCase
    public func testTwoSubscriberOneMatch(): Unit {
        let bs = LocalEventBus()
        let counter = AtomicInt64(1)
        bs.onEvent("e1", "test1", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })
        bs.onEvent("e2", "test2", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })
        bs.fireEvent(MapContext(), Event.of("e1").addData("k1", "v1"))
        @Assert(counter.load(), 0)
    }

    /**
     * 测试精确匹配和通配符匹配 - 验证精确匹配和通配符匹配的订阅者都能接收到事件
     */
    @TestCase
    public func testExactAndWildcardMatch(): Unit {
        let bs = LocalEventBus()
        let counter = AtomicInt64(2)
        bs.onEvent("e1", "test1", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })
        bs.onEvent("**", "test2", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })
        bs.fireEvent(MapContext(), Event.of("e1").addData("k1", "v1"))
        @Assert(counter.load(), 0)
    }

    /**
     * 测试各种通配符模式匹配 - 验证多种通配符模式都能正确匹配事件名称
     */
    @TestCase
    public func testOneWildcardMath(): Unit {
        let patterns = ["**.c.d", "a.b.**", "*.b.c.d", "*.*.c.d", "*.*.*.d", "*.*.*.*", "a.*.c.d", "a.*.*.d", "a.*.c.*"]
        for (p in patterns) {
            let bs = LocalEventBus()
            let counter = AtomicInt64(1)
            bs.onEvent(p, "test", {
                _: Context, evt: Event => counter.fetchAdd(-1)
            })
            bs.fireEvent(MapContext(), Event.of("a.b.c.d").addData("k1", "v1"))
            @Assert(counter.load(), 0)
            bs.closeAndWait()
        }
    }
    /**
     * 测试无效模式 - 验证无效的事件模式会抛出异常
     */
    @TestCase
    public func testInvalidPattern(): Unit {
        let patterns = ["**.**.d", "a.**.d", "a.**.**", "a.123*", "a.1*2.b"]
        let bs = LocalEventBus()
        for (p in patterns) {
            try {
                bs.onEvent(p, "test", {
                    _: Context, evt: Event => ()
                })
                @Fail("should throw EventBusException, ${p}")
            } catch (ex: EventBusException) {
                @Assert(ex.message.contains("invalid pattern"))
            }
        }
    }

    /**
     * 测试异步事件发布 - 验证异步发布事件时订阅者能够接收到事件
     */
    @TestCase
    public func testFireEventAsync(): Unit {
        let bs = LocalEventBus()
        let counter = SyncCounter(1)
        bs.onEvent("e1", "test", {
            _: Context, evt: Event => counter.dec()
        })
        bs.fireEventAsync(MapContext(), Event.of("e1").addData("k1", "v1"))
        counter.waitUntilZero(timeout: Duration.second)
        @Assert(counter.count, 0)
    }

    /**
     * 测试异步事件发布方法 - 验证 asyncFireEvent 方法能够正确发布事件
     */
    @TestCase
    public func testAsyncFireEvent(): Unit {
        let bs = LocalEventBus()
        let counter = SyncCounter(1)
        bs.onEvent("e1", "test", {
            _: Context, evt: Event => counter.dec()
        })
        bs.asyncFireEvent(MapContext(), Event.of("e1").addData("k1", "v1"))
        counter.waitUntilZero(timeout: Duration.second)
        @Assert(counter.count, 0)
    }

    /**
     * 测试事件不匹配 - 验证订阅者订阅的事件与发布的事件不匹配时不会接收到事件
     */
    @TestCase
    public func testNoMatch1(): Unit {
        let bs = LocalEventBus()
        let counter = AtomicInt64(1)
        bs.onEvent("e2", "test", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })
        bs.fireEvent(MapContext(), Event.of("e1").addData("k1", "v1"))
        @Assert(counter.load(), 1)
    }

    /**
     * 测试模式不匹配 - 验证通配符模式与事件名称不匹配时不会接收到事件
     */
    @TestCase
    public func testNoMatch2(): Unit {
        let bs = LocalEventBus()
        let counter = AtomicInt64(1)
        bs.onEvent("a.b.*.1", "test", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })
        bs.fireEvent(MapContext(), Event.of("a.b.c.d").addData("k1", "v1"))
        @Assert(counter.load(), 1)
    }

    /**
     * 测试模式前缀不匹配 - 验证事件名称比模式更长时不会匹配
     */
    @TestCase
    public func testNoMatch3(): Unit {
        let bs = LocalEventBus()
        let counter = AtomicInt64(1)
        bs.onEvent("a.b.c", "test", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })
        bs.fireEvent(MapContext(), Event.of("a.b.c.d").addData("k1", "v1"))
        @Assert(counter.load(), 1)
    }
}


// ---- 回归测试（合并自专项验证用例） ----


/**
 * 修复验证：订阅者异常隔离、通配符匹配及模式校验
 */
@Test
public class EventBusRegressionTestCaseSuit {
    /**
     * 某个订阅者抛异常不应阻断后续订阅者
     */
    @TestCase
    public func testThrowingSubscriberDoesNotBlockOthers(): Unit {
        let bs = LocalEventBus()
        let counter = AtomicInt64(1)
        bs.onEvent("fix.evt", "thrower", {
            _: Context, evt: Event => throw Exception("boom")
        })
        bs.onEvent("fix.evt", "ok", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })

        bs.fireEvent(MapContext(), Event.of("fix.evt"))
        @Assert(counter.load(), 0)
    }

    /**
     * 异步事件处理中订阅者抛异常，消费者线程仍应正常退出，closeAndWait 不会挂起
     */
    @TestCase
    public func testCloseAndWaitAfterThrowingSubscriber(): Unit {
        let bs = LocalEventBus()
        bs.onEvent("fix.async", "thrower", {
            _: Context, evt: Event => throw Exception("boom")
        })
        bs.fireEventAsync(MapContext(), Event.of("fix.async"))
        bs.closeAndWait()
        @Assert(true, true)
    }

    /**
     * "*" 只匹配单个点分节点，不能跨节点匹配
     */
    @TestCase
    public func testAnyNodeMatchesSingleSegmentOnly(): Unit {
        let bs = LocalEventBus()
        let counter = AtomicInt64(2)
        bs.onEvent("*", "single", {
            _: Context, evt: Event => counter.fetchAdd(-1)
        })

        bs.fireEvent(MapContext(), Event.of("a"))
        bs.fireEvent(MapContext(), Event.of("a.b"))
        @Assert(counter.load(), 1)
    }

    /**
     * "***" 这类畸形通配符模式应当被拒绝
     */
    @TestCase
    public func testMalformedTripleStarRejected(): Unit {
        let bs = LocalEventBus()
        var threw = false
        try {
            bs.onEvent("***", "bad", {
                _: Context, evt: Event => ()
            })
        } catch (e: EventBusException) {
            threw = true
        }
        @Assert(threw, true)
    }

    /**
     * 跨 pattern 分组时优先级仍然全局生效：
     * 同一个事件同时命中多个 pattern，必须整体按优先级顺序回调
     */
    @TestCase
    public func testPriorityAcrossPatternGroups(): Unit {
        let bs = LocalEventBus()
        let data = ArrayList<String>()
        bs.onEvent(
            "fix.a.b.*",
            "low",
            {
                _: Context, evt: Event => data.add("low")
            },
            1
        )
        bs.onEvent(
            "fix.a.*.c",
            "high",
            {
                _: Context, evt: Event => data.add("high")
            },
            9
        )
        bs.onEvent(
            "fix.**",
            "mid",
            {
                _: Context, evt: Event => data.add("mid")
            },
            5
        )
        bs.fireEvent(MapContext(), Event.of("fix.a.b.c"))
        // 高优先级先于低优先级，即使它们来自不同的 pattern 分组
        @Assert(data.toArray(), ["high", "mid", "low"])
    }

    /**
     * 关闭时必须先排空队列中已入队的异步事件，不能直接丢弃
     */
    @TestCase
    public func testCloseAndWaitDrainsQueuedEvents(): Unit {
        let bs = LocalEventBus(consumerNum: 1)
        let total = 20
        let counter = AtomicInt64(total)
        bs.onEvent("fix.drain", "slow", {
            _: Context, evt: Event =>
            sleep(Duration.millisecond * 20)
            counter.fetchAdd(-1)
        })
        for (_ in 0..total) {
            bs.fireEventAsync(MapContext(), Event.of("fix.drain"))
        }
        bs.closeAndWait()
        @Assert(counter.load(), 0)
    }

    /**
     * 关闭后不再接受新的异步事件，避免事件静默丢失
     */
    @TestCase
    public func testFireEventAsyncRejectedAfterClose(): Unit {
        let bs = LocalEventBus()
        bs.closeAndWait()
        var threw = false
        try {
            bs.fireEventAsync(MapContext(), Event.of("fix.closed"))
        } catch (e: EventBusException) {
            threw = true
        }
        @Assert(threw, true)
    }
}
