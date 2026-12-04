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

import std.collection.ArrayList

/**
 * 排序方向
 */
public enum OrderDirection {
    /** 升序 */
    Asc
    /** 降序 */
    | Desc
}

/**
 * SQL 表达式。
 *
 * 表达式可嵌套组合，用于构建 WHERE 条件、SELECT 列、排序与赋值。
 * [Value] 会被收集为绑定参数，[Column] 与别名按方言引用。
 */
public enum Expr {
    /** 列名，支持 `schema.table.column` 形式 */
    Column(String)
    /** 绑定参数，承载任意值；`()` 表示数据库 NULL */
    | Value(Any)
    /** 原样输出的 SQL 片段，调用方需保证安全 */
    | Raw(String)
    /** 通配符 `*` */
    | Star
    /** 别名，例如 `column AS alias` */
    | As(Expr, String)
    /** 相等 */
    | Eq(Expr, Expr)
    /** 不相等 */
    | Ne(Expr, Expr)
    /** 小于 */
    | Lt(Expr, Expr)
    /** 小于等于 */
    | Le(Expr, Expr)
    /** 大于 */
    | Gt(Expr, Expr)
    /** 大于等于 */
    | Ge(Expr, Expr)
    /** 模糊匹配 */
    | Like(Expr, Expr)
    /** 加法，用于自增赋值 */
    | Add(Expr, Expr)
    /** 减法，用于自减赋值 */
    | Sub(Expr, Expr)
    /** 属于列表，列表为空时渲染为恒假条件 `1 = 0` */
    | In(Expr, Array<Expr>)
    /** 为 NULL */
    | IsNull(Expr)
    /** 不为 NULL */
    | IsNotNull(Expr)
    /** 范围条件，target BETWEEN lower AND upper */
    | Range(Expr, Expr, Expr)
    /** 逻辑与，条件之间以 AND 连接 */
    | And(Array<Expr>)
    /** 逻辑或，条件之间以 OR 连接 */
    | Or(Array<Expr>)
    /** 逻辑非 */
    | Not(Expr)
    /** 排序表达式，例如 `column DESC` */
    | Ordered(Expr, OrderDirection)
    /** 函数调用，例如 `COUNT(*)` */
    | Call(String, Array<Expr>)
}

/** JOIN 类型，决定关联子句的关键字。 */
public enum JoinType {
    /** 内连接：INNER JOIN */
    | Inner
    /** 左外连接：LEFT JOIN */
    | Left
    /** 右外连接：RIGHT JOIN */
    | Right
    /** 全外连接：FULL JOIN */
    | Full
    /** 交叉连接：CROSS JOIN */
    | Cross
}

/**
 * SQL 子句。
 *
 * 按数组顺序追加到 [SqlStmt] 中，最终拼装为完整 SQL。
 * [Select] / [From] / [Where] 构成查询；[Insert] / [Update] / [Set] / [Values] 构成写入。
 */
public enum Clause {
    /** SELECT 列列表 */
    Select(Array<Expr>)
    /** FROM 表名 */
    | From(String)
    /** FROM 子查询，子查询的绑定参数按出现顺序并入外层语句 */
    | FromSelect(SqlStmt)
    /** JOIN 表名与关联条件 */
    | Join(String, Expr)
    /** 指定类型的 JOIN：表名、关联条件与连接类型 */
    | TypedJoin(String, Expr, JoinType)
    /** WHERE 条件，多个条件以 AND 连接 */
    | Where(Array<Expr>)
    /** GROUP BY 列列表 */
    | GroupBy(Array<Expr>)
    /** HAVING 条件 */
    | Having(Array<Expr>)
    /** ORDER BY 排序表达式 */
    | OrderBy(Array<Expr>)
    /** LIMIT 行数，由方言在语句末尾统一渲染 */
    | Limit(Int64)
    /** OFFSET 偏移量，由方言在语句末尾统一渲染 */
    | Offset(Int64)
    /** 行锁子句，由方言决定关键字，在分页之后渲染 */
    | Lock(String)
    /** INSERT INTO 表名 */
    | Insert(String)
    /** INSERT 列名列表 */
    | Columns(Array<String>)
    /** UPDATE 表名 */
    | Update(String)
    /** DELETE */
    | Delete
    /** SET 赋值列表 */
    | Set(Array<(String, Expr)>)
    /** VALUES 数据行 */
    | Values(Array<Array<Expr>>)
}

// SQL 构建器：在渲染表达式时按出现顺序收集绑定参数
private class SqlBuilder {
    private let _dialect: Dialect
    private let _buffer: StringBuilder = StringBuilder()
    private var _params: ArrayList<Any> = ArrayList<Any>()
    private var _limit: ?Int64 = None
    private var _offset: ?Int64 = None
    private var _lock: ?String = None

    init(dialect: Dialect) {
        _dialect = dialect
    }

    // 在语句末尾追加方言分页子句与行锁子句
    func build(): (String, Array<Any>) {
        let page = _dialect.pagination(_limit, _offset)
        if (!page.isEmpty()) {
            if (_buffer.size > 0) {
                _buffer.append(" ")
            }
            _buffer.append(page)
        }
        match (_lock) {
            case Some(text) =>
                if (_buffer.size > 0) {
                    _buffer.append(" ")
                }
                _buffer.append(text)
            case None => ()
        }
        (_buffer.toString(), _params.toArray())
    }

    // 追加一个子句；分页子句仅记录数值，由 build 统一渲染
    func appendClause(clause: Clause): Unit {
        match (clause) {
            case Clause.Limit(count) => _limit = count
            case Clause.Offset(count) => _offset = count
            case Clause.Lock(text) => _lock = text
            case _ =>
                if (_buffer.size > 0) {
                    _buffer.append(" ")
                }
                appendNonPageClause(clause)
        }
    }

    private func appendNonPageClause(clause: Clause): Unit {
        match (clause) {
            case Clause.Select(_) => appendQueryClause(clause)
            case Clause.From(_) => appendQueryClause(clause)
            case Clause.FromSelect(_) => appendQueryClause(clause)
            case Clause.Join(_, _) => appendQueryClause(clause)
            case Clause.TypedJoin(_, _, _) => appendQueryClause(clause)
            case Clause.Where(_) => appendQueryClause(clause)
            case Clause.GroupBy(_) => appendQueryClause(clause)
            case Clause.Having(_) => appendQueryClause(clause)
            case Clause.OrderBy(_) => appendQueryClause(clause)
            case Clause.Lock(_) => ()
            case _ => appendWriteClause(clause)
        }
    }

    // 渲染查询类子句
    private func appendQueryClause(clause: Clause): Unit {
        match (clause) {
            case Clause.Select(items) =>
                _buffer.append("SELECT ")
                appendExprList(items, ", ")
            case Clause.From(table) =>
                _buffer.append("FROM ")
                appendName(table)
            case Clause.FromSelect(inner) =>
                let (text, values) = inner.build(_dialect)
                _buffer.append("FROM (")
                _buffer.append(text)
                _buffer.append(") AS ")
                _buffer.append(_dialect.quoteIdentifier("_c"))
                for (value in values) {
                    _params.add(value)
                }
            case Clause.Join(table, on) =>
                _buffer.append("JOIN ")
                appendName(table)
                _buffer.append(" ON ")
                appendExpr(on)
            case Clause.TypedJoin(table, on, kind) =>
                appendJoinKeyword(kind)
                appendName(table)
                appendJoinOn(kind, on)
            case Clause.Where(items) =>
                _buffer.append("WHERE ")
                appendExprList(items, " AND ")
            case Clause.GroupBy(items) =>
                _buffer.append("GROUP BY ")
                appendExprList(items, ", ")
            case Clause.Having(items) =>
                _buffer.append("HAVING ")
                appendExprList(items, " AND ")
            case Clause.OrderBy(items) =>
                _buffer.append("ORDER BY ")
                appendExprList(items, ", ")
            case _ => ()
        }
    }

    // 追加 JOIN 类型关键字
    private func appendJoinKeyword(kind: JoinType): Unit {
        match (kind) {
            case JoinType.Inner => _buffer.append("INNER JOIN ")
            case JoinType.Left => _buffer.append("LEFT JOIN ")
            case JoinType.Right => _buffer.append("RIGHT JOIN ")
            case JoinType.Full => _buffer.append("FULL JOIN ")
            case JoinType.Cross => _buffer.append("CROSS JOIN ")
        }
    }

    // CROSS JOIN 无 ON 条件，其余类型渲染关联条件
    private func appendJoinOn(kind: JoinType, on: Expr): Unit {
        match (kind) {
            case JoinType.Cross => ()
            case _ =>
                _buffer.append(" ON ")
                appendExpr(on)
        }
    }

    // 渲染写入类子句
    private func appendWriteClause(clause: Clause): Unit {
        match (clause) {
            case Clause.Insert(table) =>
                _buffer.append("INSERT INTO ")
                appendName(table)
            case Clause.Columns(names) => appendColumnNames(names)
            case Clause.Update(table) =>
                _buffer.append("UPDATE ")
                appendName(table)
            case Clause.Delete => _buffer.append("DELETE")
            case Clause.Set(items) =>
                _buffer.append("SET ")
                appendAssignments(items)
            case Clause.Values(rows) => appendValues(rows)
            case _ => ()
        }
    }

    private func appendColumnNames(names: Array<String>): Unit {
        _buffer.append("(")
        for (i in 0..names.size) {
            if (i > 0) {
                _buffer.append(", ")
            }
            appendName(names[i])
        }
        _buffer.append(")")
    }

    private func appendValues(rows: Array<Array<Expr>>): Unit {
        _buffer.append("VALUES ")
        for (i in 0..rows.size) {
            if (i > 0) {
                _buffer.append(", ")
            }
            _buffer.append("(")
            appendExprList(rows[i], ", ")
            _buffer.append(")")
        }
    }

    // 渲染表达式，简单表达式在此处理，其余委托给条件渲染
    private func appendExpr(expr: Expr): Unit {
        match (expr) {
            case Expr.Column(name) => appendName(name)
            case Expr.Value(value) =>
                _buffer.append(_dialect.placeholder(Int64(_params.size)))
                _params.add(value)
            case Expr.Raw(sql) => _buffer.append(sql)
            case Expr.Star => _buffer.append("*")
            case Expr.As(inner, alias) => appendAlias(inner, alias)
            case Expr.And(items) => appendLogical(items, " AND ")
            case Expr.Or(items) => appendLogical(items, " OR ")
            case Expr.Not(inner) =>
                _buffer.append("NOT (")
                appendExpr(inner)
                _buffer.append(")")
            case Expr.Ordered(inner, direction) => appendOrdered(inner, direction)
            case Expr.Call(name, args) => appendCall(name, args)
            case Expr.Add(l, r) => appendBinary(l, r, "+")
            case Expr.Sub(l, r) => appendBinary(l, r, "-")
            case _ => appendPredicate(expr)
        }
    }

    // 渲染比较与范围类条件
    private func appendPredicate(expr: Expr): Unit {
        match (expr) {
            case Expr.Eq(l, r) => appendBinary(l, r, "=")
            case Expr.Ne(l, r) => appendBinary(l, r, "<>")
            case Expr.Lt(l, r) => appendBinary(l, r, "<")
            case Expr.Le(l, r) => appendBinary(l, r, "<=")
            case Expr.Gt(l, r) => appendBinary(l, r, ">")
            case Expr.Ge(l, r) => appendBinary(l, r, ">=")
            case Expr.Like(l, r) => appendBinary(l, r, "LIKE")
            case Expr.In(item, items) =>
                if (items.isEmpty()) {
                    _buffer.append("1 = 0")
                } else {
                    appendExpr(item)
                    _buffer.append(" IN (")
                    appendExprList(items, ", ")
                    _buffer.append(")")
                }
            case Expr.IsNull(inner) =>
                appendExpr(inner)
                _buffer.append(" IS NULL")
            case Expr.IsNotNull(inner) =>
                appendExpr(inner)
                _buffer.append(" IS NOT NULL")
            case Expr.Range(target, lower, upper) =>
                appendExpr(target)
                _buffer.append(" BETWEEN ")
                appendExpr(lower)
                _buffer.append(" AND ")
                appendExpr(upper)
            case _ => ()
        }
    }

    // 按方言引用列名，支持点号分隔的多级名称
    private func appendName(name: String): Unit {
        let parts = name.split(".", removeEmpty: true)
        for (i in 0..parts.size) {
            if (i > 0) {
                _buffer.append(".")
            }
            _buffer.append(_dialect.quoteIdentifier(parts[i]))
        }
    }

    private func appendExprList(items: Array<Expr>, separator: String): Unit {
        for (i in 0..items.size) {
            if (i > 0) {
                _buffer.append(separator)
            }
            appendExpr(items[i])
        }
    }

    private func appendAssignments(items: Array<(String, Expr)>): Unit {
        for (i in 0..items.size) {
            if (i > 0) {
                _buffer.append(", ")
            }
            let (name, value) = items[i]
            appendName(name)
            _buffer.append(" = ")
            appendExpr(value)
        }
    }

    private func appendBinary(l: Expr, r: Expr, op: String): Unit {
        appendExpr(l)
        _buffer.append(" ${op} ")
        appendExpr(r)
    }

    private func appendAlias(inner: Expr, alias: String): Unit {
        appendExpr(inner)
        _buffer.append(" AS ")
        appendName(alias)
    }

    private func appendLogical(items: Array<Expr>, separator: String): Unit {
        if (items.isEmpty()) {
            _buffer.append("1 = 1")
            return
        }
        _buffer.append("(")
        appendExprList(items, separator)
        _buffer.append(")")
    }

    private func appendOrdered(inner: Expr, direction: OrderDirection): Unit {
        appendExpr(inner)
        match (direction) {
            case OrderDirection.Asc => _buffer.append(" ASC")
            case OrderDirection.Desc => _buffer.append(" DESC")
        }
    }

    private func appendCall(name: String, args: Array<Expr>): Unit {
        _buffer.append(name)
        _buffer.append("(")
        appendExprList(args, ", ")
        _buffer.append(")")
    }
}

/**
 * 由 [Clause] 列表构成的可执行 SQL 语句。
 *
 * 表达式中的 [Expr.Value] 会被收集为绑定参数，占位符与分页语法均按方言生成；
 * [Clause.Limit] 与 [Clause.Offset] 由方言的 [Dialect.pagination] 在语句末尾统一渲染。
 */
public class SqlStmt {
    private let _clauses: Array<Clause>

    /**
     * 创建 SQL 语句
     *
     * @param clauses 按顺序排列的子句
     */
    public init(clauses: Array<Clause>) {
        _clauses = clauses
    }

    /**
     * 按方言构建 SQL 文本与绑定参数
     *
     * @param dialect 用于引用标识符的方言
     * @return SQL 文本与按顺序收集的绑定参数
     */
    public func build(dialect: Dialect): (String, Array<Any>) {
        let builder = SqlBuilder(dialect)
        for (clause in _clauses) {
            builder.appendClause(clause)
        }
        return builder.build()
    }

    /**
     * 获取 SQL 文本，占位符为 `?`
     *
     * @param dialect 用于引用标识符的方言
     * @return SQL 文本
     */
    public func sql(dialect: Dialect): String {
        let (text, _) = build(dialect)
        text
    }

    /**
     * 获取绑定参数
     *
     * @param dialect 用于引用标识符的方言
     * @return 按顺序排列的绑定参数
     */
    public func params(dialect: Dialect): Array<Any> {
        let (_, values) = build(dialect)
        values
    }
}
