/*
 * Copyright (c) 2026 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.boot

import std.collection.ArrayList
import std.database.sql.SqlOption
import cjoy.context.ServiceContainer
import cjoy.log.macros.*
import cjoy.orm.*

// 把配置中的列名风格字符串转换为枚举，未知值回退到 snake_case
func parseColumnNameType(value: String): ColumnNameType {
    match (value.toAsciiLower()) {
        case "original" => ColumnNameType.Original
        case "snake" | "snakecase" | "snake_case" => ColumnNameType.SnakeCase
        case "upper" | "uppersnakecase" | "upper_snake_case" => ColumnNameType.UpperSnakeCase
        case _ => ColumnNameType.SnakeCase
    }
}

// 组合 driver 与配置中的额外连接参数，driver 字段优先
func createDatasourceParams(cfg: JoyDatasourceProperties): Array<(String, String)> {
    let result = ArrayList<(String, String)>()
    if (!cfg.driver.isEmpty()) {
        result.add((SqlOption.Driver, cfg.driver))
    }
    for ((key, value) in cfg.params) {
        result.add((key, value))
    }
    result.toArray()
}

// 由数据源配置构造连接配置，超时时间按毫秒换算
func createDatasourceOptions(cfg: JoyDatasourceProperties): Options {
    Options(
        user: cfg.user, password: cfg.password,
        maxPoolSize: cfg.maxPoolSize, maxIdleSize: cfg.maxIdleSize,
        connectionTimeout: Duration.millisecond * cfg.connectionTimeout,
        idleTimeout: Duration.millisecond * cfg.idleTimeout,
        maxLifeTime: Duration.millisecond * cfg.maxLifeTime,
        keepaliveTime: Duration.millisecond * cfg.keepaliveTime,
        columnNameType: parseColumnNameType(cfg.columnNameType),
        stripUrlScheme: cfg.stripUrlScheme
    )
}

// 打开配置的数据源并注册到全局服务容器，返回已打开的实例供关闭时使用
func openDatasources(configs: Array<JoyDatasourceProperties>): Array<Database> {
    let databases = ArrayList<Database>()
    for (cfg in configs) {
        if (cfg.name.isEmpty() || cfg.url.isEmpty()) {
            @JoyLogWarn("datasource needs both name and url, skip")
            continue
        }
        let db = Database.open(cfg.url, createDatasourceParams(cfg), createDatasourceOptions(cfg))
        @JoyLogInfo("register datasource ${cfg.name}, url=${cfg.url}")
        ServiceContainer.GLOBAL.addService(cfg.name, db)
        databases.add(db)
    }
    databases.toArray()
}

// 关闭所有已打开的数据源连接池
func closeDatasources(databases: Array<Database>): Unit {
    for (db in databases) {
        db.close()
    }
}
