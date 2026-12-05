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

import std.database.sql.{SqlException, Transaction as SqlTransaction}
import cjoy.log.macros.*

/**
 * 事务对象，包装 std.database.sql 的事务并绑定当前会话。
 *
 * 推荐通过 [withTx] 执行业务逻辑：正常结束时提交，抛出异常时回滚。
 */
public class Transaction <: Resource {
    private let _session: Session
    private let _delegate: SqlTransaction
    private var _active: Bool = false
    private var _started: Bool = false

    internal init(session: Session, delegate: SqlTransaction) {
        this._session = session
        this._delegate = delegate
    }

    /**
     * 开启事务，重复开启会抛出异常；已结束的事务对象不可再次开启
     */
    public func begin(): Unit {
        if (_started) {
            throw SqlException("Transaction has already been started")
        }
        _delegate.begin()
        _started = true
        _active = true
        @JoyLogDebug("[ORM] transaction begin")
    }

    /**
     * 提交事务
     */
    public func commit(): Unit {
        ensureActive()
        _delegate.commit()
        _active = false
        @JoyLogDebug("[ORM] transaction commit")
    }

    /**
     * 回滚事务
     */
    public func rollback(): Unit {
        ensureActive()
        _delegate.rollback()
        _active = false
        @JoyLogDebug("[ORM] transaction rollback")
    }

    /**
     * 在事务中执行业务逻辑。
     *
     * 业务函数接收当前会话；正常返回时提交并返回其结果，
     * 业务函数或提交失败时回滚并抛出异常。
     *
     * @param body 事务内执行的业务逻辑
     * @return 业务逻辑返回值
     */
    public func withTx<T>(body: (Session) -> T): T {
        begin()
        var completed = false
        try {
            let result = body(_session)
            commit()
            completed = true
            return result
        } finally {
            if (!completed && _active) {
                safeRollback()
            }
        }
    }

    /** 事务是否已结束（未开启、已提交或已回滚） */
    public func isClosed(): Bool {
        !_active
    }

    /** 关闭事务，尚未结束时执行回滚 */
    public func close(): Unit {
        if (_active) {
            safeRollback()
        }
    }

    // 确保事务处于进行中状态
    private func ensureActive(): Unit {
        if (!_active) {
            throw SqlException("Transaction is not active or has already ended")
        }
    }

    // 清理场景下的回滚，不覆盖业务逻辑抛出的异常
    private func safeRollback(): Unit {
        @JoyLogDebug("[ORM] transaction rollback on cleanup")
        try {
            _delegate.rollback()
        } catch (_: Exception) {
            // 回滚失败时保持原有异常
        }
        _active = false
    }
}
