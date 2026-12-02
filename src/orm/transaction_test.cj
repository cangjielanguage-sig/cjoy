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
import cjoy.orm.sql.{Database, SqlValue}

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
            sess.update("insert into t values (?)", [SqlValue.Value("x")])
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
                sess.update("insert into t values (?)", [SqlValue.Value("x")])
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
}
