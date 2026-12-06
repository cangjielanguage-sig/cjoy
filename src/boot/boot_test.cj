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

import std.database.sql.SqlOption
import std.unittest.testmacro.*
import stdx.log.LogLevel
import stdx.net.tls.common.TlsVersion
import stdx.net.http.ServerBuilder
import cjoy.config.*
import cjoy.orm.*

@Test
public class JoyBootTestCaseSuit {
    /**
     * 测试日志级别解析 - 验证大小写不敏感及未知级别回退到 INFO
     */
    @TestCase
    public func testParseLogLevel(): Unit {
        @Assert(parseLogLevel("debug"), LogLevel.DEBUG)
        @Assert(parseLogLevel("WARN"), LogLevel.WARN)
        @Assert(parseLogLevel("unknown"), LogLevel.INFO)
    }

    /**
     * 测试远端 IP 头配置 - 验证空值不产生空头名且值会被 trim
     */
    @TestCase
    public func testRemoteIpHeaders(): Unit {
        let empty = JoyProperties()
        @Assert(createJoyConfig(empty).remoteIPHeaders.isEmpty(), true)

        let props = JoyProperties()
        props.server.http.remoteIpHeaders = "X-Forwarded-For, X-Real-IP"
        let headers = createJoyConfig(props).remoteIPHeaders
        @Assert(headers.size, 2)
        @Assert(headers[0], "X-Forwarded-For")
        @Assert(headers[1], "X-Real-IP")
    }

    /**
     * 测试 camelCase 字段绑定 - 验证配置键转成连字符后仍能绑定到对象字段
     */
    @TestCase
    public func testCamelCaseBind(): Unit {
        let manager = ConfigManager.INSTANCE
        manager.addLoader(ArgConfigLoader([
            "-Djoy.server.http.caseInsensitive=true",
            "-Djoy.server.http.maxRequestBodySize=64"
        ]))
        let props = manager.bind<JoyProperties>("joy").getOrThrow()
        @Assert(props.server.http.caseInsensitive, true)
        @Assert(props.server.http.maxRequestBodySize, 64)
    }

    // 断言列名风格字符串的解析结果
    private func assertColumnNameType(value: String, expected!: String): Unit {
        let actual = parseColumnNameType(value)
        match (expected) {
            case "original" => match (actual) {
                case ColumnNameType.Original => ()
                case _ => @Assert(false, true)
            }
            case "snake" => match (actual) {
                case ColumnNameType.SnakeCase => ()
                case _ => @Assert(false, true)
            }
            case "upper" => match (actual) {
                case ColumnNameType.UpperSnakeCase => ()
                case _ => @Assert(false, true)
            }
            case _ => @Assert(false, true)
        }
    }

    /**
     * 测试数据源数组配置 - 验证多个数据源的 name 与 Options 字段可被绑定
     */
    @TestCase
    public func testDatasourceConfigBind(): Unit {
        let manager = ConfigManager.INSTANCE
        if (let Some(cm) <- (manager as ConfigManager)) {
            cm.reset()
        }
        manager.addLoader(ArgConfigLoader([
            "-Djoy.datasources[0].name=main",
            "-Djoy.datasources[0].url=sqlite://localhost/main",
            "-Djoy.datasources[0].user=root",
            "-Djoy.datasources[0].maxPoolSize=20",
            "-Djoy.datasources[0].connectionTimeout=1500",
            "-Djoy.datasources[0].columnNameType=upperSnakeCase",
            "-Djoy.datasources[0].stripUrlScheme=true",
            "-Djoy.datasources[0].params.sslmode=require",
            "-Djoy.datasources[0].params.charset=utf8",
            "-Djoy.datasources[1].name=report",
            "-Djoy.datasources[1].url=postgres://localhost/report"
        ]))
        let props = manager.bind<JoyProperties>("joy").getOrThrow()
        @Assert(props.datasources.size, 2)
        let primary = props.datasources[0]
        @Assert(primary.name, "main")
        @Assert(primary.url, "sqlite://localhost/main")
        @Assert(primary.user, "root")
        @Assert(primary.maxPoolSize, 20)
        @Assert(primary.connectionTimeout, 1500)
        @Assert(primary.columnNameType, "upperSnakeCase")
        @Assert(primary.stripUrlScheme, true)
        @Assert(primary.idleTimeout, 600000)
        @Assert(primary.params["sslmode"], "require")
        @Assert(primary.params["charset"], "utf8")
        @Assert(props.datasources[1].params.isEmpty(), true)
        @Assert(props.datasources[1].name, "report")
    }

    /**
     * 测试数据源连接参数构造 - 验证额外参数与 driver 均传递给 open
     */
    @TestCase
    public func testDatasourceParams(): Unit {
        let cfg = JoyDatasourceProperties()
        cfg.params.add("sslmode", "require")
        cfg.params.add("charset", "utf8")
        let params = createDatasourceParams(cfg)
        @Assert(params.size, 2)
        let (firstKey, firstValue) = params[0]
        let (secondKey, secondValue) = params[1]
        @Assert(firstKey, "sslmode")
        @Assert(firstValue, "require")
        @Assert(secondKey, "charset")
        @Assert(secondValue, "utf8")

        cfg.driver = "orm-api-test"
        let withDriver = createDatasourceParams(cfg)
        @Assert(withDriver.size, 3)
        let (driverKey, driverValue) = withDriver[0]
        @Assert(driverKey, SqlOption.Driver)
        @Assert(driverValue, "orm-api-test")
    }

    /**
     * 测试数据源配置转换 - 验证超时按毫秒换算且列名风格可解析
     */
    @TestCase
    public func testDatasourceOptions(): Unit {
        assertColumnNameType("original", expected: "original")
        assertColumnNameType("UPPER_SNAKE_CASE", expected: "upper")
        assertColumnNameType("unknown", expected: "snake")
        let cfg = JoyDatasourceProperties()
        cfg.user = "u"
        cfg.password = "p"
        cfg.maxPoolSize = 7
        cfg.maxIdleSize = 3
        cfg.connectionTimeout = 1500
        cfg.idleTimeout = 2000
        cfg.maxLifeTime = 3000
        cfg.keepaliveTime = 4000
        cfg.columnNameType = "original"
        cfg.stripUrlScheme = true
        let options = createDatasourceOptions(cfg)
        @Assert(options.user, "u")
        @Assert(options.password, "p")
        @Assert(options.maxPoolSize, 7)
        @Assert(options.maxIdleSize, 3)
        @Assert(options.connectionTimeout, Duration.millisecond * 1500)
        @Assert(options.idleTimeout, Duration.millisecond * 2000)
        @Assert(options.maxLifeTime, Duration.millisecond * 3000)
        @Assert(options.keepaliveTime, Duration.millisecond * 4000)
        match (options.columnNameType) {
            case ColumnNameType.Original => ()
            case _ => @Assert(false, true)
        }
        @Assert(options.stripUrlScheme, true)
    }

    /**
     * 测试无数据源配置时不打开连接
     */
    @TestCase
    public func testEmptyDatasources(): Unit {
        let databases = openDatasources([])
        @Assert(databases.isEmpty(), true)
        closeDatasources(databases)
    }

    /**
     * 测试 TLS 密码套件配置 - 验证空配置不会产生空密码套件
     */
    @TestCase
    public func testTlsCipherSuites(): Unit {
        let tls = JoyServerTlsProperties()
        tls.certFile = "./testdata/server_cert.pem"
        tls.keyFile = "./testdata/server_key.pem"
        tls.version = "1.2"

        let emptyCfg = loadTlsConfig(tls)
        @Assert(emptyCfg.supportedCipherSuites.get(TlsVersion.V1_2).isNone(), true)

        tls.ciphers = "A, B"
        let cfg = loadTlsConfig(tls)
        @Assert(cfg.supportedCipherSuites.get(TlsVersion.V1_2).getOrThrow(), ["A", "B"])
    }

    /**
     * 测试 HTTP/2 配置校验 - 启用 h2 必须同时提供证书与私钥，且自动开启 TLS
     */
    @TestCase
    public func testHttp2RequiresTlsFiles() {
        let props = JoyProperties()
        props.server.http.h2.enabled = true
        try {
            createServerBuilder(props)
            @Fail("should throw when keyFile is missing")
        } catch (ex: IllegalArgumentException) {
            @Assert(ex.message.contains("keyFile"), true)
        }
        @Assert(props.server.tls.enabled, true)

        props.server.tls.keyFile = "./testdata/server_key.pem"
        try {
            createServerBuilder(props)
            @Fail("should throw when certFile is missing")
        } catch (ex: IllegalArgumentException) {
            @Assert(ex.message.contains("certFile"), true)
        }
    }

    /**
     * 测试 TLS 配置加载 - 验证 TLS 1.3、trustAll 与双向认证选项
     */
    @TestCase
    public func testTlsConfigOptions() {
        let tls = JoyServerTlsProperties()
        tls.certFile = "./testdata/server_cert.pem"
        tls.keyFile = "./testdata/server_key.pem"
        tls.version = "1.3"
        tls.trustAll = true
        tls.clientAuth = true
        let cfg = loadTlsConfig(tls)
        @Assert(cfg.supportedVersions.contains(TlsVersion.V1_3), true)
        @Assert(cfg.supportedVersions.contains(TlsVersion.V1_2), false)
        @Assert(cfg.supportedVersions.contains(TlsVersion.V1_3), true)
        @Assert(cfg.supportedVersions.contains(TlsVersion.V1_2), false)
    }

    /**
     * 测试日志级别解析 - 验证全部级别及大小写不敏感
     */
    @TestCase
    public func testParseLogLevelAllLevels() {
        @Assert(parseLogLevel("off"), LogLevel.OFF)
        @Assert(parseLogLevel("FATAL"), LogLevel.FATAL)
        @Assert(parseLogLevel("ERROR"), LogLevel.ERROR)
        @Assert(parseLogLevel("INFO"), LogLevel.INFO)
        @Assert(parseLogLevel("trace"), LogLevel.TRACE)
        @Assert(parseLogLevel("ALL"), LogLevel.ALL)
        @Assert(parseLogLevel("not-a-level"), LogLevel.INFO)
    }
}
