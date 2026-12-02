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
import std.database.sql.QueryResult
import cjoy.orm.sql.{Clause, Expr, Session, SqlStmt}

/**
 * 自定义投影查询构造器。
 *
 * 与 [QuerySpec] 不同，本构造器把选中列绑定到自定义结果类型 R，
 * 既可用于多表 JOIN，也可用于单表部分列映射。
 * R 通过 [ResultMapper] 创建并绑定字段值。
 */
public class QueryMapperSpec<T, R> <: FilterSpec<T, QueryMapperSpec<T, R>>
    where T <: TableEntity<T>, R <: ResultMapper<R> {

    private var _selected: Array<Expr> = []
    private var _selectedColumns: Array<Column> = []
    private var _joins: ArrayList<Clause> = ArrayList<Clause>()

    /**
     * 创建投影查询构造器
     *
     * @param session 数据库会话
     */
    public init(session: Session) {
        super(session)
    }

    /**
     * 查询实体 T 中所有允许查询的列
     *
     * @return 当前构造器
     */
    public func select(): QueryMapperSpec<T, R> {
        let columns = ArrayList<Column>()
        for (column in T.getColumns()) {
            if (column.select) {
                columns.add(column)
            }
        }
        _selectedColumns = columns.toArray()
        selectColumns(_selectedColumns)
        this
    }

    /**
     * 查询指定列，可包含其它表的列
     *
     * @param cols 列数组，带 table 或 tableAlias 的列会生成限定名
     * @return 当前构造器
     */
    public func select(cols: Array<Column>): QueryMapperSpec<T, R> {
        _selectedColumns = cols
        selectColumns(cols)
        this
    }

    /**
     * 添加 JOIN 子句，关联条件通过 eq 等方法构造
     *
     * @param table 表名，可带模式名
     * @param body 构造关联条件的函数
     * @return 当前构造器
     */
    public func join(table: String, body: (QueryMapperSpec<T, R>) -> QueryMapperSpec<T, R>): QueryMapperSpec<T, R> {
        let start = _conditions.size
        body(self())
        let on = ArrayList<Expr>()
        for (i in start.._conditions.size) {
            on.add(_conditions[i])
        }
        _conditions.remove(start.._conditions.size)
        let onExpr = if (on.size == 1) { on[0] } else { Expr.And(on.toArray()) }
        _joins.add(Clause.Join(table, onExpr))
        this
    }

    /**
     * 执行查询并返回全部投影结果
     *
     * @return 投影结果数组
     */
    public func all(): Array<R> {
        execute(None)
    }

    /**
     * 执行查询并返回第一条投影结果
     *
     * @return 投影结果，未找到时返回 None
     */
    public func one(): ?R {
        let rows = execute(Some(1))
        if (rows.isEmpty()) { None } else { Some(rows[0]) }
    }

    /**
     * 统计满足条件的记录数，忽略分页与排序设置
     *
     * @return 记录数
     */
    public func count(): Int64 {
        let clauses = ArrayList<Clause>()
        clauses.add(Clause.Select([Expr.Call("COUNT", [Expr.Star])]))
        clauses.add(Clause.From(tableRef()))
        for (item in _joins) {
            clauses.add(item)
        }
        if (hasConditions()) {
            clauses.add(Clause.Where(_conditions.toArray()))
        }
        let result = _session.query(SqlStmt(clauses.toArray()))
        try {
            if (result.next()) { result.get<Int64>(0) } else { 0 }
        } finally {
            result.close()
        }
    }

    // 由列数组生成查询表达式
    private func selectColumns(cols: Array<Column>): Unit {
        let items = ArrayList<Expr>()
        for (column in cols) {
            items.add(columnExpr(column))
        }
        _selected = if (items.isEmpty()) { [Expr.Star] } else { items.toArray() }
    }

    // 构造并执行查询
    private func execute(limit: ?Int64): Array<R> {
        ensureSelected()
        let clauses = ArrayList<Clause>()
        clauses.add(Clause.Select(_selected))
        clauses.add(Clause.From(tableRef()))
        for (item in _joins) {
            clauses.add(item)
        }
        if (hasConditions()) {
            clauses.add(Clause.Where(_conditions.toArray()))
        }
        match (limit) {
            case Some(count) => clauses.add(Clause.Limit(count))
            case None => appendTailClauses(clauses)
        }
        let result = _session.query(SqlStmt(clauses.toArray()))
        try {
            mapRows(result)
        } finally {
            result.close()
        }
    }

    // 未调用 select 时默认查询实体列
    private func ensureSelected(): Unit {
        if (_selected.isEmpty()) {
            select()
        }
    }

    // 按选中列逐行映射为 R
    private func mapRows(result: QueryResult): Array<R> {
        let rows = ArrayList<R>()
        while (result.next()) {
            var row = R.newInstance()
            for (i in 0.._selectedColumns.size) {
                let value = match (result.getOrNull<Any>(Int64(i))) {
                    case Some(v) => v
                    case None => () as Any
                }
                row.bind(_selectedColumns[i], value)
            }
            rows.add(row)
        }
        rows.toArray()
    }
}
