/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.framework.fs

import std.fs.Path
import cjoy.framework.api.JoyContext

/**
 * 将文件作为附件下载（兼容旧版 API）
 *
 * 新代码请使用 `JoyContext.attachment(filePath)`。
 *
 * @param ctx joy 上下文
 * @param filePath 要下载的文件路径
 */
public func downloadAttachment(ctx: JoyContext, filePath: Path): Unit {
    ctx.attachment(filePath.toString())
}
