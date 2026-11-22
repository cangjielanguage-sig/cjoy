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

import std.collection.{ArrayList}
import std.collection.concurrent.{ArrayBlockingQueue, ConcurrentHashMap}
import std.sync.{SyncCounter, AtomicBool}
import cjoy.context.{Context, MapContext, ServiceContainer}
import cjoy.log.macros.*

/**
 * 线程安全的本地事件总线实现
 * 支持使用阻塞队列和消费者线程的异步事件处理
 */
public class LocalEventBus <: EventBus {
    /**
     * 事件总线的单例实例
     */
    public static let INSTANCE: EventBus = LocalEventBus()

    private let _queueSize: Int
    private let _consumerNum: Int

    private let _queue: ArrayBlockingQueue<Event>
    private let _subcribers: ConcurrentHashMap<String, EventSubscriberGroup> = ConcurrentHashMap()

    private let _consumers: ArrayList<Future<Unit>> = ArrayList()
    private let _waitCounter: SyncCounter
    private let _inited: AtomicBool = AtomicBool(false)

    /**
     * 创建新的 LocalEventBus
     *
     * @param queueSize: 内部事件队列的容量（默认：500）
     * @param consumerNum: 消费者线程数（默认：20）
     */
    public init(
        queueSize!: Int = 500,
        consumerNum!: Int = 20
    ) {
        _queueSize = queueSize
        _consumerNum = consumerNum
        _queue = ArrayBlockingQueue<Event>(_queueSize)
        _waitCounter = SyncCounter(consumerNum)
    }

    private func initConsumers(): Unit {
        if (_inited.compareAndSwap(false, true)) {
            for (_ in 0.._consumerNum) {
                let future = spawn {
                    try {
                        while (!Thread.currentThread.hasPendingCancellation) {
                            if (let Some(evt) <- _queue.remove(Duration.millisecond)) {
                                try {
                                    fireOneEvent(MapContext(), evt)
                                } catch (e: Exception) {
                                    // 单个事件处理失败不能终止消费者线程
                                    @JoyLogWarn("[EventBus] fire async event failed, message=${e.message}")
                                }
                            }
                        }
                    } finally {
                        // 无论正常退出还是发生异常，都要递减计数器，避免 closeAndWait 永久等待
                        _waitCounter.dec()
                    }
                }
                _consumers.add(future)
            }
        }
    }

    public func onEvent(pattern: String, name: String, subcriber: EventSubscriber, priority: Array<Int>): Unit {
        checkPattern(pattern, name)
        let pr = if (priority.size == 0) {
            EventConsts.PRIORITY_NORMAL
        } else {
            priority[0]
        }

        let item = EventSubscriberItem(name, subcriber, pr)
        let existed = _subcribers.addIfAbsent(pattern, EventSubscriberGroup.of(item))
        if (let Some(group) <- existed) {
            // 同名订阅者重复注册时替换旧订阅者，避免事件被处理多次
            group.del(name)
            group.add(item)
        }
        @JoyLogInfo("[EventBus] register subscriber, pattern=${pattern},name=${name},priority=${pr}")
    }

    public func removeSubscriber(pattern: String, name: String): Unit {
        if (let Some(sg) <- _subcribers.get(pattern)) {
            sg.del(name)
            @JoyLogInfo("[EventBus] deregister subscriber, pattern=${pattern},name=${name}")
        }
    }

    public func fireEventAsync(_: Context, evts: Array<Event>): Unit {
        initConsumers()
        for (e in evts) {
            _queue.add(e)
        }
    }

    public func fireEvent(ctx: Context, evts: Array<Event>): Unit {
        initConsumers()
        for (e in evts) {
            fireOneEvent(ctx, e)
        }
    }

    private func fireOneEvent(ctx: Context, evt: Event): Unit {
        fireEventWildcard(ctx, evt.name, evt)
    }

    private func fireEventWildcard(ctx: Context, name: String, evt: Event): Unit {
        // 后续考虑优化性能
        let iter = _subcribers.iterator()
        while (let Some((pattern, sg)) <- iter.next()) {
            if (pattern == name || matchNode(pattern, name)) {
                sg.forEach() {
                    subcriber: EventSubscriber =>
                    subcriber.handle(ctx, evt)
                    evt.isAborted
                }
                if (evt.isAborted) {
                    return
                }
            }
        }
    }

    /**
     * 关闭事件总线并等待所有异步事件完成
     * 取消所有消费者线程并等待它们完成
     */
    public func closeAndWait(): Unit {
        for (f in _consumers) {
            f.cancel()
        }
        _waitCounter.waitUntilZero()
    }
}

/**
 * @throws EventBusException
 */
private func checkPattern(pattern: String, name: String): Unit {
    // 通配符必须独占一个节点：只接受 "*" 或 "**"，
    // 拒绝 "***"、"a*b" 之类的畸形写法
    for (node in pattern.split(".")) {
        if (node.contains("*") && node != EventConsts.ANY_NODE && node != EventConsts.ALL_NODE) {
            throw EventBusException(
                "invalid pattern ${pattern} in subsriber ${name}, only support * or ** as a whole node")
        }
    }
    if (let Some(pos) <- pattern.indexOf(EventConsts.ALL_NODE)) {
        if (pattern.count(EventConsts.ALL_NODE) != 1 || (pos != 0 && pos != pattern.size - 2)) {
            throw EventBusException(
                "invalid pattern ${pattern} in subsriber ${name}, only support start with or end with **")
        }
    } else {
        let patArr = pattern.split(".")
        for (a in patArr) {
            if (a.size != 1 && a.contains("*")) {
                // 节点上的内容中不能包含 *
                throw EventBusException(
                    "invalid pattern ${pattern} in subsriber ${name}, only support * in content node")
            }
        }
    }
}

private func matchNode(pattern: String, name: String): Bool {
    if (pattern == EventConsts.ANY_NODE) {
        // "*" 只匹配一段非 "." 的内容，不能跨节点匹配
        return !name.contains('.')
    }

    // 以"**"开头，或结尾
    if (let Some(pos) <- pattern.indexOf(EventConsts.ALL_NODE)) {
        if (pos == 0) {
            return name.endsWith(pattern[2..])
        } else {
            return name.startsWith(pattern[..(pattern.size - 2)])
        }
    }

    // eg: "evt.some.*.*" -> match "evt.some.thing.run" "evt.some.thing.do"
    let strArr = name.split(".")
    let patArr = pattern.split(".")

    // 要匹配的字符串比Pattern还短
    if (strArr.size != patArr.size) {
        return false
    }

    for (idx in 0..strArr.size) {
        if (strArr[idx] != patArr[idx] && patArr[idx] != "*") {
            return false
        }
    }
    true
}

private let _: Unit = ServiceContainer.GLOBAL.addService("eventbus", LocalEventBus.INSTANCE)
