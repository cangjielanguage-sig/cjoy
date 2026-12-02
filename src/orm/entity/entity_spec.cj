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
import cjoy.orm.sql.{ColumnNameType, Expr, Session, SqlValue}

/**
 * 实体 Spec 公共基类，仅提供表元数据与值转换能力。
 *
 * 不提供过滤条件，供 [InsertSpec] 等无需 WHERE 的构造器继承。
 */
public abstract class EntitySpec<T> where T <: TableEntity<T> {
    /** 当前数据库会话 */
    protected let _session: Session

    protected init(session: Session) {
        _session = session
    }

    // 按会话配置生成列名
    protected func columnName(col: Column): String {
        match (_session.options.columnNameType) {
            case ColumnNameType.Original => col.name
            case ColumnNameType.SnakeCase => col.snakeCaseName
            case ColumnNameType.UpperSnakeCase => col.constCaseName
        }
    }

    // 把列定义转换为 SQL 表达式，表名或表别名作为前缀
    protected func columnExpr(col: Column): Expr {
        let prefix = if (col.tableAlias.isEmpty()) { col.table } else { col.tableAlias }
        let name = columnName(col)
        Expr.Column(if (prefix.isEmpty()) { name } else { "${prefix}.${name}" })
    }

    // 把普通值转换为绑定参数表达式
    protected func valueExpr(value: Any): Expr {
        Expr.Value(SqlValue.Value(value))
    }

    // 把已封装的 SQL 值转换为表达式
    protected func valueExpr(value: SqlValue): Expr {
        Expr.Value(value)
    }

    // 提取列在 SQL 中的名称
    protected func columnNames(cols: Array<Column>): Array<String> {
        let names = ArrayList<String>()
        for (column in cols) {
            names.add(columnName(column))
        }
        names.toArray()
    }

    // 获取带模式名的完整表名
    protected func tableRef(): String {
        let schema = T.getSchema()
        let table = T.getTableName()
        if (schema.isEmpty()) { table } else { "${schema}.${table}" }
    }

    // 由实体主键生成相等条件
    protected func primaryKeyConditions(entity: T): Array<Expr> {
        let keys = T.getPrimaryKeys()
        if (keys.isEmpty()) {
            throw SqlException("Entity has no primary key")
        }
        let result = ArrayList<Expr>()
        for (key in keys) {
            result.add(Expr.Eq(columnExpr(key), valueExpr(entity.value(key))))
        }
        result.toArray()
    }
}
