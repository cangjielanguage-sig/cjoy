/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.orm.dialect

import cjoy.orm.api.Database

// 使用指定引号引用标识符，并通过双写引号进行转义
internal func quoteName(name: String, mark: String): String {
    "${mark}${name.replace(mark, "${mark}${mark}")}${mark}"
}

let _: Unit = Database.registerDialect(SqliteDialect())
let _: Unit = Database.registerDialect(PostgresDialect())
let _: Unit = Database.registerDialect(MysqlDialect())
let _: Unit = Database.registerDialect(MariadbDialect())
