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
import cjoy.orm.api.{Clause, Expr, Session, SqlStmt}

/**
 * 实体查询构造器。
 *
 * 通过 [select] 指定列，通过过滤方法构造条件，最后调用 [all] 或 [one] 执行查询。
 */
public class QuerySpec<T> <: FilterSpec<T, QuerySpec<T>> where T <: TableEntity<T> {
    private var _selected: Array<Expr> = []
    private var _selectedColumns: Array<Column> = []

    /** 创建查询构造器
     *
     * @param session 数据库会话
     */
    public init(session: Session) {
        super(session)
    }

    /**
     * 查询实体中所有允许查询的列
     *
     * @return 当前构造器
     */
    public func select(): QuerySpec<T> {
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
     * 查询指定列
     *
     * @param cols 列数组
     * @return 当前构造器
     */
    public func select(cols: Array<Column>): QuerySpec<T> {
        _selectedColumns = cols
        selectColumns(cols)
        this
    }

    // 由列数组生成查询表达式
    private func selectColumns(cols: Array<Column>): Unit {
        let items = ArrayList<Expr>()
        for (column in cols) {
            items.add(columnExpr(column))
        }
        _selected = if (items.isEmpty()) { [Expr.Star] } else { items.toArray() }
    }

    /**
     * 执行查询并返回全部实体
     *
     * @return 实体数组
     */
    public func all(): Array<T> {
        execute(None)
    }

    /**
     * 执行查询并返回第一条记录
     *
     * @return 实体，未找到时返回 None
     */
    public func one(): ?T {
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

    // 构造并执行查询，limit 为 None 时不限制行数
    private func execute(limit: ?Int64): Array<T> {
        ensureSelected()
        let clauses = ArrayList<Clause>()
        clauses.add(Clause.Select(_selected))
        clauses.add(Clause.From(tableRef()))
        if (hasConditions()) {
            clauses.add(Clause.Where(_conditions.toArray()))
        }
        match (limit) {
            case Some(count) => clauses.add(Clause.Limit(count))
            case None => appendTailClauses(clauses)
        }
        let result = _session.query(SqlStmt(clauses.toArray()))
        try {
            bindRows(result)
        } finally {
            result.close()
        }
    }

    // 未调用 select 时默认查询所有列
    private func ensureSelected(): Unit {
        if (_selected.isEmpty()) {
            select()
        }
    }

    // 把结果集逐行绑定为实体
    private func bindRows(result: QueryResult): Array<T> {
        let entities = ArrayList<T>()
        while (result.next()) {
            let entity = T.newInstance()
            bindColumns(entity, result)
            entities.add(entity)
        }
        entities.toArray()
    }

    // 按选中列的顺序把值绑定到实体
    private func bindColumns(entity: T, result: QueryResult): Unit {
        for (i in 0.._selectedColumns.size) {
            let value = match (result.getOrNull<Any>(Int64(i))) {
                case Some(v) => v
                case None => () as Any
            }
            entity.bind(_selectedColumns[i], value)
        }
    }
}
