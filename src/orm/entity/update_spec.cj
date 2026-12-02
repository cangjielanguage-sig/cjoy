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
import cjoy.orm.sql.{Clause, Expr, Session, SqlStmt}

/**
 * 实体更新构造器。
 *
 * [update] 用实体字段生成 SET 与主键条件；
 * [set] 与过滤方法配合 [execute] 可手工指定更新内容。
 */
public class UpdateSpec<T> <: FilterSpec<T, UpdateSpec<T>> where T <: TableEntity<T> {
    private var _sets: ArrayList<(String, Expr)> = ArrayList<(String, Expr)>()

    /** 创建更新构造器
     *
     * @param session 数据库会话
     */
    public init(session: Session) {
        super(session)
    }

    /**
     * 设置要更新的列值
     *
     * @param col 列
     * @param value 新值
     * @param condition 为 false 时忽略该设置
     * @return 当前构造器
     */
    public func set(col: Column, value: Any, condition!: Bool = true): UpdateSpec<T> {
        if (condition) {
            _sets.add((columnName(col), valueExpr(value)))
        }
        this
    }

    /**
     * 批量设置要更新的列值
     *
     * @param items 列与值的数组
     * @param condition 为 false 时忽略全部设置
     * @return 当前构造器
     */
    public func set(items: Array<(Column, Any)>, condition!: Bool = true): UpdateSpec<T> {
        if (condition) {
            for ((column, value) in items) {
                _sets.add((columnName(column), valueExpr(value)))
            }
        }
        this
    }

    /**
     * 设置列自增，生成 `col = col + value`
     *
     * @param col 列
     * @param value 增量
     * @param condition 为 false 时忽略该设置
     * @return 当前构造器
     */
    public func setIncrBy(col: Column, value: Any, condition!: Bool = true): UpdateSpec<T> {
        if (condition) {
            _sets.add((columnName(col), Expr.Add(columnExpr(col), valueExpr(value))))
        }
        this
    }

    /**
     * 设置列自减，生成 `col = col - value`
     *
     * @param col 列
     * @param value 减量
     * @param condition 为 false 时忽略该设置
     * @return 当前构造器
     */
    public func setDecrBy(col: Column, value: Any, condition!: Bool = true): UpdateSpec<T> {
        if (condition) {
            _sets.add((columnName(col), Expr.Sub(columnExpr(col), valueExpr(value))))
        }
        this
    }

    /**
     * 用实体字段更新记录。
     *
     * 未调用 [set] 时按实体非主键列生成 SET；
     * 未设置过滤条件时按主键生成 WHERE。
     *
     * @param entity 实体实例
     * @return 受影响行数
     */
    public func update(entity: T): Int64 {
        if (_sets.isEmpty()) {
            for (item in assignments(entity)) {
                _sets.add(item)
            }
        }
        if (!hasConditions()) {
            for (condition in primaryKeyConditions(entity)) {
                _conditions.add(condition)
            }
        }
        execute()
    }

    /**
     * 执行当前更新语句
     *
     * @return 受影响行数
     */
    public func execute(): Int64 {
        if (_sets.isEmpty()) {
            throw SqlException("No columns to update")
        }
        let clauses = ArrayList<Clause>()
        clauses.add(Clause.Update(tableRef()))
        clauses.add(Clause.Set(_sets.toArray()))
        if (hasConditions()) {
            clauses.add(Clause.Where(_conditions.toArray()))
        }
        _session.update(SqlStmt(clauses.toArray())).rowCount
    }

    // 由实体非主键列生成赋值列表
    private func assignments(entity: T): Array<(String, Expr)> {
        let keys = T.getPrimaryKeys()
        let result = ArrayList<(String, Expr)>()
        for (column in T.getColumns()) {
            var primary = false
            for (key in keys) {
                if (key.name == column.name) {
                    primary = true
                }
            }
            if (!primary) {
                result.add((columnName(column), valueExpr(entity.value(column))))
            }
        }
        result.toArray()
    }

}
