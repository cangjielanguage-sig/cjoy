/*
 * Copyright (c) 2026 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 *
 */

package cjoy.framework.fs

import stdx.net.http.{HttpStatusCode}
import cjoy.framework.api.{JoyRequestHandler, JoyConfig, JoyContext}
import std.fs.{Path, FileInfo, exists, canonicalize}
import cjoy.log.macros.*


/**
 * 用于服务单个文件的 JoyRequestHandler
 */
public class JoyFileServeHandler <: JoyRequestHandler {
    private let _filePath: String

    /**
     * 创建新的 JoyFileServeHandler 实例
     *
     * @param filePath 要服务的文件路径
     */
    public init(filePath: String) {
        this._filePath = filePath
    }

    /**
     * 处理服务文件的请求
     *
     * @param ctx JoyContext 实例
     */
    public func handle(ctx: JoyContext): Unit {
        JoyFileServer.serveFile(ctx, Path(_filePath))
    }
}

/**
 * 用于服务文件系统目录的 JoyRequestHandler
 */
public class JoyFileSystemServeHandler <: JoyRequestHandler {
    private let _root: Path
    private let _config: JoyConfig

    /**
     * 创建新的 JoyFileSystemServeHandler 实例
     *
     * @param root 要服务的文件系统根路径
     * @param confg JoyConfig 实例
     */
    public init(root: Path, config: JoyConfig) {
        this._root = root
        this._config = config
    }

    /**
     * 处理文件系统请求
     *
     * @param ctx JoyContext 实例
     */
    public func handle(ctx: JoyContext): Unit {
        let pathOpt = ctx.getParam("*")
        if (let Some(path) <- pathOpt) {
            serves(ctx, path)
        } else {
            _config.notFoundHandler.handle(ctx)
        }
    }

    private func serves(ctx: JoyContext, path: String): Unit {
        if (path.contains("..")) {
            @JoyLogWarn("url path contain `..`, path=${path}")
            ctx.status(HttpStatusCode.STATUS_BAD_REQUEST)
            return
        }

        let filePath = _root.join(path).normalize()
        if (!exists(filePath)) {
            _config.notFoundHandler.handle(ctx)
            return
        }

        // normalize 不解析符号链接，必须 realpath 后才能判断是否越出根目录
        let realPath = canonicalize(filePath)
        if (!isWithinRoot(_root, realPath)) {
            @JoyLogWarn("forbidden to donwnload file ${filePath}")
            ctx.status(HttpStatusCode.STATUS_FORBIDDEN)
            return
        }

        let fi = FileInfo(realPath)
        if (fi.isDirectory() || fi.isHidden() || !fi.canRead()) {
            @JoyLogWarn("forbidden to donwnload file ${filePath}")
            ctx.status(HttpStatusCode.STATUS_FORBIDDEN)
            return
        }

        JoyFileServer.serveFile(ctx, realPath)
    }

    /**
     * 判断路径是否位于根目录之内（跨平台，不依赖路径分隔符）。
     * 通过逐级比较 Path 的父目录，避免 Windows 的反斜杠与 POSIX 斜杠差异。
     *
     * @param root 文件服务根目录
     * @param path 已 canonicalize 的目标路径
     * @return 位于根目录内（含根目录自身）返回 true
     */
    private func isWithinRoot(root: Path, path: Path): Bool {
        let realRoot = canonicalize(root)
        var current = path
        var found = false
        while (!found) {
            if (current == realRoot) {
                found = true
                break
            }
            let parent = current.parent
            if (parent == current) {
                break
            }
            current = parent
        }
        found
    }
}
