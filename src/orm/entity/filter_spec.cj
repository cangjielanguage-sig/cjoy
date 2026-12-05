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
import std.database.sql.SqlException
import cjoy.orm.sql.{Clause, Dialect, Expr, LockType, OrderDirection, Session, SqlStmt}

/**
 * 带过滤条件的 Spec 公共基类。
 *
 * T 为实体类型，S 为具体 Spec 类型，使条件方法返回具体 Spec 以支持链式调用。
 */
public abstract class FilterSpec<T, S> <: EntitySpec<T>
    where T <: TableEntity<T>, S <: FilterSpec<T, S> {
    /** 已累积的过滤条件 */
    internal var _conditions: ArrayList<Expr> = ArrayList<Expr>()
    /** GROUP BY 列 */
    internal var _groupBy: Array<Expr> = []
    /** HAVING 条件 */
    internal var _having: ArrayList<Expr> = ArrayList<Expr>()
    /** ORDER BY 表达式 */
    internal var _orders: ArrayList<Expr> = ArrayList<Expr>()
    /** LIMIT 行数 */
    internal var _limit: ?Int64 = None
    /** OFFSET 行数 */
    internal var _offset: ?Int64 = None
    /** 行锁类型 */
    internal var _lock: ?LockType = None

    protected init(session: Session) {
        super(session)
    }

    // 返回具体 Spec 实例
    protected func self(): S {
        (this as S).getOrThrow()
    }

    // 把多个普通值转换为绑定参数表达式
    protected func valueExprs(values: Array<Any>): Array<Expr> {
        let result = ArrayList<Expr>()
        for (value in values) {
            result.add(valueExpr(value))
        }
        result.toArray()
    }

    /** 是否已设置过滤条件 */
    protected func hasConditions(): Bool {
        !_conditions.isEmpty()
    }

    // 保存尾子句与行锁状态，供条件 lambda 隔离副作用
    internal func snapshotTail(): TailState {
        TailState(_groupBy, _having.toArray(), _orders.toArray(), _limit, _offset, _lock)
    }

    // 还原尾子句与行锁状态，使 lambda 内的设置不影响外层查询
    internal func restoreTail(state: TailState): Unit {
        _groupBy = state.groupBy
        _having = toExprList(state.having)
        _orders = toExprList(state.orders)
        _limit = state.limit
        _offset = state.offset
        _lock = state.lock
    }

    /**
     * 添加相等条件
     *
     * @param col 列
     * @param value 比较值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func eq(col: Column, value: Any, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Eq(columnExpr(col), valueExpr(value)))
        }
        self()
    }

    /**
     * 添加列与列相等条件，不产生绑定参数
     *
     * @param col 左侧列
     * @param other 右侧列
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func eq(col: Column, other: Column, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Eq(columnExpr(col), columnExpr(other)))
        }
        self()
    }

    /**
     * 添加不相等条件
     *
     * @param col 列
     * @param value 比较值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func notEq(col: Column, value: Any, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Ne(columnExpr(col), valueExpr(value)))
        }
        self()
    }

    /**
     * 添加小于条件
     *
     * @param col 列
     * @param value 比较值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func lt(col: Column, value: Any, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Lt(columnExpr(col), valueExpr(value)))
        }
        self()
    }

    /**
     * 添加小于等于条件
     *
     * @param col 列
     * @param value 比较值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func le(col: Column, value: Any, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Le(columnExpr(col), valueExpr(value)))
        }
        self()
    }

    /**
     * 添加大于条件
     *
     * @param col 列
     * @param value 比较值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func gt(col: Column, value: Any, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Gt(columnExpr(col), valueExpr(value)))
        }
        self()
    }

    /**
     * 添加大于等于条件
     *
     * @param col 列
     * @param value 比较值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func ge(col: Column, value: Any, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Ge(columnExpr(col), valueExpr(value)))
        }
        self()
    }

    /**
     * 添加 LIKE 条件，匹配模式由调用方提供
     *
     * @param col 列
     * @param value 匹配模式
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func like(col: Column, value: Any, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Like(columnExpr(col), valueExpr(value)))
        }
        self()
    }

    /**
     * 添加左侧通配的 LIKE 条件，生成 `%value`
     *
     * @param col 列
     * @param value 匹配值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func likeLeft(col: Column, value: String, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Like(columnExpr(col), valueExpr("%${value}")))
        }
        self()
    }

    /**
     * 添加右侧通配的 LIKE 条件，生成 `value%`
     *
     * @param col 列
     * @param value 匹配值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func likeRight(col: Column, value: String, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Like(columnExpr(col), valueExpr("${value}%")))
        }
        self()
    }

    /**
     * 添加 NOT LIKE 条件，匹配模式由调用方提供
     *
     * @param col 列
     * @param value 匹配模式
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func notLike(col: Column, value: Any, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Not(Expr.Like(columnExpr(col), valueExpr(value))))
        }
        self()
    }

    /**
     * 添加左侧通配的 NOT LIKE 条件，生成 `%value`
     *
     * @param col 列
     * @param value 匹配值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func notLikeLeft(col: Column, value: String, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Not(Expr.Like(columnExpr(col), valueExpr("%${value}"))))
        }
        self()
    }

    /**
     * 添加右侧通配的 NOT LIKE 条件，生成 `value%`
     *
     * @param col 列
     * @param value 匹配值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func notLikeRight(col: Column, value: String, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Not(Expr.Like(columnExpr(col), valueExpr("${value}%"))))
        }
        self()
    }

    /**
     * 添加 IN 条件
     *
     * @param col 列
     * @param values 候选值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func inValues(col: Column, values: Array<Any>, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.In(columnExpr(col), valueExprs(values)))
        }
        self()
    }

    /**
     * 添加 NOT IN 条件
     *
     * @param col 列
     * @param values 候选值
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func notIn(col: Column, values: Array<Any>, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Not(Expr.In(columnExpr(col), valueExprs(values))))
        }
        self()
    }

    /**
     * 添加 IS NULL 条件
     *
     * @param col 列
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func isNull(col: Column, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.IsNull(columnExpr(col)))
        }
        self()
    }

    /**
     * 添加 IS NOT NULL 条件
     *
     * @param col 列
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func isNotNull(col: Column, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.IsNotNull(columnExpr(col)))
        }
        self()
    }

    /**
     * 添加 BETWEEN 条件
     *
     * @param col 列
     * @param lower 下界
     * @param upper 上界
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func between(col: Column, lower: Any, upper: Any, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Range(columnExpr(col), valueExpr(lower), valueExpr(upper)))
        }
        self()
    }

    /**
     * 添加 NOT BETWEEN 条件
     *
     * @param col 列
     * @param lower 下界
     * @param upper 上界
     * @param condition 为 false 时忽略该条件
     * @return 当前 Spec
     */
    public func notBetween(col: Column, lower: Any, upper: Any, condition!: Bool = true): S {
        if (condition) {
            _conditions.add(Expr.Not(Expr.Range(columnExpr(col), valueExpr(lower), valueExpr(upper))))
        }
        self()
    }

    /**
     * 设置 GROUP BY 列
     *
     * @param cols 分组列
     * @param condition 为 false 时忽略该分组
     * @return 当前 Spec
     */
    public func groupBy(cols: Array<Column>, condition!: Bool = true): S {
        if (condition) {
            let items = ArrayList<Expr>()
            for (column in cols) {
                items.add(columnExpr(column))
            }
            _groupBy = items.toArray()
        }
        self()
    }

    /**
     * 添加 HAVING 条件，lambda 内的条件会作为 HAVING 子句。
     *
     * 多次调用会追加条件；lambda 内设置的分组、排序、分页与行锁会被忽略，
     * 因为本方法只负责收集条件。
     *
     * @param body 构造 HAVING 条件的函数
     * @return 当前 Spec
     */
    public func having(body: (S) -> S): S {
        let start = _conditions.size
        let state = snapshotTail()
        body(self())
        let items = ArrayList<Expr>()
        for (i in start.._conditions.size) {
            items.add(_conditions[i])
        }
        _conditions.remove(start.._conditions.size)
        restoreTail(state)
        for (item in items) {
            _having.add(item)
        }
        self()
    }

    /**
     * 添加 ORDER BY 排序项
     *
     * @param col 排序列
     * @param direction 排序方向
     * @param condition 为 false 时忽略该排序项
     * @return 当前 Spec
     */
    public func orderBy(col: Column, direction!: OrderDirection = OrderDirection.Asc,
        condition!: Bool = true): S {
        if (condition) {
            _orders.add(Expr.Ordered(columnExpr(col), direction))
        }
        self()
    }

    /**
     * 添加升序排序项
     *
     * @param col 排序列
     * @param condition 为 false 时忽略该排序项
     * @return 当前 Spec
     */
    public func orderByAsc(col: Column, condition!: Bool = true): S {
        orderBy(col, direction: OrderDirection.Asc, condition: condition)
    }

    /**
     * 添加降序排序项
     *
     * @param col 排序列
     * @param condition 为 false 时忽略该排序项
     * @return 当前 Spec
     */
    public func orderByDesc(col: Column, condition!: Bool = true): S {
        orderBy(col, direction: OrderDirection.Desc, condition: condition)
    }

    /**
     * 设置 LIMIT 行数
     *
     * @param count 最大返回行数
     * @param condition 为 false 时忽略该分页设置
     * @return 当前 Spec
     */
    public func limit(count: Int64, condition!: Bool = true): S {
        if (condition) {
            _limit = count
        }
        self()
    }

    /**
     * 设置 OFFSET 行数
     *
     * @param count 跳过的行数
     * @param condition 为 false 时忽略该分页设置
     * @return 当前 Spec
     */
    public func offset(count: Int64, condition!: Bool = true): S {
        if (condition) {
            _offset = count
        }
        self()
    }

    /**
     * 设置排他行锁（FOR UPDATE），在事务中使用才有效。
     *
     * 方言不支持行锁时，在生成 SQL 时抛出 SqlException；
     * 行锁子句统一追加在 LIMIT/OFFSET 之后。
     *
     * @return 当前 Spec
     */
    public func forUpdate(): S {
        _lock = LockType.Update
        self()
    }

    /**
     * 设置共享行锁（FOR SHARE / LOCK IN SHARE MODE），在事务中使用才有效。
     *
     * 方言不支持行锁时，在生成 SQL 时抛出 SqlException。
     *
     * @return 当前 Spec
     */
    public func forShare(): S {
        _lock = LockType.Share
        self()
    }

    // 把行锁子句按方言语法追加到语句末尾
    internal func appendLockClause(clauses: ArrayList<Clause>, dialect: Dialect): Unit {
        match (_lock) {
            case Some(kind) =>
                match (dialect.lockClause(kind)) {
                    case Some(text) => clauses.add(Clause.Lock(text))
                    case None => throw SqlException("Dialect '${dialect.name}' does not support row locks")
                }
            case None => ()
        }
    }

    // 把分组、排序与分页子句按 SQL 顺序追加到语句
    internal func appendTailClauses(clauses: ArrayList<Clause>): Unit {
        if (!_groupBy.isEmpty()) {
            clauses.add(Clause.GroupBy(_groupBy))
        }
        if (!_having.isEmpty()) {
            clauses.add(Clause.Having(_having.toArray()))
        }
        if (!_orders.isEmpty()) {
            clauses.add(Clause.OrderBy(_orders.toArray()))
        }
        match (_limit) {
            case Some(count) => clauses.add(Clause.Limit(count))
            case None => ()
        }
        match (_offset) {
            case Some(count) => clauses.add(Clause.Offset(count))
            case None => ()
        }
    }

    // 追加分组/排序/分页；指定 limit 时替换原有 LIMIT 并置于末尾
    internal func appendLimitedTail(clauses: ArrayList<Clause>, limit: ?Int64): Unit {
        let tail = ArrayList<Clause>()
        appendTailClauses(tail)
        for (clause in tail) {
            match (clause) {
                case Clause.Limit(_) =>
                    match (limit) {
                        case None => clauses.add(clause)
                        case Some(_) => ()
                    }
                case _ => clauses.add(clause)
            }
        }
        match (limit) {
            case Some(count) => clauses.add(Clause.Limit(count))
            case None => ()
        }
    }

    // 构造计数语句：分组结果包裹为子查询，避免只统计第一组
    internal func countStatement(joins: Array<Clause>): SqlStmt {
        let countClause = Clause.Select([Expr.Call("COUNT", [Expr.Star])])
        if (_groupBy.isEmpty() && _having.isEmpty()) {
            let clauses = ArrayList<Clause>()
            clauses.add(countClause)
            appendCountBody(clauses, joins)
            return SqlStmt(clauses.toArray())
        }
        let inner = ArrayList<Clause>()
        inner.add(Clause.Select([Expr.Raw("1")]))
        appendCountBody(inner, joins)
        if (!_groupBy.isEmpty()) {
            inner.add(Clause.GroupBy(_groupBy))
        }
        if (!_having.isEmpty()) {
            inner.add(Clause.Having(_having.toArray()))
        }
        SqlStmt([countClause, Clause.FromSelect(SqlStmt(inner.toArray()))])
    }

    // 计数语句的公共部分：FROM、JOIN 与 WHERE，不含排序与分页
    private func appendCountBody(clauses: ArrayList<Clause>, joins: Array<Clause>): Unit {
        clauses.add(Clause.From(tableRef()))
        for (item in joins) {
            clauses.add(item)
        }
        if (hasConditions()) {
            clauses.add(Clause.Where(_conditions.toArray()))
        }
    }

    /**
     * 添加 AND 组合条件，lambda 内的条件会作为一个整体
     *
     * @param body 构造子条件的函数
     * @return 当前 Spec
     */
    public func and(body: (S) -> S): S {
        appendGroup(body, { items: Array<Expr> => Expr.And(items) })
    }

    /**
     * 添加 OR 组合条件，lambda 内的条件会作为一个整体
     *
     * @param body 构造子条件的函数
     * @return 当前 Spec
     */
    public func or(body: (S) -> S): S {
        appendGroup(body, { items: Array<Expr> => Expr.Or(items) })
    }

    // 把 lambda 中新增的条件收集为一个分组表达式，lambda 内的尾子句设置不影响外层
    private func appendGroup(body: (S) -> S, factory: (Array<Expr>) -> Expr): S {
        let start = _conditions.size
        let state = snapshotTail()
        body(self())
        let items = ArrayList<Expr>()
        for (i in start.._conditions.size) {
            items.add(_conditions[i])
        }
        _conditions.remove(start.._conditions.size)
        restoreTail(state)
        _conditions.add(factory(items.toArray()))
        self()
    }
}
