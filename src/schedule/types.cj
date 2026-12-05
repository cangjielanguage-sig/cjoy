/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.schedule

import cjoy.context.MapContext
import cjoy.framework.Joy

/**
 * 用于定时任务执行的调度上下文
 */
public class ScheduleContext <: MapContext {
    /**
     * 按名称从默认应用上下文中获取服务
     *
     * @param name 服务名称
     * @return 服务实例，未找到返回 None
     */
    public func getService<T>(name: String): ?T {
        Joy.default().getService<T>(name)
    }
}

/**
 * 定时任务执行的函数类型
 */
public type ScheduleFunc = (ctx: ScheduleContext) -> Unit

/**
 * 用于调度错误的调度异常
 */
public class ScheduleException <: Exception {
    /**
     * 创建调度异常
     *
     * @param msg 异常消息
     */
    public ScheduleException(msg: String) {
        super(msg)
    }
}

const BAD_CRON_FORMAT: String = "schedule string must have five components like * * * * *"

/**
 * Cron 字段值的越界错误
 */
class OutOfRange <: ToString {
    OutOfRange(
        let rangeVal!: String = "",
        let input!: String = "",
        let min!: Int = 0,
        let max!: Int = 0
    ) {
    }

    /**
     * 返回越界错误的描述文本
     *
     * @return 错误描述
     */
    public func toString(): String {
        "out of range for ${rangeVal} in ${input}. ${rangeVal} must be in range ${min}-${max}"
    }
}

/**
 * Cron 表达式的解析错误
 */
class ParsingErr <: ToString {
    ParsingErr(let invalidPart: String, let base!: String = "") {
    }

    /**
     * 返回解析错误的描述文本
     *
     * @return 错误描述
     */
    public func toString(): String {
        if (base != "") {
            "unable to parse ${invalidPart} part in ${base}"
        } else {
            "unable to parse ${invalidPart}"
        }
    }
}
