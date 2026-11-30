/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.orm.dialect

import cjoy.orm.api.BasicDialect

/**
 * PostgreSQL 方言。
 *
 * 使用 `$1`、`$2` 等编号占位符、双引号引用标识符，
 * 分页语法为 `LIMIT n OFFSET m`。
 */
public class PostgresDialect <: BasicDialect {
    /** 创建 PostgreSQL 方言，驱动名默认为 postgres */
    public init() {
        super("postgres")
    }

    /**
     * 创建 PostgreSQL 方言
     *
     * @param driver 驱动名称
     */
    public init(driver: String) {
        super("postgres", driver: driver)
    }

    /** 使用双引号引用标识符 */
    public override func quoteIdentifier(identifier: String): String {
        quoteName(identifier, "\"")
    }

    /** 返回 PostgreSQL 风格编号占位符 */
    public override func placeholder(index: Int64): String {
        "$${index + 1}"
    }
}
