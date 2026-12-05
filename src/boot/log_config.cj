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

import stdx.log.LogLevel
import cjoy.log.macros.*

/**
 * 根据配置设置各 Logger 的日志级别。
 *
 * @param loggers Logger 配置列表
 */
func configureLoggers(loggers: Array<JoyLoggerProperties>): Unit {
    for (loggerCfg in loggers) {
        if (loggerCfg.name.isEmpty()) {
            continue
        }
        let level = parseLogLevel(loggerCfg.level)
        if (let Some(logger) <- JoyLoggerFactory.getLogger(loggerCfg.name)) {
            logger.level = level
            @JoyLogInfo("Set logger '${loggerCfg.name}' level to '${level}'")
        } else {
            let logger = JoyLoggerFactory.createLogger(loggerCfg.name)
            logger.level = level
            @JoyLogInfo("Create and set logger '${loggerCfg.name}' level to '${level}'")
        }
    }
}

/**
 * 将字符串解析为 LogLevel，未知值回退到 INFO。
 *
 * @param levelStr 日志级别字符串
 * @return 对应的 LogLevel
 */
func parseLogLevel(levelStr: String): LogLevel {
    match (levelStr.toAsciiLower()) {
        case "off" => LogLevel.OFF
        case "fatal" => LogLevel.FATAL
        case "error" => LogLevel.ERROR
        case "warn" => LogLevel.WARN
        case "info" => LogLevel.INFO
        case "debug" => LogLevel.DEBUG
        case "trace" => LogLevel.TRACE
        case "all" => LogLevel.ALL
        case _ =>
            @JoyLogWarn("Unknown log level '${levelStr}', defaulting to INFO")
            LogLevel.INFO
    }
}
