/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights resvered.
 */

package examples.customlogger

// 先引入 logger 子package，其中提供了自定义 Logger 与注册函数
import examples.customlogger.logger
import cjoy.*
import cjoy.middleware.AccessLog

main(): Int64 {
    // 使用自定义 Logger 输出普通日志，属性会按 "key=value" 拼在消息后面
    let accessLogger = JoyLoggerFactory.createLogger("examples.customlogger.access")
    accessLogger.info("customlogger example started", [("port", 18881)])

    let joy = Joy.default()
    // 把自定义 Logger 交给 AccessLog 输出访问日志
    joy.router.use(AccessLog(logger: Some(accessLogger), filterFn: {
        ctx: JoyContext =>
        // filterFn 返回 true 表示不记录，这里跳过 /heartbeat
        ctx.path == "/heartbeat"
    }))
    // 注册路由
    joy.router.get("/heartbeat", {
        ctx: JoyContext => ctx.ok()
    })
    joy.router.get("/hello", {
        ctx: JoyContext => ctx.string("hello customlogger")
    })
    // 启动服务
    joy.run("127.0.0.1", 18881)
    return 0
}
