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

import cjoy.orm.sql.{BasicDialect, Dialect, LockType}

/**
 * SQLite 方言。
 *
 * 使用 `?` 占位符、双引号引用标识符，分页语法为 `LIMIT n OFFSET m`。
 */
public class SqliteDialect <: BasicDialect {
    /** 创建 SQLite 方言，驱动名默认为 sqlite */
    public init() {
        super("sqlite")
    }

    /**
     * 创建 SQLite 方言
     *
     * @param driver 驱动名称
     */
    public init(driver: String) {
        super("sqlite", driver: driver)
    }

    /** 使用双引号引用标识符 */
    public override func quoteIdentifier(identifier: String): String {
        quoteName(identifier, "\"")
    }

    /** SQLite 不支持 SELECT 行锁子句 */
    public override func lockClause(kind: LockType): ?String {
        None
    }
}
