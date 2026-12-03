# 20分钟掌握CJoy

## 开发环境搭建

### 环境要求

- **仓颉版本**：v1.2.0 或更高版本（与项目 `cjpm.toml` 的 `cjc-version` 一致）
- **CANGJIE_STDX_PATH**：指向 stdx 包中的 `static/stdx` 目录，而不是 stdx 安装根目录
- **cjpm**：Cangjie Package Manager，用于项目构建和管理

### 安装与配置

1. 安装仓颉编译器和 cjpm 工具
2. 下载与编译器版本匹配的 stdx 包并解压
3. 配置 `CANGJIE_STDX_PATH` 环境变量（Linux 与 MacOS，写入 `.bashrc` 或 `.zshrc`）：

```bash
export CANGJIE_STDX_PATH=$HOME/cangjiestdx/linux_x86_64_cjnative/static/stdx
```

**目录结构示例**：

```
$HOME
├── cangjie          # 仓颉 SDK 目录
└── cangjiestdx      # 新建此目录
    └── linux_x86_64_cjnative  # 解压对应的 stdx 包，不同 OS 目录名称不同
```

### 添加依赖

在您的项目 `cjpm.toml` 文件中添加依赖：

```toml
[dependencies]
cjoy = { git = "https://gitcode.com/Cangjie-SIG/cjoy.git", branch = "main" }
```

## 快速上手开发

### 1. 直接 API 模式（适合简单应用）

```cangjie
import cjoy.*

main(): Int64 {
    let joy = Joy.default()
    joy.router.get("/{name}", { ctx: JoyContext =>
        let name = ctx.getParam("name") ?? "no name"
        ctx.string("Hello, ${name}!")
    })
    joy.run("127.0.0.1", 18881)
    return 0
}
```

宏驱动模式的完整示例（`@Get`、`@PathParam`、`@Json`、`JoyHandlers.registerTo` 等）参见 [路由宏](macro.md#七完整示例) 与 [服务启动](starter.md#八完整示例)。

### 2. 构建与运行

```bash
# 更新依赖
cjpm update

# 构建项目
cjpm build

# 运行示例
cd examples
cjpm run --name examples.simple
cjpm run --name examples.macros
cjpm run --name examples.rest
cjpm run --name examples.tls
```

## 核心功能一览

下面只列出功能入口；详细用法、配置与完整示例请通过链接查看对应文档，避免在多处重复同一份说明。

| 功能 | 说明 | 详细文档 |
|------|------|----------|
| 服务启动 | `JoyBoot` 配置加载、TLS/HTTP2、生命周期回调；`Joy` 直接启动与优雅关闭 | [starter.md](starter.md) |
| 路由 | 四种路由模式、优先级、分组、中间件继承、路由调试 | [routing.md](routing.md) |
| 请求处理 | Handler 三种实现方式、参数绑定宏、`JoyContext` 响应方法 | [handler.md](handler.md) |
| 路由宏 | `@Get`/`@Post` 等 Handler 宏、参数宏、`@Middleware` 宏、`registerTo()` | [macro.md](macro.md) |
| Middleware | 注册方式、内置中间件、自定义中间件、完整示例 | [middleware.md](middleware.md) |
| 服务框架 | `ServiceContainer`、内置服务、在 Handler/Middleware 中获取服务 | [service.md](service.md) |
| IoC 服务 | `@Component`、`@Controller`、`@Autowired`、`@Value`、Bean 生命周期 | [ioc.md](ioc.md) |
| 配置服务 | 多源加载、配置引用表达式、绑定到对象、自定义加载器 | [config.md](config.md) |
| 调度任务 | `@Scheduled`、crontab 表达式、`ScheduleContext` | [schedule.md](schedule.md) |
| 事件总线 | 发布订阅、优先级、通配符、三种发布模式 | [eventbus.md](eventbus.md) |
| Http 客户端 | 链式构建、Basic/Token/OAuth2 认证、重试、SSE | [httpx.md](httpx.md) |
| ORM | 连接池、方言、SQL 构建器、实体映射宏、链式 CRUD、事务 | [orm.md](orm.md) |
| 认证 | Basic、Token、JWT、OAuth2 四种认证方式 | [authentication.md](authentication.md) |
| 参数绑定 | `@Bind` 宏、数据源、类型转换、默认值、与校验集成 | [binding.md](binding.md) |
| JSON | `@Json`/`@JsonField`/`@ToJson`、多态、Schema 生成、Any 类型 | [json.md](json.md) |
| 校验 | `@Valid`、内置约束宏、嵌套校验、函数参数校验 | [validation.md](validation.md) |
| 日志 | 日志宏、`JoyLoggerFactory`、`AccessLog` 中间件 | [logger.md](logger.md) |
| 分块传输 | Chunked 分块编码与 SSE 事件推送 | [chunked.md](chunked.md) |
| 文件服务器 | 静态文件、目录浏览、断点续传、缓存控制、附件下载 | [fileserver.md](fileserver.md) |
| WebSocket | 握手、消息收发、Origin 白名单、SubProtocol | [websocket.md](websocket.md) |
| MultiPart | multipart/form-data 解析、文件缓存、自定义流式处理 | [multipart.md](multipart.md) |
| MCP | Tool/Resource/Prompt 组件、SSE 与 StreamableHttp 传输 | [mcp.md](mcp.md) |
| 内置中间件 | CORS、CSRF、Security、Session、RequestId、NoCache | 见下方「详细使用指导」 |

## 部署与运行

### 1. 构建项目

```bash
cd your-project-dir

# 构建生产版本
cjpm build

# 构建调试版本
cjpm build -g
```

### 2. 运行项目

```bash
# 直接运行
cjpm run

# 后台运行
nohup cjpm run &
```

### 3. 部署建议

- 使用 Docker 容器化部署
- 配置反向代理（如 Nginx）
- 启用 HTTPS
- 监控应用性能

## 开发实践建议

### 1. 代码规范

- 类名使用 PascalCase，方法名和变量名使用 camelCase
- 类尽可能不要定义为 public，只对外暴露最小的 API
- 实现一个功能的类与其关联类可以放在一个文件中，但每个类要职责单一

### 2. 错误处理

使用 `ExceptionHandler` 中间件统一处理异常，配置方式参见 [Middleware 内置中间件](middleware.md#五内置中间件)。

### 3. 日志记录

使用 `@JoyCreateLogger` 与 `@JoyLogXxx` 宏输出日志，用法参见 [日志宏](logger.md#二使用日志宏)。

## 常见问题

### 1. 宏不生效

- 确保正确导入 `cjoy.macros.*`
- 检查宏使用是否符合语法要求
- 重新构建项目
- 确认在 `main()` 中调用了 `JoyHandlers.registerTo(joy)` / `JoyMiddlewares.registerTo(joy)`，参见 [注册宏生成的 Handlers](handler.md#七注册宏生成的-handlers)

### 2. 路由不匹配

- 检查路由是否正确注册（参见 [路由注册](routing.md#三路由注册)）
- 检查请求方法是否匹配
- 检查路由参数是否正确

### 3. 参数绑定失败

- 检查参数类型是否匹配
- 检查参数名是否正确
- 检查请求体格式是否正确
- 参见 [参数绑定](binding.md) 与 [校验](validation.md)

### 4. 验证失败

- 检查验证注解是否正确
- 检查验证规则是否符合要求
- 查看验证错误信息

---

## 详细使用指导

### 核心功能

- [服务启动](starter.md)
- [路由](routing.md)
- [请求处理](handler.md)
- [Middleware](middleware.md)
- [路由宏](macro.md)
- [服务框架](service.md)

### 基础服务

- [IoC 服务](ioc.md)
- [配置服务](config.md)
- [调度任务](schedule.md)
- [事件总线](eventbus.md)
- [Http 服务](httpx.md)
- [ORM](orm.md)

### 安全认证

- [认证概述](authentication.md)
- [Basic 认证](authentication.md#一basic认证)
- [Token 认证](authentication.md#二token认证)
- [JWT 认证](authentication.md#三jwt认证)
- [OAuth2 认证](authentication.md#四oauth2认证)
- [CORS 中间件](cors.md)
- [CSRF 中间件](csrf.md)
- [Security 中间件](security.md)
- [Session](session.md)
- [RequestId 中间件](requestid.md)
- [NoCache 中间件](nocache.md)

### 辅助工具

- [日志](logger.md)
- [参数绑定](binding.md)
- [JSON](json.md)
- [校验](validation.md)

### 协议扩展

- [分块传输](chunked.md)
- [文件服务器](fileserver.md)
- [WebSocket](websocket.md)
- [MultiPart](multipart.md)
- [MCP](mcp.md)
