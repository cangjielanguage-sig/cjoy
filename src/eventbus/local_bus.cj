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
import std.sort.sort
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
    // 关闭中标志：关闭后不再接受新的异步事件，保证 closeAndWait 能真正排空队列
    private let _closing: AtomicBool = AtomicBool(false)

    /**
     * 创建新的 LocalEventBus
     *
     * @param queueSize 内部事件队列的容量，默认为 500
     * @param consumerNum 消费者线程数，默认为 20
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
        if (!_inited.compareAndSwap(false, true)) {
            return
        }
        for (_ in 0.._consumerNum) {
            let future = spawn { consumeEvents() }
            _consumers.add(future)
        }
    }

    // 消费者线程主循环：无论正常退出还是异常，都要递减计数器，避免 closeAndWait 永久等待
    private func consumeEvents(): Unit {
        try {
            while (!Thread.currentThread.hasPendingCancellation) {
                if (let Some(evt) <- _queue.remove(Duration.millisecond)) {
                    fireEventSafely(evt)
                }
            }
        } finally {
            _waitCounter.dec()
        }
    }

    // 单个事件处理失败不能终止消费者线程
    private func fireEventSafely(evt: Event): Unit {
        try {
            fireOneEvent(MapContext(), evt)
        } catch (e: Exception) {
            @JoyLogWarn("[EventBus] fire async event failed, message=${e.message}")
        }
    }

    /**
     * 注册订阅者，同名订阅者会替换旧订阅者。
     *
     * @param pattern 匹配模式，详见 EventBus.onEvent
     * @param name 订阅者名称
     * @param subcriber 事件订阅者
     * @param priority 优先级数组，取第一个元素作为优先级，为空时使用正常优先级
     * @throws EventBusException 如果模式无效
     */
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

    /**
     * 通过模式和名称移除订阅者。
     *
     * @param pattern 匹配模式
     * @param name 订阅者名称
     */
    public func removeSubscriber(pattern: String, name: String): Unit {
        if (let Some(sg) <- _subcribers.get(pattern)) {
            sg.del(name)
            @JoyLogInfo("[EventBus] deregister subscriber, pattern=${pattern},name=${name}")
        }
    }

    /**
     * 将事件入队以异步处理，忽略传入的上下文并使用新建的 MapContext。
     *
     * @param _ 上下文参数，被忽略
     * @param evts 要触发的事件
     * @throws EventBusException 如果事件总线正在关闭，拒绝新事件
     */
    public func fireEventAsync(_: Context, evts: Array<Event>): Unit {
        // 关闭过程中入队的事件不会被排空，直接拒绝，避免事件静默丢失
        if (_closing.load()) {
            throw EventBusException("event bus is closing, async event is rejected")
        }
        initConsumers()
        for (e in evts) {
            // 关闭与入队之间仍有竞态：入队失败时同样视为被拒绝
            if (_closing.load()) {
                throw EventBusException("event bus is closing, async event is rejected")
            }
            _queue.add(e)
        }
    }

    /**
     * 在调用线程上同步触发事件。
     *
     * @param ctx 应用上下文
     * @param evts 要触发的事件
     */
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
        // 先收集所有命中的订阅者，再按优先级做全局排序：
        // 优先级只在单个 pattern 组内排序是不够的，跨组的顺序同样是调用方可见的语义
        let matched = ArrayList<EventSubscriberItem>()
        let iter = _subcribers.iterator()
        while (let Some((pattern, sg)) <- iter.next()) {
            if (pattern == name || matchNode(pattern, name)) {
                matched.add(all: sg.items())
            }
        }
        if (matched.isEmpty()) {
            return
        }
        sort(matched, by: {a, b => b.priority.compare(a.priority)}, stable: true)
        for (item in matched) {
            try {
                item.subcriber.handle(ctx, evt)
            } catch (e: Exception) {
                @JoyLogWarn("[EventBus] subscriber handle event failed, message=${e.message}")
            }
            // 高优先级订阅者可以终止事件传递
            if (evt.isAborted) {
                return
            }
        }
    }

    /**
     * 关闭事件总线并等待所有异步事件完成
     *
     * 先排空队列中已入队的事件，再取消消费者线程，避免已接受的异步事件被丢弃
     */
    /**
     * 关闭事件总线并等待所有异步事件完成。
     *
     * @throws InterruptedException 如果在等待消费者线程结束时被中断
     */
    public func closeAndWait(): Unit {
        // 停止接受新事件，随后由当前线程排空剩余事件
        _closing.store(true)
        drainQueue()
        // 消费者线程只在 initConsumers 之后存在，未启动时无需等待
        if (_inited.load()) {
            for (f in _consumers) {
                f.cancel()
            }
            _waitCounter.waitUntilZero()
        }
    }

    // 排空队列中剩余事件：消费者线程可能并发取走事件，因此以队列为空为准而不是计数
    private func drainQueue(): Unit {
        while (let Some(evt) <- _queue.tryRemove()) {
            fireEventSafely(evt)
        }
    }
}

/**
 * 校验事件订阅模式是否合法
 *
 * @param pattern 待校验的订阅模式
 * @param name 订阅者名称，仅用于错误信息
 * @throws EventBusException 当模式包含畸形通配符时抛出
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
