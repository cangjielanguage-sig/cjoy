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
    private let _user: String
    private let _password: String
    private let _maxPoolSize: Int32
    private let _maxIdleSize: Int32
    private let _connectionTimeout: Duration
    private let _idleTimeout: Duration
    private let _maxLifeTime: Duration
    private let _keepaliveTime: Duration
    private let _columnNameType: ColumnNameType

    /** 连接用户名，空字符串表示不设置 */
    public prop user: String {
        get() {
            _user
        }
    }

    /** 连接密码，空字符串表示不设置 */
    public prop password: String {
        get() {
            _password
        }
    }

    /** 连接池最大连接数 */
    public prop maxPoolSize: Int32 {
        get() {
            _maxPoolSize
        }
    }

    /** 连接池最大空闲连接数 */
    public prop maxIdleSize: Int32 {
        get() {
            _maxIdleSize
        }
    }

    /** 从连接池获取连接的超时时间 */
    public prop connectionTimeout: Duration {
        get() {
            _connectionTimeout
        }
    }

    /** 空闲连接的最大存活时间 */
    public prop idleTimeout: Duration {
        get() {
            _idleTimeout
        }
    }

    /** 连接从创建起的最大存活时间 */
    public prop maxLifeTime: Duration {
        get() {
            _maxLifeTime
        }
    }

    /** 空闲连接健康检查周期 */
    public prop keepaliveTime: Duration {
        get() {
            _keepaliveTime
        }
    }

    /** SQL 列名的生成风格，默认 snake_case */
    public prop columnNameType: ColumnNameType {
        get() {
            _columnNameType
        }
    }

    /**
     * 创建连接配置，各参数均可按名称指定
     *
     * @param user 用户名
     * @param password 密码
     * @param maxPoolSize 最大连接数
     * @param maxIdleSize 最大空闲连接数
     * @param connectionTimeout 获取连接超时时间
     * @param idleTimeout 空闲连接超时时间
     * @param maxLifeTime 连接最大存活时间
     * @param keepaliveTime 空闲连接健康检查周期
     * @param columnNameType SQL 列名生成风格
     */
    public init(user!: String = "", password!: String = "", maxPoolSize!: Int32 = 10,
        maxIdleSize!: Int32 = 0, connectionTimeout!: Duration = Duration.second * 30,
        idleTimeout!: Duration = Duration.minute * 10, maxLifeTime!: Duration = Duration.minute * 30,
        keepaliveTime!: Duration = Duration.minute, columnNameType!: ColumnNameType = ColumnNameType.SnakeCase) {
        this._user = user
        this._password = password
        this._maxPoolSize = maxPoolSize
        this._maxIdleSize = maxIdleSize
        this._connectionTimeout = connectionTimeout
        this._idleTimeout = idleTimeout
        this._maxLifeTime = maxLifeTime
        this._keepaliveTime = keepaliveTime
        this._columnNameType = columnNameType
    }

    /** 是否配置了用户名或密码中的任意一项 */
    public func hasCredentials(): Bool {
        !_user.isEmpty() || !_password.isEmpty()
    }

    /**
     * 生成需要传递给驱动的认证参数
     *
     * @return 用户名与密码参数对，未配置时为空数组
     */
    public func credentials(): Array<(String, String)> {
        let result = ArrayList<(String, String)>()
        if (!_user.isEmpty()) {
            result.add((SqlOption.Username, _user))
        }
        if (!_password.isEmpty()) {
            result.add((SqlOption.Password, _password))
        }
        result.toArray()
    }

    /**
     * 将连接池相关配置应用到连接池
     *
     * @param pool 目标连接池
     */
    public func apply(pool: PooledDatasource): Unit {
        pool.maxSize = _maxPoolSize
        pool.maxIdleSize = _maxIdleSize
        pool.connectionTimeout = _connectionTimeout
        pool.idleTimeout = _idleTimeout
        pool.maxLifeTime = _maxLifeTime
        pool.keepaliveTime = _keepaliveTime
    }
}
