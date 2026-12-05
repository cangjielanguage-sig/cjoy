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

public import std.database.sql.QueryResult
import std.io.InputStream
import std.math.numeric.Decimal
import std.time.DateTime
import cjoy.utils.snakeCase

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
     * @param result 当前查询结果，按列名从中读取当前行的值
     */
    mut func bind(col: Column, result: QueryResult): Unit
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
     * @param result 当前查询结果，按列名从中读取当前行的值
     */
    mut func bind(col: Column, result: QueryResult): Unit {
        // 默认不做绑定，由具体实体覆写
    }

    /**
     * 读取当前实体中某列的值。
     *
     * 默认返回 `()`（数据库 NULL），实体可覆写本方法提供字段值。
     *
     * @param column 列定义
     * @return 绑定的 SQL 参数值，`()` 表示 NULL
     */
    func value(column: Column): Any {
        ()
    }

    /**
     * 设置主键值，供 IdGenerator 回填。
     *
     * 默认实现不做处理，实体可覆写本方法完成字段赋值。
     *
     * @param column 主键列
     * @param value 生成的主键值
     */
    mut func setId(column: Column, value: Any): Unit {
        // 默认不做处理，由具体实体覆写
    }

    /**
     * 判断主键是否已有有效值，供插入时决定是否调用主键生成器。
     *
     * 默认把 NULL、数值 0、空字符串与 false 视为未赋值。
     * 驱动不支持绑定的类型（如 UInt、BigInt、Rune）视为已赋值，
     * 避免触发生成器后仍无法写入数据库。
     * 主键语义与此不同的实体（例如允许 0 作为合法主键）可覆写本方法。
     *
     * @param column 主键列
     * @return 已有有效值时返回 true
     */
    func hasId(column: Column): Bool {
        !isEmptyIdValue(value(column))
    }
}

/**
 * 在查询结果中按列定义查找当前行的列下标。
 *
 * 依次比较实体字段名、snake_case 名与 UPPER_SNAKE_CASE 名，
 * 兼容 SQL 列使用不同命名风格的场景。
 *
 * @param result 查询结果
 * @param col 列定义
 * @return 列下标，未找到时返回 None
 */
public func columnIndex(result: QueryResult, col: Column): ?Int64 {
    let infos = result.columnInfos
    for (i in 0..infos.size) {
        let name = infos[i].name
        if (name == col.name || name == col.snakeCaseName || name == col.constCaseName) {
            return Some(Int64(i))
        }
    }
    None
}

/**
 * 从查询结果当前行中按列定义读取值。
 *
 * @param result 查询结果
 * @param col 列定义
 * @return 当前行的列值，列不存在或值为 NULL 时返回 Unit
 */
public func columnValue(result: QueryResult, col: Column): Any {
    match (columnIndex(result, col)) {
        case Some(index) =>
            match (result.getOrNull<Any>(index)) {
                case Some(v) => v
                case None => ()
            }
        case None => ()
    }
}

/**
 * 从查询结果当前行中按列定义读取可空值。
 *
 * 与 [columnValue] 不同，本函数能区分「列不存在或值为 NULL」与「取到 Unit 值」。
 *
 * @param result 查询结果
 * @param col 列定义
 * @return 当前行的列值，列不存在或值为 NULL 时返回 None
 */
public func columnValueOrNull(result: QueryResult, col: Column): ?Any {
    match (columnIndex(result, col)) {
        case Some(index) => result.getOrNull<Any>(index)
        case None => None
    }
}

// Option 拆包后递归判断，None 视为未赋值
private func isNoneOrEmpty<T>(value: ?T): Bool {
    match (value) {
        case Some(v) => isEmptyIdValue(v as Any)
        case None => true
    }
}

// 判断主键值是否为空（未赋值）。仅判断驱动支持绑定的类型，
// 其余类型视为已赋值，避免生成主键后仍无法绑定到 Statement。
internal func isEmptyIdValue(value: Any): Bool {
    match (value) {
        case v: ?String => isNoneOrEmpty<String>(v)
        case v: ?Array<Byte> => isNoneOrEmpty<Array<Byte>>(v)
        case v: ?InputStream => isNoneOrEmpty<InputStream>(v)
        case v: ?Bool => isNoneOrEmpty<Bool>(v)
        case v: ?Int8 => isNoneOrEmpty<Int8>(v)
        case v: ?Int16 => isNoneOrEmpty<Int16>(v)
        case v: ?Int32 => isNoneOrEmpty<Int32>(v)
        case v: ?Int64 => isNoneOrEmpty<Int64>(v)
        case v: ?Float32 => isNoneOrEmpty<Float32>(v)
        case v: ?Float64 => isNoneOrEmpty<Float64>(v)
        case v: ?DateTime => isNoneOrEmpty<DateTime>(v)
        case v: ?Duration => isNoneOrEmpty<Duration>(v)
        case v: ?Decimal => isNoneOrEmpty<Decimal>(v)
        case v: Int8 => v == 0
        case v: Int16 => v == 0
        case v: Int32 => v == 0
        case v: Int64 => v == 0
        case v: Float32 => v == 0.0
        case v: Float64 => v == 0.0
        case v: Decimal => v == Decimal(0)
        case v: Bool => !v
        case v: String => v.isEmpty()
        case _: Unit => true
        case _ => false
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
    /** 主键生成器名称，空字符串表示不使用生成器 */
    public let idGenerator: String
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
     * @param idGenerator 主键生成器名称
     */
    public init(name: String, table!: String = "", tableAlias!: String = "",
        select!: Bool = true, primaryKey!: Bool = false, nullable!: Bool = false,
        idGenerator!: String = "") {
        this.name = name
        this.table = table
        this.tableAlias = tableAlias
        this.select = select
        this.primaryKey = primaryKey
        this.nullable = nullable
        this.idGenerator = idGenerator
        this._snakeCaseName = snakeCase(name)
        this._constCaseName = snakeCase(name).toAsciiUpper()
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
