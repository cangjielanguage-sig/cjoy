/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.fs

import std.fs.{Path, Directory, File, OpenMode, exists, removeIfExists}
import std.unittest.testmacro.*

/**
 * 文件服务器相关回归测试
 */
@Test
public class FileServerRegressionTestCaseSuit {
    private let _base = Path("./test_tmp_fs_fix_verify")

    @BeforeAll
    func setup() {
        removeIfExists(_base, recursive: true)
        Directory.create(_base, recursive: true)
    }

    @AfterAll
    func tearDown() {
        removeIfExists(_base, recursive: true)
    }

    /**
     * 修复 1：嵌套目录列表中的子项链接必须包含完整请求路径
     */
    @TestCase
    public func testDirListChildLinkUsesFullRequestPath() {
        let nested = _base.join("dev_guide")
        if (!exists(nested)) {
            Directory.create(nested, recursive: true)
        }
        let f = File(nested.join("README.md"), OpenMode.Write)
        f.write("read me".toArray())
        f.close()

        let html = JoyFileServer.buildDirList(nested, "/static/dev_guide/")
        @Assert(html.contains("/static/dev_guide/README.md"), true)
        // 父目录链接仍指向上一级目录
        @Assert(html.contains("href=\"/static\">../</a>"), true)
        // 不能错误地指向父目录下的同名文件
        @Assert(html.contains("href=\"/static/README.md\""), false)
    }
}
