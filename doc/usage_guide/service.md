# 服务框架

CJoy 提供轻量级服务容器与依赖注入能力，支持服务的注册、获取和生命周期管理。服务框架为 Handler、Middleware 和自定义组件提供统一的依赖访问方式。

## 概述

CJoy 服务框架基于以下核心概念设计：

- **服务容器**：全局 `ServiceContainer.GLOBAL` 单例管理所有服务实例
- **依赖注入**：通过 `JoyContext` 提供服务获取能力
- **生命周期管理**：支持服务的创建、初始化和销毁
- **线程安全**：使用 `ConcurrentHashMap` 保证并发安全
- **类型泛型**：支持泛型服务获取，编译时类型检查
- **独立容器**：每个 `Joy` 实例拥有独立的服务容器

核心接口定义：
- `Context`：上下文接口，参见 [context.cj](../../src/context/context.cj)
- `ServiceContainer`：服务容器类，参见 [service.cj](../../src/context/service.cj)

---

## 一、Context 接口

`Context` 接口提供上下文参数管理和服务访问能力：

### 1.1 接口定义

`Context` 接口提供 `set/get/remove` 上下文参数操作，以及 `getService<T>(name)`（不存在返回 `None`）和 `mustService<T>(name)`（不存在抛出异常）两种服务获取方式，完整定义参见 [context.cj](../../src/context/context.cj)。

### 1.2 JoyContext 实现

`JoyContext` 是继承 `Context` 的 HTTP 上下文接口，定义参见 [context_api.cj](../../src/framework/api/context_api.cj)；其默认实现为 `JoyHttpContext`，参见 [framework/context.cj](../../src/framework/context.cj)。

---

## 二、ServiceContainer 服务容器

### 2.1 容器方法

`ServiceContainer` 通过 `GLOBAL` 提供全局单例，使用 `addService(name, service)` 注册服务、`getService<T>(name)` 获取服务，完整定义参见 [service.cj](../../src/context/service.cj)。

### 2.2 Joy 实例的服务容器

每个 `Joy` 实例创建独立的 `ServiceContainer`，并在创建时继承 `ServiceContainer.GLOBAL` 中已有的服务；实现参见 [engine.cj](../../src/framework/engine.cj)。

---

## 三、内置服务

CJoy 内置以下服务，自动注册到全局服务容器：

| 服务名 | 类型 | 说明 |
|---|---|---|
| `config` | `Config` | [配置服务](./config.md) |
| `ioc` | `ApplicationContext` | [IoC Bean 容器](./ioc.md) |
| `eventbus` | `EventBus` | [事件总线](./eventbus.md) |
| `crontab` | `Crontab` | [Crontab 任务调度](./schedule.md) |

`http` 不是内置服务：需要自行创建 `JoyHttpClientService` 并通过 `joy.addService()` 注册后按自定义名称获取，参见 [HTTP 客户端](./httpx.md)。

### 3.1 Config 配置服务

配置服务接口参见 [conf_api.cj](../../src/config/conf_api.cj)：

```cangjie
// 获取 Config 服务
let config = ctx.getService<Config>("config").getOrThrow()

// 获取配置项
let value = config.getValue("joy.server.address", "127.0.0.1")

// 绑定配置到对象
let serverConfig = config.bind<ServerConfig>("joy.server")
```

### 3.2 ApplicationContext IoC 容器

IoC Bean 容器通过 `ApplicationContext`（注册名 `ioc`）管理所有 `@Component` 定义的 Bean，可用 `getBean<T>()` 按类型或名称获取。宏用法与完整示例参见 [IoC 服务](./ioc.md)。

### 3.3 EventBus 事件总线

事件总线接口参见 [bus_api.cj](../../src/eventbus/bus_api.cj)：

通过 `getService<EventBus>("eventbus")` 取用事件总线，使用 `onEvent()` 订阅、`fireEventAsync()` 发布；事件需为 `Event` 类型（用 `Event.of(name).addData(key, value)` 构造）。完整示例参见 [事件总线](./eventbus.md)。

### 3.4 Crontab 任务调度

Crontab 任务调度服务，参见 [crontab.cj](../../src/schedule/crontab.cj)：

通过 `@Scheduled[name = ..., cron = ...]` 注册定时任务（需要 `name` 与 `cron` 属性），完整用法参见 [任务调度](./schedule.md)。

### 3.5 JoyHttpClient HTTP 客户端

HTTP 客户端服务接口，参见 [httpx_api.cj](../../src/httpx/httpx_api.cj)：

```cangjie
import cjoy.httpx.*

// 创建并注册（名称可自定义）
let client: JoyHttpClient = JoyHttpClientService("https://api.example.com")
joy.addService("apiClient", client)

// 在 Handler 中按注册名获取
let httpClient = ctx.getService<JoyHttpClient>("apiClient").getOrThrow()
let response = httpClient.get(ctx, "/data")
```

更多请求方式参见 [HTTP 客户端](./httpx.md)。

---

## 四、注册服务

### 4.1 注册自定义服务

使用 `ServiceContainer.GLOBAL.addService()` 注册服务：

```cangjie
import cjoy.context.ServiceContainer

// 自定义服务
class EmailService {
    public func sendEmail(to: String, subject: String, body: String): Unit {
        println("Sending email to ${to}")
    }
}

// 注册服务
main(): Int64 {
    let emailService = EmailService()
    ServiceContainer.GLOBAL.addService("email", emailService)

    // 在 Handler 中使用
    let joy = Joy.default()
    joy.router.get("/send-email", { ctx =>
        let emailService = ctx.getService<EmailService>("email").getOrThrow()
        emailService.sendEmail("user@example.com", "Test", "Hello")
    })
    joy.run("127.0.0.1", 18881)
    return 0
}
```

### 4.2 注册 IoC Bean

使用 `@Component` 宏自动注册 Bean：

```cangjie
import cjoy.ioc.*
import cjoy.macros.*

@Component
class DatabaseService {
    public func query(sql: String): Array<Map<String, Any>> {
        // 查询数据库
        []
    }
}

@Controller[path = "/api"]
class ApiController {
    private let dbService: DatabaseService

    init(@Autowired dbService: DatabaseService) {
        this.dbService = dbService
    }

    @Get[path = "/users"]
    public func listUsers(): String {
        let users = dbService.query("SELECT * FROM users")
        users.toString()
    }
}
```

---

## 五、在 Handler 中使用服务

### 5.1 直接获取服务

```cangjie
import cjoy.ioc.*

@Get[path = "/config"]
func getConfig(ctx: JoyContext): String {
    // 方式一：通过 JoyContext 获取服务
    let config = ctx.getService<Config>("config").getOrThrow()
    let value = config.getValue("app.name", "unknown")
    value
}

@Post[path = "/user"]
func createUser(ctx: JoyContext): String {
    // 方式二：从 ioc 服务中按类型获取 @Component Bean
    let appCtx = ctx.getService<ApplicationContext>("ioc").getOrThrow()
    let userService = appCtx.getBean<UserService>().getOrThrow()
    userService.createUser("user")
    "created"
}
```

### 5.2 上下文参数传递

```cangjie
// 中间件中设置上下文参数
@Middleware[groups = "/api"]
func authMiddleware(ctx: JoyContext, chain: JoyRequestHandlerChain): Unit {
    let token = ctx.getHeader("Authorization")
    let userId = verifyToken(token)
    ctx.setCtxParam("userId", userId)
    chain.next(ctx)
}

// Handler 中获取上下文参数
@Get[path = "/api/profile"]
func getProfile(@ContextParam[name = "userId"] userId: String): String {
    "User ID: ${userId}"
}
```

---

## 六、在 Middleware 中使用服务

### 6.1 基本用法

```cangjie
import std.collection.HashMap

class CacheMiddleware <: JoyMiddlewareHandler {
    private let cache: HashMap<String, String> = HashMap()

    public func handle(ctx: JoyContext, chain: JoyRequestHandlerChain): Unit {
        let cacheKey = ctx.path
        if (let Some(cached) <- cache.get(cacheKey)) {
            ctx.string(cached)
            return
        }

        chain.next(ctx)  // 放行到下一个处理器

        // 缓存响应
        // 注意：实际实现需要更多处理
    }
}
```

自定义中间件的更多写法参见 [Middleware](./middleware.md#六自定义中间件)。

### 6.2 注册中间件

```cangjie
main(): Int64 {
    let joy = Joy.default()

    // 注册中间件
    joy.router.use(CacheMiddleware())

    // 注册生成的 Handlers
    JoyMiddlewares.registerTo(joy)
    JoyHandlers.registerTo(joy)

    joy.run("127.0.0.1", 18881)
    return 0
}
```

---

## 七、完整示例

```cangjie
import std.collection.*
import std.time.DateTime
import cjoy.*
import cjoy.macros.*
import cjoy.ioc.*
import cjoy.eventbus.*
import cjoy.log.macros.*
import cjoy.context.ServiceContainer

// 事件数据（发布到事件总线的本体为 Event）
@Json
class UserCreatedEvent {
    var userId: String = ""
    var userName: String = ""
}

// 服务一：用户服务
@Component
class UserService {
    private let users: HashMap<String, UserCreatedEvent> = HashMap()

    public func getUser(id: String): ?UserCreatedEvent {
        users.get(id)
    }

    public func createUser(name: String): Unit {
        let record = UserCreatedEvent()
        record.userId = DateTime.now().toUnixTimeStamp().toString()
        record.userName = name
        users.add(record.userId, record)

        // 发布事件：事件必须是 Event 类型
        let eventBus = ServiceContainer.GLOBAL.getService<EventBus>("eventbus").getOrThrow()
        eventBus.fireEventAsync(MapContext(), [Event.of("user.created")
            .addData("userId", record.userId).addData("userName", record.userName)])
    }
}

// 服务二：邮件通知服务（由 @SubscribeEvent 宏订阅）
@Component
class EmailService {
    @SubscribeEvent[name = "emailSubscriber", pattern = "user.created"]
    public func onUserCreated(ctx: Context, evt: Event): Unit {
        let name = evt.getData<String>("userName").getOrThrow()
        @JoyLogInfo("Sending email for user: ${name}")
    }
}

// 使用服务的 Handler
@Get[path = "/users/{id}", produce = "json"]
func getUser(ctx: JoyContext, @PathParam id: String): Unit {
    let appCtx = ctx.getService<ApplicationContext>("ioc").getOrThrow()
    let userService = appCtx.getBean<UserService>().getOrThrow()
    match (userService.getUser(id)) {
        case Some(record) => ctx.json(record)
        case _ => ctx.status(404).string("User not found")
    }
}

@Post[path = "/users"]
func createUser(ctx: JoyContext, @BodyParam name: String): UInt16 {
    let appCtx = ctx.getService<ApplicationContext>("ioc").getOrThrow()
    let userService = appCtx.getBean<UserService>().getOrThrow()
    userService.createUser(name)
    201
}

main(): Int64 {
    let joy = Joy.default()

    // 注册生成的 Handlers 和 Middlewares
    JoyMiddlewares.registerTo(joy)
    JoyHandlers.registerTo(joy)

    joy.run("127.0.0.1", 18881)
    return 0
}
```

---

## 八、注意事项

1. **服务查找**：`getService<T>()` 返回 `Option<T>`，服务不存在时返回 `None`，建议使用 `??` 提供默认值

2. **必须服务**：`mustService<T>()` 在服务不存在时抛出异常，适合必需依赖

3. **全局容器**：`ServiceContainer.GLOBAL` 是全局单例，适用于所有 Joy 实例；`Joy._services` 是实例独立容器

4. **Bean 注册**：使用 `@Component` 宏的 Bean 会自动注册到 IoC 容器，无需手动注册

5. **服务覆盖**：后注册的服务会覆盖先注册的同名服务

6. **上下文参数**：`setCtxParam()` / `getCtxParam()` 用于在中间件和 Handler 之间传递数据，生命周期限于单次请求

7. **线程安全**：服务容器使用 `ConcurrentHashMap`，支持并发安全访问

8. **事件总线**：事件发布是异步的，确保事件处理器不阻塞发布线程

9. **HTTP 客户端**：`http` 不是内置服务，需要先创建 `JoyHttpClientService` 并通过 `joy.addService()` 注册后按名称获取，参见 [HTTP 客户端](./httpx.md)

10. **生命周期**：Bean 生命周期由 `@Component` 宏和 `BeanFactoryManager` 管理，支持 `afterInit()` 和 `beforeDestroy()` 回调

---
<< [返回](../../README.md#使用指导)
