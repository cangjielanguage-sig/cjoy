/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.multipart

import std.io.ByteBuffer
import std.fs.{File, Path, Directory, OpenMode, exists, removeIfExists}
import std.collection.HashMap

/**
 * 处理多部分内容的接口
 */
public interface JoyMultiPartHandler {
    /**
     * 读取多部分内容时调用
     *
     * @param part 正在处理的多部分
     * @param data 当前部分的数据字节
     */
    func onPart(part: JoyMultiPart, data: Array<Byte>): Unit
}

/**
 * 使用函数回调的 MultiPart 处理器实现
 */
public class JoyMultiPartFuncHandler <: JoyMultiPartHandler {
    /**
     * 初始化 JoyMultiPartFuncHandler 的新实例
     *
     * @param handler 处理部分时调用的函数
     */
    public JoyMultiPartFuncHandler(let handler: (JoyMultiPart, Array<Byte>) -> Unit) {}

    /**
     * 读取多部分内容时调用注册的函数回调
     *
     * @param part 正在处理的多部分
     * @param data 当前部分的数据字节
     */
    public func onPart(part: JoyMultiPart, data: Array<Byte>): Unit {
        handler(part, data)
    }
}

/**
 * 基于内存的多部分处理器，用于在内存中缓存部分
 */
class JoyMemoryMultiPartHandler <: JoyMultiPartHandler & Resource {
    // 按 part 的唯一 id 缓存，避免同名 part 共用同一缓冲区
    private let _cache = HashMap<String, ByteBuffer>()
    // 名称到 id 的索引，保留按名称查询的兼容行为
    private let _nameIndex = HashMap<String, String>()
    private var _isClosed = false
    private let _config: JoyMultiPartConfig
    private var _size: Int = 0

    /**
     * 初始化 JoyMemoryMultiPartHandler 的新实例
     *
     * @param config 多部分配置
     */
    init(config: JoyMultiPartConfig) {
        _config = config
    }

    /**
     * 读取多部分内容时调用
     *
     * @param part 正在处理的多部分
     * @param data 当前部分的数据字节
     * @throws MultiPartLimitReachedException 如果达到内存大小限制
     */
    public func onPart(part: JoyMultiPart, data: Array<Byte>): Unit {
        let newSize = _size + data.size
        if (newSize > _config.maxMemSize.value) {
            // 超限请求不得污染后续请求的统计：不累计被拒绝的数据量
            throw MultiPartLimitReachedException("memory size limit reached, ${newSize} > ${_config.maxMemSize.value}")
        }
        _size = newSize

        let key = "${part.id}"
        if (let Some(c) <- _cache.get(key)) {
            c.write(data)
            return
        }

        let buffer = ByteBuffer()
        buffer.write(data)
        part._memoryHandler = this
        _cache.add(key, buffer)
        // 同名 part 只记录第一个，保持按名称查询返回首个 part 的语义
        if (_nameIndex.get(part.name).isNone()) {
            _nameIndex.add(part.name, key)
        }
    }

    /**
     * 根据名称获取部分的内容
     *
     * @param name 部分的名称
     * @return 部分的 ByteBuffer 内容，如果未找到则返回 None
     */
    func getContent(name: String): ?ByteBuffer {
        if (let Some(id) <- _nameIndex.get(name)) {
            return _cache.get(id)
        }
        return None
    }

    /**
     * 根据 part 的唯一标识获取内容
     *
     * @param id part 的唯一标识
     * @return 部分的 ByteBuffer 内容，如果未找到则返回 None
     */
    func getContentById(id: Int): ?ByteBuffer {
        _cache.get("${id}")
    }

    /** 判断处理器是否已关闭 */
    public func isClosed(): Bool {
        _isClosed
    }

    /** 清空缓存并关闭内存处理器 */
    public func close(): Unit {
        if (_isClosed) {
            return
        }
        for ((k, v) in _cache) {
            v.clear()
        }
        _cache.clear()
        _nameIndex.clear()
        _isClosed = true
    }
}

/**
 * 基于磁盘的多部分处理器，用于将部分保存到临时文件
 */
class JoyDiskMultiPartHandler <: JoyMultiPartHandler & Resource {
    // 按 part 的唯一 id 缓存文件，避免同名 part 追加到同一文件
    private let _cache = HashMap<String, File>()
    // 名称到 id 的索引，保留按名称查询的兼容行为
    private let _nameIndex = HashMap<String, String>()
    private var _isClosed = false
    private let _config: JoyMultiPartConfig
    private let _tempPath: Path
    // 按 part 的唯一 id 统计大小，maxFileSize 限制的是单个部分而不是全部文件总量
    private let _sizes = HashMap<String, Int>()
    private var _nextFileId: Int = 0

    /**
     * 初始化 JoyDiskMultiPartHandler 的新实例
     *
     * @param config 多部分配置
     */
    init(config: JoyMultiPartConfig) {
        _config = config
        _tempPath = Path(_config.fileCacheDir).normalize()
        if (!exists(_tempPath)) {
            Directory.create(_tempPath, recursive: true)
        }
    }

    /**
     * 读取多部分内容时调用
     *
     * @param part 正在处理的多部分
     * @param data 当前部分的数据字节
     * @throws MultiPartLimitReachedException 如果达到文件大小限制
     */
    public func onPart(part: JoyMultiPart, data: Array<Byte>): Unit {
        let key = "${part.id}"
        let size = (_sizes.get(key) ?? 0) + data.size
        if (size > _config.maxFileSize.value) {
            throw MultiPartLimitReachedException("file size limit reached, ${size} > ${_config.maxFileSize.value}")
        }
        _sizes[key] = size

        if (let Some(f) <- _cache.get(key)) {
            f.write(data)
            f.flush()
            return
        }

        let fileName = _tempPath.join("${_nextFileId}_${safeFileName(part.fileName)}")
        _nextFileId++
        let file = File(fileName, OpenMode.Write)
        try {
            file.write(data)
            file.flush()
            part._diskHandler = this
            _cache.add(key, file)
            // 同名 part 只记录第一个，保持按名称查询返回首个 part 的语义
            if (_nameIndex.get(part.name).isNone()) {
                _nameIndex.add(part.name, key)
            }
        } catch (e: Exception) {
            file.close()
            _sizes.remove(key)
            removeIfExists(fileName, recursive: false)
            throw e
        }
    }

    /**
     * 仅保留文件名部分，防止客户端通过 filename 越出缓存目录
     */
    private func safeFileName(name: String): String {
        var value = name
        if (let Some(idx) <- value.lastIndexOf("/")) {
            value = value[idx + 1..value.size]
        }
        if (let Some(idx) <- value.lastIndexOf("\\")) {
            value = value[idx + 1..value.size]
        }
        if (value.isEmpty() || value == "." || value == "..") {
            return "part"
        }
        value
    }

    /**
     * 根据名称获取部分的文件引用
     *
     * @param name 部分的名称
     * @return File 引用，如果未找到则返回 None
     */
    func getFile(name: String): ?File {
        if (let Some(id) <- _nameIndex.get(name)) {
            return _cache.get(id)
        }
        return None
    }

    /**
     * 根据 part 的唯一标识获取文件引用
     *
     * @param id part 的唯一标识
     * @return File 引用，如果未找到则返回 None
     */
    func getFileById(id: Int): ?File {
        _cache.get("${id}")
    }

    /** 判断处理器是否已关闭 */
    public func isClosed(): Bool {
        _isClosed
    }

    /** 关闭并删除所有缓存的临时文件 */
    public func close(): Unit {
        if (_isClosed) {
            return
        }
        for ((k, v) in _cache) {
            if (!v.isClosed()) {
                v.close()
            }
            removeIfExists(v.info.path, recursive: false)
        }
        _cache.clear()
        _nameIndex.clear()
        _sizes.clear()
        _isClosed = true
    }
}
