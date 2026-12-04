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
 * MariaDB 方言。
 *
 * MariaDB 兼容 MySQL 的 `?` 占位符、反引号标识符与 `LIMIT offset, limit` 分页语法。
 */
public class MariadbDialect <: BasicDialect {
    /** 创建 MariaDB 方言，驱动名默认为 mariadb */
    public init() {
        super("mariadb")
    }

    /**
     * 创建 MariaDB 方言
     *
     * @param driver 驱动名称
     */
    public init(driver: String) {
        super("mariadb", driver: driver)
    }

    /** 使用反引号引用标识符 */
    public override func quoteIdentifier(identifier: String): String {
        quoteName(identifier, "`")
    }

    /** 反引号标识符内的 `?` 不做改写 */
    public override func quoteRunes(): Array<Rune> {
        [r'\'', r'"', r'`']
    }

    /** MariaDB 字符串字面量支持反斜杠转义 */
    public override func backslashEscapes(): Bool {
        true
    }

    /** 生成 MariaDB 风格的分页子句 */
    public override func pagination(limit: ?Int64, offset: ?Int64): String {
        match (limit) {
            case Some(count) =>
                match (offset) {
                    case Some(skip) => "LIMIT ${skip}, ${count}"
                    case None => "LIMIT ${count}"
                }
            case None =>
                match (offset) {
                    case Some(skip) => "LIMIT ${Int64.Max} OFFSET ${skip}"
                    case None => ""
                }
        }
    }

    /** MariaDB 共享锁使用 LOCK IN SHARE MODE，而非 FOR SHARE */
    public override func lockClause(kind: LockType): ?String {
        match (kind) {
            case LockType.Update => "FOR UPDATE"
            case LockType.Share => "LOCK IN SHARE MODE"
        }
    }
}
