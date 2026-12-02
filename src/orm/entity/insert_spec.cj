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
import cjoy.orm.sql.{Clause, Expr, Session, SqlStmt, SqlValue}

/**
 * 实体插入构造器。
 *
 * 支持单条 [save] 与批量 [batchSave]，字段值由实体的 [TableEntity.value] 提供；
 * 两者返回保存后的实体实例，主键生成器回填的值可在返回值中取得。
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
     * @return 保存后的实体实例，含生成器回填的主键
     */
    public func save(entity: T): T {
        var saved = entity
        let columns = T.getColumns()
        for (column in T.getPrimaryKeys()) {
            if (let Some(id) <- generatedId(saved, column)) {
                saved.setId(column, id)
            }
        }
        let rows = ArrayList<Array<Expr>>()
        rows.add(rowValues(saved, columns))
        insertRows(columns, rows)
        saved
    }

    /**
     * 批量插入实体记录
     *
     * @param entities 实体数组
     * @return 保存后的实体实例数组，含生成器回填的主键
     */
    public func batchSave(entities: Array<T>): Array<T> {
        if (entities.isEmpty()) {
            return []
        }
        let columns = T.getColumns()
        let keys = T.getPrimaryKeys()
        let rows = ArrayList<Array<Expr>>()
        let saved = ArrayList<T>()
        for (i in 0..entities.size) {
            var entity = entities[i]
            for (column in keys) {
                if (let Some(id) <- generatedId(entity, column)) {
                    entity.setId(column, id)
                }
            }
            rows.add(rowValues(entity, columns))
            saved.add(entity)
        }
        insertRows(columns, rows)
        saved.toArray()
    }

    // 生成主键值，不需要生成或未注册生成器时返回 None
    private func generatedId(entity: T, column: Column): ?Any {
        if (column.idGenerator.isEmpty() || hasIdValue(entity, column)) {
            return None
        }
        if (!IdGenerators.contains(column.idGenerator)) {
            return None
        }
        Some(IdGenerators.generate(column.idGenerator))
    }

    // 执行插入语句
    private func insertRows(columns: Array<Column>, rows: ArrayList<Array<Expr>>): Unit {
        let clauses = ArrayList<Clause>()
        clauses.add(Clause.Insert(tableRef()))
        clauses.add(Clause.Columns(columnNames(columns)))
        clauses.add(Clause.Values(rows.toArray()))
        _session.update(SqlStmt(clauses.toArray()))
    }

    // 判断实体主键是否已有值
    private func hasIdValue(entity: T, column: Column): Bool {
        match (entity.value(column)) {
            case SqlValue.Null => false
            case SqlValue.Value(value) => !isEmptyIdValue(value)
        }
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
