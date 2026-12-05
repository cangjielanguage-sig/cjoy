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

import stdx.net.http.ServerBuilder
import cjoy.*
import cjoy.config.*
import cjoy.log.macros.*
import cjlog

/**
 * 应用程序启动前的回调类型，在 Joy 实例创建后、服务器启动前调用
 *
 * @param cfg 框架配置对象
 * @param joy Joy 引擎实例
 */
public type JoyFunc = (cfg: JoyConfig, joy: Joy) -> Unit

/**
 * HTTP 服务器回调函数类型，在服务器绑定到端口后或服务器关闭时使用
 */
public type HttpServerFunc = () -> Unit

/**
 * 配置扩展回调函数类型，在配置文件加载后调用
 *
 * @param config 配置管理器实例
 * @param cfgRootPath 配置文件根目录路径
 */
public type ConfigExtendFunc = (config: Config, cfgRootPath: String) -> Unit

/**
 * CJoy 应用程序引导器。
 *
 * JoyBoot 负责：
 * 1. 加载配置文件（命令行参数、properties、json）
 * 2. 初始化框架配置
 * 3. 创建 Joy 引擎实例
 * 4. 注册宏生成的中间件和路由处理器
 * 5. 构建并启动 HTTP 服务器
 *
 * 示例用法：
 * ```
 * main(): Int64 {
 *     JoyBoot.of(args).run()
 *     return 0
 * }
 * ```
 *
 * 使用可选回调：
 * ```
 * JoyBoot.of(args)
 *     .cfgPath("./config")
 *     .beforeJoyStart { cfg, joy =>
 *         // 自定义初始化
 *     }
 *     .afterBind {
 *         // 服务器绑定后
 *     }
 *     .run()
 * ```
 */
public class JoyBoot {
    private var _args: Array<String>
    private var _cfgPath: String
    private var _extendConfig: ?ConfigExtendFunc
    private var _beforeJoyStart: ?JoyFunc
    private var _afterBind: ?HttpServerFunc
    private var _onShutdown: ?HttpServerFunc

    /**
     * 私有构造函数，使用 JoyBoot.of() 创建实例
     */
    private init(args: Array<String>) {
        this._args = args
        this._cfgPath = ""
        this._extendConfig = None
        this._beforeJoyStart = None
        this._afterBind = None
        this._onShutdown = None
    }

    /**
     * 使用给定的命令行参数创建新的 JoyBoot 实例
     *
     * @param args 命令行参数
     * @return 新的 JoyBoot 实例
     */
    public static func of(args: Array<String>): JoyBoot {
        JoyBoot(args)
    }

    /**
     * 设置配置文件根路径
     *
     * @param path 配置文件根路径，默认为 "./config"
     * @return 此 JoyBoot 实例，用于方法链式调用
     */
    public func cfgPath(path: String): JoyBoot {
        this._cfgPath = path
        this
    }

    /**
     * 设置扩展配置的回调函数
     *
     * 在配置文件（properties、json）加载后、使用前调用。
     * 可用于添加自定义配置加载器或修改配置值。
     *
     * @param fn 接收 Config 实例和配置根路径的回调函数
     * @return 此 JoyBoot 实例，用于方法链式调用
     */
    public func extendConfig(fn: ConfigExtendFunc): JoyBoot {
        this._extendConfig = fn
        this
    }

    /**
     * 设置应用程序 Joy 启动前的回调函数
     *
     * 在 Joy 实例创建后、服务器启动前调用。
     * 可用于自定义配置和初始化。
     *
     * @param fn 接收 JoyConfig 和 Joy 实例的回调函数
     * @return 此 JoyBoot 实例，用于方法链式调用
     */
    public func beforeJoyStart(fn: JoyFunc): JoyBoot {
        this._beforeJoyStart = fn
        this
    }

    /**
     * 设置服务器绑定到端口后的回调函数
     *
     * @param fn 成功绑定端口后执行的回调函数
     * @return 此 JoyBoot 实例，用于方法链式调用
     */
    public func afterBind(fn: HttpServerFunc): JoyBoot {
        this._afterBind = fn
        this
    }

    /**
     * 设置服务器关闭前的回调函数
     *
     * @param fn 服务器关闭前执行的回调函数
     * @return 此 JoyBoot 实例，用于方法链式调用
     */
    public func onShutdown(fn: HttpServerFunc): JoyBoot {
        this._onShutdown = fn
        this
    }

    /**
     * 运行 CJoy 应用程序
     *
     * 此方法执行完整的引导过程并启动 HTTP 服务器。
     * 它会阻塞直到服务器停止。
     */
    public func run(): Unit {
        let properties = loadProperties()
        let joyCfg = createJoyConfig(properties)
        configureLogging(properties)
        let joy = createJoyEngine(joyCfg, resolveName(properties))

        let databases = openDatasources(properties.datasources)
        try {
            _beforeJoyStart?(joyCfg, joy)
            joy.run(buildServer(properties))
        } finally {
            closeDatasources(databases)
        }
    }

    /**
     * 加载配置并绑定为 JoyProperties。
     *
     * @return 绑定后的 Joy 配置属性
     */
    private func loadProperties(): JoyProperties {
        let config = loadConfig(_args, _cfgPath, _extendConfig)
        config.bind<JoyProperties>("joy") ?? JoyProperties()
    }

    /**
     * 解析应用名称，空名称回退为 "default"。
     *
     * @param properties Joy 配置属性
     * @return 应用名称
     */
    private func resolveName(properties: JoyProperties): String {
        if (properties.name.isEmpty()) { "default" } else { properties.name }
    }

    /**
     * 加载 CJLog 配置并设置各 Logger 的日志级别。
     *
     * @param properties Joy 配置属性
     */
    private func configureLogging(properties: JoyProperties): Unit {
        if (!properties.cjlog.path.isEmpty()) {
            @JoyLogInfo("Loading CJLog config from ${properties.cjlog.path}")
            cjlog.loadConfig(properties.cjlog.path)
        }
        configureLoggers(properties.loggers)
    }

    /**
     * 创建 Joy 引擎并注册宏生成的中间件与路由处理器。
     *
     * @param joyCfg 框架配置对象
     * @param name 应用名称
     * @return Joy 引擎实例
     */
    private func createJoyEngine(joyCfg: JoyConfig, name: String): Joy {
        let joy = Joy.create(joyCfg, name: name)
        JoyMiddlewares.registerTo(joy)
        JoyHandlers.registerTo(joy)
        joy
    }

    /**
     * 构建 ServerBuilder 并应用 afterBind / onShutdown 回调。
     *
     * @param properties Joy 配置属性
     * @return 已配置的 ServerBuilder
     */
    private func buildServer(properties: JoyProperties): ServerBuilder {
        let serverBuilder = createServerBuilder(properties)
        if (let Some(fn) <- _afterBind) {
            serverBuilder.afterBind(fn)
        }
        if (let Some(fn) <- _onShutdown) {
            serverBuilder.onShutdown(fn)
        }
        serverBuilder
    }
}
