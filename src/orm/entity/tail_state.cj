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
import cjoy.orm.sql.{Expr, LockType}

// 条件 lambda 执行前后尾子句与行锁的状态快照，用于隔离 lambda 的副作用。
internal class TailState {
    internal let groupBy: Array<Expr>
    internal let having: Array<Expr>
    internal let orders: Array<Expr>
    internal let limit: ?Int64
    internal let offset: ?Int64
    internal let lock: ?LockType

    internal init(groupBy: Array<Expr>, having: Array<Expr>, orders: Array<Expr>,
        limit: ?Int64, offset: ?Int64, lock: ?LockType) {
        this.groupBy = groupBy
        this.having = having
        this.orders = orders
        this.limit = limit
        this.offset = offset
        this.lock = lock
    }
}

// 把快照中的数组还原为可变列表
internal func toExprList(items: Array<Expr>): ArrayList<Expr> {
    let result = ArrayList<Expr>()
    for (item in items) {
        result.add(item)
    }
    result
}
