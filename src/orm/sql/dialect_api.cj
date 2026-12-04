/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.orm.sql

/**
 * 行锁类型：FOR UPDATE 排他锁与 FOR SHARE 共享锁
 */
public enum LockType {
    /** 排他行锁：FOR UPDATE */
    | Update
    /** 共享行锁：FOR SHARE 或方言等价语法 */
    | Share
}

/**
 * 数据库方言接口。
 *
 * 方言负责屏蔽不同数据库之间的 SQL 语法差异，例如占位符与标识符引用方式。
 * 方言通过 [Database.registerDialect] 注册，名称通常与 URL 协议或驱动名一致。
 */
public interface Dialect {
    /**
     * 方言名称，用于注册与匹配数据库 URL 协议
     */
    prop name: String

    /**
     * 对应的 std.database.sql 驱动名称
     */
    prop driver: String

    /**
     * 引用标识符，避免与数据库关键字冲突
     *
     * @param identifier 标识符
     * @return 引用后的标识符
     */
    func quoteIdentifier(identifier: String): String

    /**
     * 返回第 index 个参数（从 0 开始）的占位符
     *
     * @param index 参数下标，从 0 开始
     * @return 占位符文本
     */
    func placeholder(index: Int64): String

    /**
     * 将 SQL 中的 `?` 占位符改写为当前方言的占位符。
     * 字符串字面量中的 `?` 不会被改写。
     *
     * @param sql 原始 SQL
     * @return 改写后的 SQL
     */
    func rewrite(sql: String): String

    /**
     * 生成方言的分页子句，limit 与 offset 为 None 时表示不限制。
     *
     * 默认实现生成 `LIMIT n OFFSET m`；MySQL 等方言可覆写为 `LIMIT m, n`，
     * Oracle 等方言可覆写为 `OFFSET m ROWS FETCH NEXT n ROWS ONLY`。
     *
     * @param limit 最大返回行数
     * @param offset 跳过的行数
     * @return 分页子句，无分页时返回空字符串
     */
    func pagination(limit: ?Int64, offset: ?Int64): String {
        formatPagination(limit, offset)
    }

    /**
     * 返回方言支持的行锁子句；不支持时返回 None，调用方应据此拒绝行锁请求。
     *
     * MySQL 8.0/PostgreSQL 支持 `FOR SHARE`；MariaDB 仅支持 `LOCK IN SHARE MODE`；
     * SQLite 无行级锁，返回 None。
     *
     * @param kind 行锁类型
     * @return 行锁子句，如 `FOR UPDATE`
     */
    func lockClause(kind: LockType): ?String
}

// 生成标准的 LIMIT / OFFSET 分页子句
private func formatPagination(limit: ?Int64, offset: ?Int64): String {
    let builder = StringBuilder()
    match (limit) {
        case Some(value) => builder.append("LIMIT ${value}")
        case None => ()
    }
    match (offset) {
        case Some(value) =>
            if (builder.size > 0) {
                builder.append(" ")
            }
            builder.append("OFFSET ${value}")
        case None => ()
    }
    builder.toString()
}

// 使用指定引号包裹标识符，并通过双写引号转义
private func quoteEscaped(identifier: String, mark: String): String {
    "${mark}${identifier.replace(mark, "${mark}${mark}")}${mark}"
}

// 判断当前字符是否为该方言认可的引用符
private func isQuoteRune(rune: Rune, quotes: Array<Rune>): Bool {
    for (q in quotes) {
        if (rune == q) {
            return true
        }
    }
    false
}

// 将 SQL 中字符串字面量与引用标识符之外的 `?` 依次替换为方言占位符
private func rewritePlaceholders(sql: String, dialect: Dialect,
    quotes: Array<Rune>, backslashEscapes: Bool): String {
    let builder = StringBuilder()
    let runes = sql.toRuneArray()
    var quoteRune: ?Rune = None
    var index: Int64 = 0
    var i = 0
    while (i < runes.size) {
        let rune = runes[i]
        match (quoteRune) {
            case Some(q) =>
                builder.append(rune)
                if (backslashEscapes && rune == r'\\' && i + 1 < runes.size) {
                    builder.append(runes[i + 1])
                    i += 1
                } else if (rune == q) {
                    if (i + 1 < runes.size && runes[i + 1] == q) {
                        builder.append(runes[i + 1])
                        i += 1
                    } else {
                        quoteRune = None
                    }
                }
            case None =>
                if (isQuoteRune(rune, quotes)) {
                    quoteRune = rune
                    builder.append(rune)
                } else if (rune == r'?') {
                    builder.append(dialect.placeholder(index))
                    index += 1
                } else {
                    builder.append(rune)
                }
        }
        i += 1
    }
    builder.toString()
}

/**
 * 通用方言默认实现，使用 `?` 占位符和双引号标识符。
 *
 * 使用编号占位符（如 PostgreSQL 的 `$1`）的方言可继承本类并覆写 [placeholder]。
 */
public open class BasicDialect <: Dialect {
    private let _name: String
    private let _driver: String

    public prop name: String {
        get() {
            _name
        }
    }

    public prop driver: String {
        get() {
            _driver
        }
    }

    /**
     * 创建方言实例
     *
     * @param name 方言名称
     * @param driver 驱动名称，留空时与 name 相同
     */
    public init(name: String, driver!: String = "") {
        this._name = name
        this._driver = if (driver.isEmpty()) { name } else { driver }
    }

    /** 使用双引号引用标识符，双写内部的引号完成转义 */
    public open func quoteIdentifier(identifier: String): String {
        quoteEscaped(identifier, "\"")
    }

    /** 本方言在 rewrite 时需要跳过的引用符，默认覆盖单引号与双引号 */
    public open func quoteRunes(): Array<Rune> {
        [r'\'', r'"']
    }

    /** 本方言在字符串字面量内是否把反斜杠视为转义符，默认关闭 */
    public open func backslashEscapes(): Bool {
        false
    }

    /** 返回 `?` 占位符 */
    public open func placeholder(index: Int64): String {
        "?"
    }

    /** 将 `?` 改写为方言占位符，跳过引用符内部的内容 */
    public open func rewrite(sql: String): String {
        rewritePlaceholders(sql, this, quoteRunes(), backslashEscapes())
    }

    /** 生成标准 `LIMIT n OFFSET m` 分页子句 */
    public open func pagination(limit: ?Int64, offset: ?Int64): String {
        formatPagination(limit, offset)
    }

    /** 基本方言默认支持 FOR UPDATE 与 FOR SHARE 行锁 */
    public open func lockClause(kind: LockType): ?String {
        match (kind) {
            case LockType.Update => "FOR UPDATE"
            case LockType.Share => "FOR SHARE"
        }
    }
}
