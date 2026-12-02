/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.orm.entity

import std.collection.ArrayList
import cjoy.orm.sql.SqlValue

/**
 * 查询结果映射器。
 *
 * 每个结果行通过静态 [newInstance] 创建 R 实例，
 * 再在该实例上按选中列依次调用 [bind] 写入字段值。
 * 结果类型 R 可以是任意自定义类型，不限于 TableEntity。
 */
public interface ResultMapper<R> {
    /**
     * 创建新的结果实例
     *
     * @return 新的 R 实例
     */
    static func newInstance(): R

    /**
     * 绑定一个列值到当前结果实例
     *
     * @param col 当前列定义
     * @param value 当前列的值
     */
    mut func bind(col: Column, value: Any): Unit
}

/**
 * 实体表元数据接口。
 *
 * T 为实体自身类型，各静态方法是 [QuerySpec] 等 SQL 构造器获取表结构信息的入口。
 * 本接口继承 [ResultMapper]，因此实体也可作为自定义映射结果使用。
 */
public interface TableEntity<T> <: ResultMapper<T> {
    /** 获取表名 */
    static func getTableName(): String

    /** 获取模式名，没有模式时返回空字符串 */
    static func getSchema(): String

    /** 获取主键列 */
    static func getPrimaryKeys(): Array<Column>

    /** 获取所有列 */
    static func getColumns(): Array<Column>

    /**
     * 把查询结果当前行中的一个列值绑定到当前实体实例。
     *
     * 默认实现不做处理，实体可覆写本方法按列完成字段赋值。
     *
     * @param col 当前列定义
     * @param value 当前列的值
     */
    mut func bind(col: Column, value: Any): Unit {
        // 默认不做绑定，由具体实体覆写
    }

    /**
     * 读取当前实体中某列的值。
     *
     * 默认返回 NULL，实体可覆写本方法提供字段值。
     *
     * @param column 列定义
     * @return 绑定的 SQL 值
     */
    func value(column: Column): SqlValue {
        SqlValue.Null
    }
}

/**
 * 实体列定义。
 *
 * name 为实体字段名，[snakeCaseName] 与 [constCaseName] 生成对应的 SQL 列名风格。
 */
public class Column {
    /** 实体字段名 */
    public let name: String
    /** 所属表名或表别名，空字符串表示实体自身表 */
    public let table: String
    /** 表别名，空字符串时采用 table */
    public let tableAlias: String
    /** 是否参与默认查询列 */
    public let select: Bool
    /** 是否为主键列 */
    public let primaryKey: Bool
    /** 是否允许为 NULL */
    public let nullable: Bool
    private let _snakeCaseName: String
    private let _constCaseName: String

    /**
     * 创建列定义
     *
     * @param name 字段名
     * @param table 所属表名或表别名
     * @param tableAlias 表别名
     * @param select 是否参与默认查询列
     * @param primaryKey 是否为主键列
     * @param nullable 是否允许 NULL
     */
    public init(name: String, table!: String = "", tableAlias!: String = "",
        select!: Bool = true, primaryKey!: Bool = false, nullable!: Bool = false) {
        this.name = name
        this.table = table
        this.tableAlias = tableAlias
        this.select = select
        this.primaryKey = primaryKey
        this.nullable = nullable
        this._snakeCaseName = joinWords(name, false)
        this._constCaseName = joinWords(name, true)
    }

    /** snake_case 形式的列名，构造时计算一次 */
    public prop snakeCaseName: String {
        get() {
            _snakeCaseName
        }
    }

    /** UPPER_SNAKE_CASE 形式的列名，构造时计算一次 */
    public prop constCaseName: String {
        get() {
            _constCaseName
        }
    }
}

// 把字段名按大小写与分隔符拆分为单词
private func splitWords(name: String): Array<String> {
    let result = ArrayList<String>()
    let runes = name.toRuneArray()
    var current = StringBuilder()
    func flush(): Unit {
        if (current.size > 0) {
            result.add(current.toString())
            current = StringBuilder()
        }
    }
    for (i in 0..runes.size) {
        let rune = runes[i]
        if (rune == r'_' || rune == r'-' || rune == r' ') {
            flush()
        } else if (rune.isAsciiUpperCase()) {
            let prevLowerOrDigit = i > 0 && (runes[i - 1].isAsciiLowerCase() || runes[i - 1].isAsciiNumber())
            let prevUpper = i > 0 && runes[i - 1].isAsciiUpperCase()
            let nextLower = i + 1 < runes.size && runes[i + 1].isAsciiLowerCase()
            let acronym = prevUpper && nextLower
            if (prevLowerOrDigit || acronym) {
                flush()
            }
            current.append(rune.toAsciiLowerCase())
        } else {
            current.append(rune.toAsciiLowerCase())
        }
    }
    flush()
    result.toArray()
}

// 按指定大小写拼接单词
private func joinWords(name: String, upper: Bool): String {
    let words = splitWords(name)
    let builder = StringBuilder()
    for (i in 0..words.size) {
        if (i > 0) {
            builder.append("_")
        }
        let text = if (upper) { words[i].toAsciiUpper() } else { words[i] }
        builder.append(text)
    }
    builder.toString()
}
