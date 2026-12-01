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
import cjoy.orm.api.{Clause, Expr, Session, SqlStmt}

/**
 * 实体删除构造器。
 *
 * [remove] 与 [batchRemove] 按主键删除；
 * 过滤方法配合 [execute] 按条件删除。
 */
public class RemoveSpec<T> <: FilterSpec<T, RemoveSpec<T>> where T <: TableEntity<T> {
    /** 创建删除构造器
     *
     * @param session 数据库会话
     */
    public init(session: Session) {
        super(session)
    }

    /**
     * 按实体主键删除一条记录
     *
     * @param entity 实体实例
     * @return 受影响行数
     */
    public func remove(entity: T): Int64 {
        for (condition in primaryKeyConditions(entity)) {
            _conditions.add(condition)
        }
        execute()
    }

    /**
     * 按主键批量删除记录
     *
     * @param entities 实体数组
     * @return 受影响行数
     */
    public func batchRemove(entities: Array<T>): Int64 {
        if (entities.isEmpty()) {
            return 0
        }
        let groups = ArrayList<Expr>()
        for (entity in entities) {
            groups.add(Expr.And(primaryKeyConditions(entity)))
        }
        _conditions.add(Expr.Or(groups.toArray()))
        execute()
    }

    /**
     * 按当前过滤条件执行删除
     *
     * @return 受影响行数
     */
    public func execute(): Int64 {
        if (!hasConditions()) {
            throw SqlException("Remove requires at least one condition")
        }
        let clauses = ArrayList<Clause>()
        clauses.add(Clause.Delete)
        clauses.add(Clause.From(tableRef()))
        clauses.add(Clause.Where(_conditions.toArray()))
        _session.update(SqlStmt(clauses.toArray())).rowCount
    }
}
