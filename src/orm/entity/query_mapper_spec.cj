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
import cjoy.orm.sql.{Clause, Expr, JoinType, Session, SqlStmt}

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
        joinWith(table, body)
    }

    /**
     * 添加内连接（INNER JOIN）
     *
     * @param table 表名，可带模式名
     * @param body 构造关联条件的函数
     * @return 当前构造器
     */
    public func innerJoin(table: String, body: (QueryMapperSpec<T, R>) -> QueryMapperSpec<T, R>): QueryMapperSpec<T, R> {
        joinWith(JoinType.Inner, table, body)
    }

    /**
     * 添加左外连接（LEFT JOIN）
     *
     * @param table 表名，可带模式名
     * @param body 构造关联条件的函数
     * @return 当前构造器
     */
    public func leftJoin(table: String, body: (QueryMapperSpec<T, R>) -> QueryMapperSpec<T, R>): QueryMapperSpec<T, R> {
        joinWith(JoinType.Left, table, body)
    }

    /**
     * 添加右外连接（RIGHT JOIN）
     *
     * @param table 表名，可带模式名
     * @param body 构造关联条件的函数
     * @return 当前构造器
     */
    public func rightJoin(table: String, body: (QueryMapperSpec<T, R>) -> QueryMapperSpec<T, R>): QueryMapperSpec<T, R> {
        joinWith(JoinType.Right, table, body)
    }

    /**
     * 添加全外连接（FULL JOIN）
     *
     * @param table 表名，可带模式名
     * @param body 构造关联条件的函数
     * @return 当前构造器
     */
    public func fullJoin(table: String, body: (QueryMapperSpec<T, R>) -> QueryMapperSpec<T, R>): QueryMapperSpec<T, R> {
        joinWith(JoinType.Full, table, body)
    }

    /**
     * 添加交叉连接（CROSS JOIN）
     *
     * @param table 表名，可带模式名
     * @param body 构造关联条件的函数（CROSS JOIN 不使用 ON 条件，传入空函数即可）
     * @return 当前构造器
     */
    public func crossJoin(table: String, body: (QueryMapperSpec<T, R>) -> QueryMapperSpec<T, R>): QueryMapperSpec<T, R> {
        joinWith(JoinType.Cross, table, body)
    }

    // 收集 lambda 中的关联条件并生成 JOIN 表达式，lambda 内的尾子句设置不影响外层
    private func joinOn(body: (QueryMapperSpec<T, R>) -> QueryMapperSpec<T, R>): Expr {
        let start = _conditions.size
        let state = snapshotTail()
        body(self())
        let on = ArrayList<Expr>()
        for (i in start.._conditions.size) {
            on.add(_conditions[i])
        }
        _conditions.remove(start.._conditions.size)
        restoreTail(state)
        if (on.size == 1) { on[0] } else { Expr.And(on.toArray()) }
    }

    // 添加普通 JOIN（保持原有 SQL 渲染不变）
    private func joinWith(table: String,
        body: (QueryMapperSpec<T, R>) -> QueryMapperSpec<T, R>): QueryMapperSpec<T, R> {
        _joins.add(Clause.Join(table, joinOn(body)))
        this
    }

    // 按类型添加 JOIN 子句
    private func joinWith(kind: JoinType, table: String,
        body: (QueryMapperSpec<T, R>) -> QueryMapperSpec<T, R>): QueryMapperSpec<T, R> {
        _joins.add(Clause.TypedJoin(table, joinOn(body), kind))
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
     * 统计满足条件的记录数，忽略分页与排序设置；
     * 分组查询按分组数量统计。
     *
     * @return 记录数
     */
    public func count(): Int64 {
        let result = _session.query(countStatement(_joins.toArray()))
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
        appendLimitedTail(clauses, limit)
        appendLockClause(clauses, _session.dialect)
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
            for (col in _selectedColumns) {
                row.bind(col, result)
            }
            rows.add(row)
        }
        rows.toArray()
    }
}
