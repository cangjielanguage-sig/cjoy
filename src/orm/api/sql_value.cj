/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.orm.api

/**
 * SQL 绑定参数值。
 *
 * [Value] 承载任意仓颉值，由 std.database.sql 的 Statement.set 转换为数据库类型；
 * [Null] 表示数据库 NULL，调用 Statement.setNull。
 */
public enum SqlValue {
    /** 数据库 NULL 值 */
    | Null
    /** 普通参数值 */
    | Value(Any)
}
