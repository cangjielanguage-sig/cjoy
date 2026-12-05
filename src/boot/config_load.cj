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

import std.fs.{Path, exists}
import std.collection.ArrayList
import cjoy.*
import cjoy.config.*
import cjoy.log.macros.*

/**
 * 加载配置文件：命令行参数、基础配置、profile 专属配置与扩展回调。
 *
 * @param args 命令行参数
 * @param cfgPath 配置文件根路径，为空时使用 "./config"
 * @param extendConfig 配置加载后的扩展回调
 * @return 已加载的配置管理器
 */
func loadConfig(args: Array<String>, cfgPath: String, extendConfig: ?ConfigExtendFunc): Config {
    let cfgRootPath = if (cfgPath.isEmpty()) { "./config" } else { cfgPath }

    // 先重置单例，避免多次运行之间配置相互污染
    let config = ConfigManager.INSTANCE
    if (let Some(cm) <- (config as ConfigManager)) {
        cm.reset()
    }
    config.addLoader(ArgConfigLoader(args))

    // 先加载基础配置，再读取 profile，最后用 profile 专属配置覆盖
    loadPropertiesConfig(config, cfgRootPath, "")
    loadJsonConfig(config, cfgRootPath, "")
    let fileProfile = config.getValue("joy.profile", "")
    @JoyLogInfo("joy config profile=${fileProfile}")
    if (!fileProfile.isEmpty()) {
        loadPropertiesConfig(config, cfgRootPath, fileProfile, priorityOffset: 10)
        loadJsonConfig(config, cfgRootPath, fileProfile, priorityOffset: 10)
    }

    extendConfig?(config, cfgRootPath)
    config
}

/**
 * 按 profile 加载 properties 配置文件，依次查找 config 子目录与根目录。
 *
 * @param config 配置管理器
 * @param cfgRootPath 配置文件根路径
 * @param profile 配置 profile，为空时加载 joy.properties
 * @param priorityOffset 加载优先级偏移量
 */
private func loadPropertiesConfig(config: Config, cfgRootPath: String, profile: String, priorityOffset!: Int = 0): Unit {
    let fileName = if (profile.isEmpty()) { "joy.properties" } else { "joy-${profile}.properties" }
    let filePath = Path(cfgRootPath).join(fileName)
    let filePath2 = Path(cfgRootPath).join("config").join(fileName)
    if (exists(filePath2)) {
        @JoyLogInfo("find properties config file ${filePath2}")
        config.addLoader(PropertiesConfigLoader(filePath2.toString(), priorityNum: 2 + priorityOffset))
    }
    if (exists(filePath)) {
        @JoyLogInfo("find properties config file ${filePath}")
        config.addLoader(PropertiesConfigLoader(filePath.toString(), priorityNum: 1 + priorityOffset))
    }
}

/**
 * 按 profile 加载 JSON 配置文件，依次查找 config 子目录与根目录。
 *
 * @param config 配置管理器
 * @param cfgRootPath 配置文件根路径
 * @param profile 配置 profile，为空时加载 joy.json
 * @param priorityOffset 加载优先级偏移量
 */
private func loadJsonConfig(config: Config, cfgRootPath: String, profile: String, priorityOffset!: Int = 0): Unit {
    let fileName = if (profile.isEmpty()) { "joy.json" } else { "joy-${profile}.json" }
    let filePath = Path(cfgRootPath).join(fileName)
    let filePath2 = Path(cfgRootPath).join("config").join(fileName)
    if (exists(filePath2)) {
        @JoyLogInfo("find json config file ${filePath2}")
        config.addLoader(JsonConfigLoader(filePath2.toString(), priorityNum: 6 + priorityOffset))
    }
    if (exists(filePath)) {
        @JoyLogInfo("find json config file ${filePath}")
        config.addLoader(JsonConfigLoader(filePath.toString(), priorityNum: 5 + priorityOffset))
    }
}

/**
 * 将 JoyProperties 中的 server.http 配置转换为 JoyConfig。
 *
 * @param properties Joy 配置属性
 * @return 框架配置对象
 */
func createJoyConfig(properties: JoyProperties): JoyConfig {
    @JoyLogInfo("server.http.caseInsensitive=${properties.server.http.caseInsensitive}")
    @JoyLogInfo("server.http.escapeAddedRoutes=${properties.server.http.escapeAddedRoutes}")
    @JoyLogInfo("server.http.remoteIpHeaders=${properties.server.http.remoteIpHeaders}")
    @JoyLogInfo("server.http.maxRequestBodySize=${properties.server.http.maxRequestBodySize}")
    let caseInsensitive = properties.server.http.caseInsensitive
    let escapeAddedRoutes = properties.server.http.escapeAddedRoutes
    let remoteIpHeaders = ArrayList<String>()
    for (h in properties.server.http.remoteIpHeaders.split(",")) {
        let header = h.trimAscii()
        if (!header.isEmpty()) {
            remoteIpHeaders.add(header)
        }
    }
    let maxRequestBodySize = properties.server.http.maxRequestBodySize
    JoyConfig(remoteIPHeaders: remoteIpHeaders.toArray(), caseInsensitive: caseInsensitive, escapeAddedRoutes: escapeAddedRoutes,
        maxRequestBodySize: maxRequestBodySize)
}
