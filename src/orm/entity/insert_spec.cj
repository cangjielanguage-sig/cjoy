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
import cjoy.orm.api.{Clause, Expr, Session, SqlStmt}

/**
 * 实体插入构造器。
 *
 * 支持单条 [save] 与批量 [batchSave]，字段值由实体的 [TableEntity.value] 提供。
 */
public class InsertSpec<T> <: EntitySpec<T> where T <: TableEntity<T> {
    /** 创建插入构造器
     *
     * @param session 数据库会话
     */
    public init(session: Session) {
        super(session)
    }

    /**
     * 插入一条实体记录
     *
     * @param entity 实体实例
     * @return 受影响行数
     */
    public func save(entity: T): Int64 {
        batchSave([entity])
    }

    /**
     * 批量插入实体记录
     *
     * @param entities 实体数组
     * @return 受影响行数
     */
    public func batchSave(entities: Array<T>): Int64 {
        if (entities.isEmpty()) {
            return 0
        }
        let columns = T.getColumns()
        let rows = ArrayList<Array<Expr>>()
        for (entity in entities) {
            rows.add(rowValues(entity, columns))
        }
        let clauses = ArrayList<Clause>()
        clauses.add(Clause.Insert(tableRef()))
        clauses.add(Clause.Columns(columnNames(columns)))
        clauses.add(Clause.Values(rows.toArray()))
        _session.update(SqlStmt(clauses.toArray())).rowCount
    }

    // 读取一条记录的所有列值
    private func rowValues(entity: T, columns: Array<Column>): Array<Expr> {
        let values = ArrayList<Expr>()
        for (column in columns) {
            values.add(valueExpr(entity.value(column)))
        }
        values.toArray()
    }
}
