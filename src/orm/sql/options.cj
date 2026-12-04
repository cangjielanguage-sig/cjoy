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

import std.collection.ArrayList
import std.database.sql.{PooledDatasource, SqlOption}

/**
 * SQL 中列名的生成风格
 */
public enum ColumnNameType {
    /** 使用实体定义的原始字段名 */
    | Original
    /** 使用 snake_case 列名 */
    | SnakeCase
    /** 使用 UPPER_SNAKE_CASE 列名 */
    | UpperSnakeCase
}

/**
 * 数据库连接与连接池配置。
 *
 * 通过命名参数配置，作为 [Database.open] 的参数传入。
 * 未配置的项使用 std.database.sql.PooledDatasource 的默认值。
 */
public class Options {
    /**
     * 创建连接配置，各参数均可按名称指定。
     *
     * @param user 连接用户名，空字符串表示不设置
     * @param password 连接密码，空字符串表示不设置
     * @param maxPoolSize 连接池最大连接数
     * @param maxIdleSize 连接池最大空闲连接数
     * @param connectionTimeout 获取连接超时时间
     * @param idleTimeout 空闲连接超时时间
     * @param maxLifeTime 连接最大存活时间
     * @param keepaliveTime 空闲连接健康检查周期
     * @param columnNameType SQL 列名生成风格
     * @param stripUrlScheme 是否去掉 URL 协议前缀后再传给驱动 open
     */
    public Options(
        public let user!: String = "",
        public let password!: String = "",
        public let maxPoolSize!: Int32 = 10,
        public let maxIdleSize!: Int32 = 0,
        public let connectionTimeout!: Duration = Duration.second * 30,
        public let idleTimeout!: Duration = Duration.minute * 10,
        public let maxLifeTime!: Duration = Duration.minute * 30,
        public let keepaliveTime!: Duration = Duration.minute,
        public let columnNameType!: ColumnNameType = ColumnNameType.SnakeCase,
        public let stripUrlScheme!: Bool = false
    ) {}

    /** 是否配置了用户名或密码中的任意一项 */
    public func hasCredentials(): Bool {
        !user.isEmpty() || !password.isEmpty()
    }

    /**
     * 生成需要传递给驱动的认证参数
     *
     * @return 用户名与密码参数对，未配置时为空数组
     */
    public func credentials(): Array<(String, String)> {
        let result = ArrayList<(String, String)>()
        if (!user.isEmpty()) {
            result.add((SqlOption.Username, user))
        }
        if (!password.isEmpty()) {
            result.add((SqlOption.Password, password))
        }
        result.toArray()
    }

    /**
     * 将连接池相关配置应用到连接池
     *
     * @param pool 目标连接池
     */
    public func apply(pool: PooledDatasource): Unit {
        pool.maxSize = maxPoolSize
        pool.maxIdleSize = maxIdleSize
        pool.connectionTimeout = connectionTimeout
        pool.idleTimeout = idleTimeout
        pool.maxLifeTime = maxLifeTime
        pool.keepaliveTime = keepaliveTime
    }
}
