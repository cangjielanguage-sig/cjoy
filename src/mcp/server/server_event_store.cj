/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.mcp.server

import std.collection.concurrent.ConcurrentHashMap
import std.collection.ArrayList
import std.io.ByteBuffer
import std.sync.Mutex
import std.time.{DateTime}
import cjoy.log.macros.*
import cjoy.mcp.api.EventStore

/**
 * MCP 服务器的内存实现 EventStore
 *
 * 提供简单的内存事件存储，用于测试和开发目的。
 * 事件存储在内存中，服务器重启时会丢失。
 */
public class InMemoryEventStore <: EventStore {
    /**
     * 事件存储结构：sessionId -> streamId -> (timestamp, data)
     */
    private let _events: ConcurrentHashMap<String, ConcurrentHashMap<String, ArrayList<(DateTime, ByteBuffer)>>> = ConcurrentHashMap()

    // 保护流列表的追加、读取与 GC 哨兵写入，避免并发修改导致索引错乱
    private let _storeLock: Mutex = Mutex()

    /**
     * 事件过期时间（毫秒），默认 24 小时
     */
    private let _expirationMs: Int64

    /**
     * 定期检查过期事件的间隔（毫秒），默认 1 小时
     */
    private let _gcIntervalMs: Int64

    /**
     * 标志位，指示 GC 任务是否正在运行
     */
    private var _gcRunning: Bool = false

    /**
     * 初始化 InMemoryEventStore
     *
     * @param expirationMs 事件过期时间（毫秒），默认 24 小时
     * @param gcIntervalMs GC 检查间隔（毫秒），默认 1 小时
     */
    public init(expirationMs!: Int64 = 24 * 60 * 60 * 1000, gcIntervalMs!: Int64 = 60 * 60 * 1000) {
        _expirationMs = expirationMs
        _gcIntervalMs = gcIntervalMs
        // 启动定期 GC 任务
        startGcTask()
    }

    /**
     * 启动定期 GC 任务
     */
    private func startGcTask(): Unit {
        if (_gcIntervalMs <= 0) {
            @JoyLogInfo("[EventStore] GC interval is <= 0, skipping GC task")
            return
        }
        if (_gcRunning) {
            @JoyLogInfo("[EventStore] GC task already running")
            return
        }
        _gcRunning = true
        spawn {
            while (_gcRunning) {
                sleep(_gcIntervalMs * Duration.millisecond)
                gc()
            }
        }
        @JoyLogInfo("[EventStore] GC task started, interval: ${_gcIntervalMs}ms")
    }

    /**
     * 停止 GC 任务
     */
    public func stopGcTask(): Unit {
        _gcRunning = false
        @JoyLogInfo("[EventStore] GC task stopped")
    }

    /**
     * 执行事件过期检查和清理
     */
    public func gc(): Unit {
        let currentTime = DateTime.now()
        let expiredTime = currentTime - Duration.millisecond * _expirationMs

        @JoyLogDebug("[EventStore] Running GC, current time: ${currentTime}, expired before: ${expiredTime}")

        let sessionIter = _events.iterator()
        while (let Some((sessionId, streamEventsMap)) <- sessionIter.next()) {
            let streamIter = streamEventsMap.iterator()
            while (let Some((streamId, events)) <- streamIter.next()) {
                synchronized(_storeLock) {
                    cleanExpiredEvents(events, expiredTime, sessionId, streamId)
                }
            }
        }
    }

    /**
     * 清理单个流中的过期事件：用哨兵占位替换，保持事件索引单调
     *
     * @param events 流中的事件列表
     * @param expiredTime 早于此时间的事件视为过期
     * @param sessionId 唯一会话标识符
     * @param streamId 唯一流标识符
     */
    private func cleanExpiredEvents(events: ArrayList<(DateTime, ByteBuffer)>, expiredTime: DateTime,
        sessionId: String, streamId: String): Unit {
        // 收集过期事件的索引
        var expiredIndices = ArrayList<Int>()
        var i = 0
        while (i < events.size) {
            let (timestamp, _) = events[i]
            if (timestamp < expiredTime) {
                expiredIndices.add(i)
            }
            i += 1
        }

        // 用哨兵占位替换过期事件，而不是从列表中删除：
        // 事件索引（Last-Event-ID）必须保持单调，否则 GC 后新事件会复用旧 ID
        if (!expiredIndices.isEmpty()) {
            @JoyLogInfo("[EventStore] Removing ${expiredIndices.size} expired events from session: ${sessionId}, stream: ${streamId}")
            for (index in expiredIndices) {
                events[index] = (DateTime.UnixEpoch, ByteBuffer())
            }
        }
    }

    /**
     * 为指定会话和流打开事件流（不存在时创建）
     *
     * @param sessionId 唯一会话标识符
     * @param streamId 唯一流标识符
     */
    public func open(sessionId: String, streamId: String): Unit {
        synchronized(_storeLock) {
            match (_events.get(sessionId)) {
                case None =>
                    let newSessionEvents = ConcurrentHashMap<String, ArrayList<(DateTime, ByteBuffer)>>()
                    let newStreamEvents = ArrayList<(DateTime, ByteBuffer)>()
                    newSessionEvents.add(streamId, newStreamEvents)
                    _events.add(sessionId, newSessionEvents)
                case Some(sessionEvents) => match (sessionEvents.get(streamId)) {
                    case None =>
                        let newStreamEvents = ArrayList<(DateTime, ByteBuffer)>()
                        sessionEvents.add(streamId, newStreamEvents)
                    case Some(_) =>
                        // 流已存在，不做处理
                        ()
                }
            }
        }
    }

    /**
     * 获取或创建事件流列表（调用方需持有 _storeLock）
     *
     * @param sessionId 唯一会话标识符
     * @param streamId 唯一流标识符
     * @return 事件流列表
     */
    private func getOrCreateStream(sessionId: String, streamId: String): ArrayList<(DateTime, ByteBuffer)> {
        match (_events.get(sessionId)) {
            case None =>
                let newSessionEvents = ConcurrentHashMap<String, ArrayList<(DateTime, ByteBuffer)>>()
                let newStreamEvents = ArrayList<(DateTime, ByteBuffer)>()
                newSessionEvents.add(streamId, newStreamEvents)
                _events.add(sessionId, newSessionEvents)
                newStreamEvents
            case Some(sessionEvents) => match (sessionEvents.get(streamId)) {
                case None =>
                    let newStreamEvents = ArrayList<(DateTime, ByteBuffer)>()
                    sessionEvents.add(streamId, newStreamEvents)
                    newStreamEvents
                case Some(streamEvents) => streamEvents
            }
        }
    }

    /**
     * 向指定会话和流追加事件
     *
     * @param sessionId 唯一会话标识符
     * @param streamId 唯一流标识符
     * @param data 要追加的事件数据
     */
    public func append(sessionId: String, streamId: String, data: ByteBuffer): Unit {
        let _ = appendAndGetIndex(sessionId, streamId, data)
    }

    /**
     * 追加事件并返回分配的索引（计数与追加在同一临界区内完成）
     *
     * @param sessionId 唯一会话标识符
     * @param streamId 唯一流标识符
     * @param data 要追加的事件数据
     * @return 事件在流中的索引
     */
    public func appendAndGetIndex(sessionId: String, streamId: String, data: ByteBuffer): Int64 {
        let timestamp = DateTime.now()
        var index: Int64 = 0
        synchronized(_storeLock) {
            let streamEvents = getOrCreateStream(sessionId, streamId)
            index = streamEvents.size
            streamEvents.add((timestamp, data))
        }
        index
    }

    /**
     * 检索指定索引之后的所有事件（跳过 GC 占位项）
     *
     * @param sessionId 唯一会话标识符
     * @param streamId 唯一流标识符
     * @param lastIndex 起始索引（不包含）
     * @return 事件索引与数据的迭代器
     */
    public func after(sessionId: String, streamId: String, lastIndex: Int64): Iterator<(Int64, ByteBuffer)> {
        let empty = ArrayList<(Int64, ByteBuffer)>().iterator()
        if (let Some(sessionEvents) <- _events.get(sessionId)) {
            if (let Some(streamEvents) <- sessionEvents.get(streamId)) {
                return collectAfter(streamEvents, lastIndex).iterator()
            }
        }
        empty
    }

    /**
     * 收集指定索引之后的事件（调用方需保证已定位到目标流）
     *
     * @param streamEvents 流中的事件列表
     * @param lastIndex 起始索引（不含）
     * @return 事件索引与数据的列表
     */
    private func collectAfter(streamEvents: ArrayList<(DateTime, ByteBuffer)>, lastIndex: Int64): ArrayList<(Int64, ByteBuffer)> {
        var result = ArrayList<(Int64, ByteBuffer)>()
        synchronized(_storeLock) {
            var i = lastIndex + 1
            while (i < streamEvents.size) {
                let (timestamp, data) = streamEvents[i]
                // 跳过 GC 留下的占位项，但保留原始索引
                if (timestamp != DateTime.UnixEpoch) {
                    result.add((i, data))
                }
                i += 1
            }
        }
        result
    }

    /**
     * 会话关闭时调用，用于清理资源
     *
     * @param sessionId 唯一会话标识符
     */
    public func sessionClosed(sessionId: String): Unit {
        synchronized(_storeLock) {
            _events.remove(sessionId)
        }
    }

    /**
     * 获取特定会话和流存储的事件数量
     *
     * @param sessionId 唯一会话标识符
     * @param streamId 唯一流标识符
     * @return 存储的事件数量
     */
    public func getEventCount(sessionId: String, streamId: String): Int64 {
        var count: Int64 = 0
        synchronized(_storeLock) {
            count = match (_events.get(sessionId)) {
                case None => 0
                case Some(sessionEvents) => match (sessionEvents.get(streamId)) {
                    case None => 0
                    case Some(streamEvents) => streamEvents.size
                }
            }
        }
        count
    }

    /**
     * 清除所有存储的事件
     */
    public func clear(): Unit {
        synchronized(_storeLock) {
            let iter = _events.iterator()
            while (let Some(it) <- iter.next()) {
                _events.remove(it[0])
            }
        }
    }
}
