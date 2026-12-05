/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.orm

import std.unittest.testmacro.*
import std.database.sql.SqlException
import cjoy.orm.sql.Database

@Test
public class TransactionTestCaseSuit {
    /**
     * 测试 withTx 正常提交
     */
    @TestCase
    public func testWithTxCommit(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let tx = session.openTransaction()
        @Assert(tx.isClosed())
        let result = tx.withTx<Int64>({ sess =>
            sess.update("insert into t values (?)", ["x"])
            42
        })
        @Assert(result, 42)
        @Assert(FakeDriver.begun)
        @Assert(FakeDriver.committed)
        @Assert(!FakeDriver.rolledBack)
        @Assert(tx.isClosed())
        session.close()
        db.close()
    }

    /**
     * 测试 withTx 业务异常时回滚
     */
    @TestCase
    public func testWithTxRollback(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let tx = session.openTransaction()
        try {
            tx.withTx<Int64>({ sess =>
                sess.update("insert into t values (?)", ["x"])
                throw Exception("boom")
            })
            @Assert(false)
        } catch (e: Exception) {
            @Assert(e.message.contains("boom"))
        }
        @Assert(FakeDriver.begun)
        @Assert(!FakeDriver.committed)
        @Assert(FakeDriver.rolledBack)
        @Assert(tx.isClosed())
        session.close()
        db.close()
    }

    /**
     * 测试手工 begin/commit 流程及重复开启与重复提交的异常
     */
    @TestCase
    public func testManualCommit(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let tx = session.openTransaction()
        tx.begin()
        @Assert(!tx.isClosed())
        @Assert(FakeDriver.begun)
        session.update("insert into t values (?)", ["x"])
        tx.commit()
        @Assert(FakeDriver.committed)
        @Assert(tx.isClosed())
        try {
            tx.begin()
            @Assert(false)
        } catch (e: SqlException) {
            @Assert(e.message.contains("already been started"))
        }
        try {
            tx.commit()
            @Assert(false)
        } catch (e: SqlException) {
            @Assert(e.message.contains("not active"))
        }
        session.close()
        db.close()
    }

    /**
     * 测试手工回滚与 close 时自动回滚
     */
    @TestCase
    public func testManualRollbackAndClose(): Unit {
        FakeDriver.reset()
        let db = Database.open("${TEST_DIALECT}://localhost/testdb")
        let session = db.openSession()
        let first = session.openTransaction()
        first.begin()
        first.rollback()
        @Assert(FakeDriver.rolledBack)
        @Assert(first.isClosed())
        let second = session.openTransaction()
        second.begin()
        second.close()
        @Assert(second.isClosed())
        session.close()
        db.close()
    }
}
