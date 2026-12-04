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
import std.collection.concurrent.ConcurrentHashMap
import std.database.sql.{DriverManager, PooledDatasource, SqlException, SqlOption}
import std.sync.{AtomicBool, Mutex}
import cjoy.log.macros.*

// 合并驱动参数，Options 中显式配置的认证信息优先
private func mergeParams(params: Array<(String, String)>, options: Options): Array<(String, String)> {
    let overrides = options.credentials()
    let replaceCredentials = options.hasCredentials()
    let result = ArrayList<(String, String)>()
    for ((key, value) in params) {
        // 配置了任一认证项时，丢弃 params 中成对的旧认证信息，避免新旧凭据混用
        if (replaceCredentials && (key == SqlOption.Username || key == SqlOption.Password)) {
            continue
        }
        var overridden = false
        for ((name, _) in overrides) {
            if (name == key) {
                overridden = true
                break
            }
        }
        if (!overridden) {
            result.add((key, value))
        }
    }
    for (item in overrides) {
        result.add(item)
    }
    result.toArray()
}

// 根据 URL 协议或参数中的 driver 解析驱动/方言名称
private func resolveDriverName(url: String, params: Array<(String, String)>): String {
    for ((key, value) in params) {
        if (key == SqlOption.Driver && !value.isEmpty()) {
            return value
        }
    }
    match (url.indexOf("://")) {
        case Some(index) =>
            let name = url[0..index]
            if (!name.isEmpty()) {
                return name
            }
        case None => ()
    }
    throw SqlException("Cannot resolve database driver: provide 'driver' in params or use a URL with a scheme")
}

// 为只接受连接串的驱动去掉 URL 的 <协议>:// 前缀
private func connectionString(url: String, options: Options): String {
    if (!options.stripUrlScheme) {
        return url
    }
    match (url.indexOf("://")) {
        case Some(index) => url[(index + 3)..]
        case None => url
    }
}

/**
 * 数据库对象，持有方言与连接池。
 *
 * 通过 [Database.open] 创建，使用 [openSession] 获取会话执行 SQL。
 */
public class Database <: Resource {
    private static let _dialects: ConcurrentHashMap<String, Dialect> = ConcurrentHashMap<String, Dialect>()
    private static let _mutex: Mutex = Mutex()

    private let _pool: PooledDatasource
    private let _closed: AtomicBool = AtomicBool(false)

    /** 数据库 URL */
    public let url: String
    /** 当前数据库使用的方言 */
    public let dialect: Dialect
    /** 打开数据库时使用的配置 */
    public let options: Options

    private init(url: String, dialect: Dialect, pool: PooledDatasource, options: Options) {
        this.url = url
        this.dialect = dialect
        this._pool = pool
        this.options = options
    }

    /**
     * 注册数据库方言，同名方言已注册时抛出异常
     *
     * @param dialect 方言实例
     */
    public static func registerDialect(dialect: Dialect): Unit {
        synchronized(_mutex) {
            if (_dialects.addIfAbsent(dialect.name, dialect).isSome()) {
                throw SqlException("Database dialect '${dialect.name}' is already registered")
            }
        }
    }

    /**
     * 注销数据库方言
     *
     * @param name 方言名称
     */
    public static func deregisterDialect(name: String): Unit {
        _dialects.remove(name)
    }

    /**
     * 按名称查找已注册的方言
     *
     * @param name 方言名称
     * @return 方言实例，未注册时返回 None
     */
    public static func getDialect(name: String): Option<Dialect> {
        _dialects.get(name)
    }

    /**
     * 打开数据库，不传递额外连接参数
     *
     * 驱动名取 URL 的协议部分，对应方言必须事先通过 [registerDialect] 注册。
     *
     * @param url 数据库连接 URL
     * @return 数据库实例
     */
    public static func open(url: String): Database {
        open(url, [], Options())
    }

    /**
     * 使用配置打开数据库，不传递额外驱动参数
     *
     * @param url 数据库连接 URL
     * @param options 连接与连接池配置
     * @return 数据库实例
     */
    public static func open(url: String, options: Options): Database {
        open(url, [], options)
    }

    /**
     * 打开数据库，使用默认连接与连接池配置
     *
     * @param url 数据库连接 URL
     * @param params 传递给驱动的连接参数
     * @return 数据库实例
     */
    public static func open(url: String, params: Array<(String, String)>): Database {
        open(url, params, Options())
    }

    /**
     * 打开数据库：解析驱动名、加载驱动并创建连接池。
     *
     * 驱动名优先取参数中的 driver，其次取 URL 的协议部分；
     * 对应的方言必须事先通过 [registerDialect] 注册。
     * [options] 中的用户名与密码会覆盖 [params] 中的同名配置。
     * [options] 的 stripUrlScheme 为真时，传给驱动的 open 会去掉 `<协议>://` 前缀。
     * 创建连接池后会尝试获取一条连接，连接失败时抛出异常并关闭连接池。
     *
     * @param url 数据库连接 URL
     * @param params 传递给驱动的连接参数
     * @param options 连接与连接池配置
     * @return 连接可用的数据库实例
     * @throws SqlException 连接获取失败时抛出
     */
    public static func open(url: String, params: Array<(String, String)>, options: Options): Database {
        let actualParams = mergeParams(params, options)
        let driverName = resolveDriverName(url, actualParams)
        let dialect = getDialect(driverName).getOrThrow({
            => SqlException("Database dialect '${driverName}' is not registered")
        })
        let driver = DriverManager.getDriver(dialect.driver).getOrThrow({
            => SqlException("Database driver '${dialect.driver}' is not found")
        })
        @JoyLogInfo("[ORM] open database, dialect=${dialect.name}, driver=${dialect.driver}")
        let pool = PooledDatasource(driver.open(connectionString(url, options), actualParams))
        try {
            options.apply(pool)
            // 探测连接可用性：connect 抛异常说明连接失败，open 不会返回不可用数据库
            let probe = pool.connect()
            probe.close()
        } catch (e: Exception) {
            @JoyLogError("[ORM] open database failed, dialect=${dialect.name}, url=${url}, error=${e.message}")
            pool.close()
            throw e
        }
        return Database(url, dialect, pool, options)
    }

    /**
     * 打开会话，从连接池获取一条连接
     *
     * @return 新会话
     */
    public func openSession(): Session {
        if (_closed.load()) {
            throw SqlException("Database connection pool is closed")
        }
        return Session(dialect, _pool.connect(), options)
    }

    /** 连接池是否已关闭 */
    public func isClosed(): Bool {
        _closed.load()
    }

    /** 关闭连接池并释放全部连接 */
    public func close(): Unit {
        if (!_closed.compareAndSwap(false, true)) {
            return
        }
        @JoyLogInfo("[ORM] close connection pool, dialect=${dialect.name}")
        _pool.close()
    }
}
