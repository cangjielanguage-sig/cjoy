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

import std.collection.{ArrayList, map, collectArrayList}
import std.sort.sort
import std.sync.Mutex
import cjoy.log.macros.*

class EventSubscriberItem {
    EventSubscriberItem(let name: String, let subcriber: EventSubscriber, let priority: Int) {}
}

class EventSubscriberGroup {
    private let _items: ArrayList<EventSubscriberItem> = ArrayList()
    private let _mutex: Mutex = Mutex()

    static func of(item: EventSubscriberItem): EventSubscriberGroup {
        let queue = EventSubscriberGroup()
        queue.add(item)
        queue
    }

    func add(item: EventSubscriberItem): Unit {
        synchronized(_mutex) {
            _items.add(item)
            sortItems()
        }
    }

    func del(name: String): Unit {
        synchronized(_mutex) {
            _items.removeIf({
                it: EventSubscriberItem => it.name == name
            })
        }
    }

    private func sortItems(): Unit {
        sort(_items, by: {a, b => b.priority.compare(a.priority)}, stable: true)
    }

    func forEach(fn: (subcriber: EventSubscriber) -> Bool): Unit {
        for (it in items()) {
            // 单个订阅者抛出异常不应中断其余订阅者的处理
            let abort = try {
                fn(it.subcriber)
            } catch (e: Exception) {
                @JoyLogWarn("[EventBus] subscriber handle event failed, message=${e.message}")
                false
            }
            if (abort) {
                return
            }
        }
    }

    /**
     * 获取订阅者快照（按优先级从高到低）
     *
     * 返回副本，调用方遍历时不受并发增删影响
     *
     * @return 订阅者列表
     */
    func items(): ArrayList<EventSubscriberItem> {
        synchronized(_mutex) {
            _items |> map {it => it} |> collectArrayList
        }
    }
}
