# Http服务

CJoy 提供完整的HTTP客户端功能，支持多种认证方式、重试机制和自定义扩展。

## 概述

CJoy HTTP客户端系统基于以下核心概念设计：

- **链式构建**：支持装饰器模式的客户端构建
- **多种认证**：支持Basic、Token、OAuth2等认证方式
- **重试机制**：内置重试和超时处理
- **HTTPS支持**：完整的SSL/TLS证书处理
- **请求类型**：支持JSON、表单、文件上传等请求类型
- **响应处理**：完整的响应解析和类型转换
- **扩展性**：支持自定义认证和拦截器

### 核心接口定义
- `JoyHttpClient`：HTTP客户端接口，参见 [httpx_api.cj](../../src/httpx/httpx_api.cj)
- `JoyHttpRequest`：HTTP请求封装，参见 [request.cj](../../src/httpx/request.cj)
- `JoyHttpResponse`：HTTP响应封装，参见 [response.cj](../../src/httpx/response.cj)
- `JoyHttpClientService`：支持连接池的客户端实现，参见 [client.cj](../../src/httpx/client.cj)
- 认证与重试装饰器：`basic_auth.cj`、`token_auth.cj`、`retry.cj`（均在 `../../src/httpx/` 下）

### 请求类型支持

| 请求类型 | 支持状态 | 说明 |
|----------|----------|------|
| GET/POST/PUT/DELETE | ✅ | 标准HTTP方法 |
| JSON请求 | ✅ | 自动序列化/反序列化 |
| 表单请求 | ✅ | x-www-form-urlencoded |
| 文件上传 | ✅ | multipart/form-data |
| 自定义头 | ✅ | 完全控制请求头 |
| 超时设置 | ✅ | 连接和读取超时 |

---

## 一、基础使用

### 1.1 客户端创建与配置

```cangjie
import std.net.{SocketAddress, TcpSocket}
import stdx.net.http.ClientBuilder
import stdx.net.tls.TlsClientConfig
import cjoy.httpx.*

// 基础HTTP客户端
var client = JoyHttpClientService("https://api.example.com")

// 配置超时和证书处理
client = JoyHttpClientService("https://api.example.com", budilerFn: (url: String, verify: Bool) =>
    let cb = ClientBuilder()
    if (url.startsWith("https")) {
        var config = TlsClientConfig()
        if (!verify) {
            config.verifyMode = TrustAll
        }
        cb.tlsConfig(config)
    }
    let socketConnector = {
        sa: SocketAddress =>
            let socket = TcpSocket(sa)
            socket.readTimeout = Duration.minute
            socket.writeTimeout = Duration.minute
            socket.connect(timeout: Duration.minute)
            return socket
    }
    cb.readTimeout(Duration.minute)
    cb.connector(socketConnector)
)
```

### 1.2 服务注册与使用

```cangjie
import cjoy.*
import cjoy.httpx.*

main(): Int64 {
    let joy = Joy.default()
    
    // 注册HTTP客户端服务
    let client = JoyHttpClientService("https://jsonplaceholder.typicode.com")
    joy.addService("apiClient", client)
    
    joy.router.get("/users/{id}", {ctx: JoyContext =>
        // 从服务容器获取客户端
        let apiClient = ctx.getService<JoyHttpClient>("apiClient").getOrThrow()
        let userId = ctx.getParam("id") ?? "1"
        
        // 发送GET请求
        let response = apiClient.get(ctx, "/users/${userId}")
        
        if (response.status == 200) {
            if (let Some(user) <- response.json<UserInfo>()) {
                ctx.json(user)
            } else {
                ctx.status(502).string("响应解析失败")
            }
        } else {
            ctx.status(response.status).string("获取用户信息失败")
        }
    })
    
    joy.run("127.0.0.1", 18881)
    return 0
}
```

### 1.3 请求发送方式

#### GET请求
```cangjie
@Get[path = "/fetch"]
func fetchData(ctx: JoyContext): Unit {
    let client = ctx.getService<JoyHttpClient>("apiClient").getOrThrow()
    
    // 带查询参数的GET请求
    let queries = HashMap<String, String>([
        ("page", "1"),
        ("limit", "20"),
        ("search", "keyword")
    ])
    
    let response = client.get(ctx, "/users", queries: queries)
    
    if (response.status == 200) {
        // json<T>() 返回 ?T，需解包后再写回响应
        if (let Some(users) <- response.json<Array<UserInfo>>()) {
            ctx.json(users)
        }
    } else {
        ctx.status(response.status).json(ErrorResponse(
            message: "获取数据失败: ${response.status}"
        ))
    }
}
```

#### POST JSON请求
```cangjie
@Post[path = "/create"]
func createResource(ctx: JoyContext): Unit {
    let client = ctx.getService<JoyHttpClient>("apiClient").getOrThrow()
    
    let newResource = Resource(
        name: "New Resource",
        description: "Created via API"
    )
    
    // 自动JSON序列化
    let response = client.post(ctx, "/resources", body: newResource)
    
    if (response.status == 201) {
        let created = response.json<Resource>()
        ctx.status(201).json(created)
    } else {
        ctx.status(response.status).json(ErrorResponse(
            message: "创建失败: ${response.text}"
        ))
    }
}
```

#### 表单提交
```cangjie
import stdx.encoding.url.Form

@Post[path = "/submit"]
func submitForm(ctx: JoyContext): Unit {
    let client = ctx.getService<JoyHttpClient>("apiClient").getOrThrow()
    
    let formData = Form()
    form.add("username", "testuser")
    form.add("password", "example-password")
    form.add("remember", "true")

    // 表单编码提交（方法名为 postform，参数为 form）
    let response = client.postform(ctx, "/login", formData)
    
    if (response.status == 200) {
        let result = response.json<LoginResponse>()
        ctx.json(result)
    } else {
        ctx.status(response.status).string("登录失败")
    }
}
```

#### PUT/PATCH/DELETE
```cangjie
@Put[path = "/update/{id}"]
func updateResource(ctx: JoyContext): Unit {
    let client = ctx.getService<JoyHttpClient>("apiClient").getOrThrow()
    let resourceId = ctx.getParam("id") ?? ""
    
    let updateData = ResourceUpdate(
        name: "Updated Resource",
        version: 2
    )
    
    let response = client.put(ctx, "/resources/${resourceId}", body: updateData)
    
    if (response.status == 200) {
        if (let Some(resource) <- response.json<Resource>()) {
            ctx.json(resource)
        }
    } else {
        ctx.status(response.status).json(ErrorResponse(
            message: "更新失败"
        ))
    }
}

@Delete[path = "/delete/{id}"]
func deleteResource(ctx: JoyContext): Unit {
    let client = ctx.getService<JoyHttpClient>("apiClient").getOrThrow()
    let resourceId = ctx.getParam("id") ?? ""
    
    let response = client.delete(ctx, "/resources/${resourceId}")
    
    if (response.status == 204 || response.status == 200) {
        ctx.status(204).string("删除成功")
    } else {
        ctx.status(response.status).json(ErrorResponse(
            message: "删除失败"
        ))
    }
}
```

## 二、认证与安全

### 2.1 Basic认证

```cangjie
@Post[path = "/basic-auth"]
func basicAuthExample(ctx: JoyContext): Unit {
    let baseClient = JoyHttpClientService("https://httpbin.org")
    
    // 添加Basic认证
    let authClient = BasicAuthClient(
        http: baseClient,
        username: "testuser",
        password: "example-password"
    )
    
    let response = authClient.get(ctx, "/basic-auth/user/pass")
    
    if (response.status == 200) {
        if (let Some(data) <- response.json<HashMap<String, String>>()) {
            ctx.json(data)
        }
    } else {
        ctx.status(response.status).string("认证失败")
    }
}
```

### 2.2 Token认证

```cangjie
@Get[path = "/token-auth"]
func tokenAuthExample(ctx: JoyContext): Unit {
    let baseClient = JoyHttpClientService("https://api.example.com")
    
    // 添加Token认证
    let token = ctx.getHeader("Authorization")?.replace("Bearer ", "") ?? ""
    let authClient = TokenAuthClient(
        http: baseClient,
        token: token
    )
    
    let response = authClient.get(ctx, "/protected/profile")
    
    if (response.status == 200) {
        if (let Some(profile) <- response.json<UserProfile>()) {
            ctx.json(profile)
        }
    } else {
        ctx.status(401).json(ErrorResponse(
            message: "Token无效或已过期"
        ))
    }
}
```

### 2.3 自定义认证

`JoyHttpClient` 唯一需要实现的方法是 `send(ctx: Context, request: JoyHttpRequest)`，其余 `get`/`post` 等方法都有默认实现。自定义认证采用装饰器模式，与框架内置的 `BasicAuthClient`、`TokenAuthClient` 一致：

```cangjie
import cjoy.context.Context
import cjoy.httpx.*

class CustomAuthClient <: JoyHttpClient {
    private let _baseClient: JoyHttpClient
    private let _apiKey: String

    public init(baseClient: JoyHttpClient, apiKey: String) {
        _baseClient = baseClient
        _apiKey = apiKey
    }

    public func send(ctx: Context, request: JoyHttpRequest): JoyHttpResponse {
        request.header("X-API-Key", _apiKey)
        request.header("X-Request-ID", generateRequestId())

        let response = _baseClient.send(ctx, request)
        // 处理认证失败响应（注意请求体需可重放）
        if (response.status == 401) {
            let newToken = refreshToken()
            if (newToken != "") {
                request.header("Authorization", "Bearer ${newToken}")
                return _baseClient.send(ctx, request)
            }
        }
        response
    }

    private func refreshToken(): String {
        // Token刷新逻辑（业务自定义）
        "new_token_123"
    }

    private func generateRequestId(): String {
        "req_${DateTime.now().toUnixTimeStamp().toSeconds()}"
    }
}
```

## 三、高级功能

### 3.1 重试机制

```cangjie
@Post[path = "/retry-example"]
func retryExample(ctx: JoyContext): Unit {
    let baseClient = JoyHttpClientService("https://api.example.com")
    
    // maxRetries 表示总尝试次数（含首次请求），仅对 500/502/503/504 且请求体可重放时重试
    let retryClient = RetryClient(http: baseClient, maxRetries: 3)

    let response = retryClient.post(ctx, "/flaky-endpoint", body: "retry_test")

    if (response.status == 200) {
        ctx.json(SuccessResponse(message: "请求成功"))
    } else {
        ctx.status(response.status).json(ErrorResponse(message: "重试后仍然失败"))
    }
}
```

### 3.2 文件上传

框架没有 `JoyHttpMultiPart` 类型；multipart 请求通过 `JoyHttpRequest.multiPart` 构建，写入器用法参见 [writer.cj](../../src/multipart/writer.cj)。

```cangjie
import std.fs.{Path, exists, File, OpenMode}
import std.io.readToEnd
import cjoy.httpx.*

@Post[path = "/upload-file"]
func uploadFile(ctx: JoyContext): Unit {
    let baseClient = JoyHttpClientService("https://api.example.com")

    // 读取文件
    let filePath = Path("./example.txt")
    if (!exists(filePath)) {
        ctx.status(400).string("文件不存在")
        return
    }

    try (file = File(filePath, OpenMode.Read)) {
        let fileContent = readToEnd(file)

        // 构建 multipart 请求（multiPart 自动设置 Content-Type）
        let request = JoyHttpRequest.of("/upload").multiPart({ writer =>
            writer.createFormField("description").writePartData("Example file upload".toArray())
            writer.createFromFile("file", "example.txt", contentType: "text/plain")
                .writePartData(fileContent)
        })
        let response = baseClient.send(ctx, request)

        if (response.status == 200) {
            if (let Some(result) <- response.json<UploadResponse>()) {
                ctx.json(result)
            }
        } else {
            ctx.status(response.status).json(ErrorResponse(message: "文件上传失败"))
        }
    }
}
```

### 3.3 流式请求

框架没有 `JoyHttpClientConfig`，流式响应直接通过 `JoyHttpResponse.data`（输入流）或 `eventStream`（SSE）读取；读取完毕后调用 `close()` 归还连接，参见 [response.cj](../../src/httpx/response.cj)。

```cangjie
@Get[path = "/stream-response"]
func streamResponse(ctx: JoyContext): Unit {
    let client = JoyHttpClientService("https://api.example.com")
    let response = client.get(ctx, "/large-data")

    if (response.status == 200) {
        let stream = response.data
        var buffer = Array<Byte>(8192)
        var totalRead = 0

        while (true) {
            let readCount = stream.read(buffer)
            if (readCount <= 0) {
                break
            }

            totalRead += readCount
            // 处理读取的数据块...
            processStreamChunk(buffer[..readCount])

            if (totalRead % (1024 * 1024) == 0) {
                println("已读取: ${totalRead} bytes")
            }
        }
        response.close()

        ctx.json(SuccessResponse(message: "流式处理完成", totalBytes: totalRead))
    }
}
```

### 3.4 响应处理

```cangjie
@Get[path = "/advanced-response"]
func advancedResponseExample(ctx: JoyContext): Unit {
    let client = ctx.getService<JoyHttpClient>("apiClient").getOrThrow()
    let response = client.get(ctx, "/complex-endpoint")
    
    // 获取响应状态码
    let statusCode = response.status
    println("状态码: ${statusCode}")
    
    // 获取响应头（JoyHttpResponse 提供 headers/contentType 属性，没有 header() 方法）
    let contentType = response.contentType
    let contentLength = response.headers.getFirst("Content-Length") ?? "unknown"
    println("Content-Type: ${contentType}")
    println("Content-Length: ${contentLength}")
    
    // 获取所有响应头
    let allHeaders = response.headers
    println("所有响应头:")
    for ((key, value) in allHeaders) {
        println("  ${key}: ${value}")
    }
    
    // 处理JSON响应
    if (statusCode >= 200 && statusCode < 300) {
        if (contentType.contains("application/json")) {
            let data = response.json<ComplexResponse>()
            ctx.json(SuccessResponse(
                data: data,
                headers: allHeaders
            ))
        } else {
            let text = response.text
            ctx.json(SuccessResponse(
                data: text,
                type: "text"
            ))
        }
    } else {
        // 处理错误响应
        let errorText = response.text
        ctx.status(statusCode).json(ErrorResponse(
            code: "${statusCode}",
            message: errorText
        ))
    }
}
```

## 四、自定义扩展

### 4.1 拦截器模式

框架没有 `JoyHttpClientInterceptor` / `HttpClientChain` 类型，日志等横切逻辑通过实现 `JoyHttpClient.send` 的装饰器完成（与认证装饰器相同）：

```cangjie
import cjoy.context.Context
import cjoy.httpx.*

class LoggingHttpClient <: JoyHttpClient {
    private let _baseClient: JoyHttpClient

    public init(baseClient: JoyHttpClient) {
        _baseClient = baseClient
    }

    public func send(ctx: Context, request: JoyHttpRequest): JoyHttpResponse {
        let startTime = DateTime.now()
        let response = _baseClient.send(ctx, request)
        let duration = (DateTime.now() - startTime).toMilliseconds()

        println("请求完成: status=${response.status}, 耗时=${duration}ms")
        if (response.status >= 500) {
            println("服务器错误，触发告警...")
        }
        response
    }
}
```

`JoyHttpRequest` 的构造器是包内可见的，需用 `JoyHttpRequest.of(path)` 创建，参见 [request.cj](../../src/httpx/request.cj)。

### 4.2 连接池管理

框架没有独立的 `ConnectionPool` 类型；`JoyHttpClientService` 内部基于 stdx `Client` 的连接池工作，默认池大小为 100（见 [client.cj](../../src/httpx/client.cj) 的 `defaultNoVerifyHttpCert`）。需要调整池大小或超时等参数时，通过 `budilerFn` 配置 `ClientBuilder`，无需自行管理连接生命周期。

### 4.3 配置选项详解

框架没有 `JoyHttpClientConfig`/`ProxyConfig`/`RetryConfig`。客户端级配置通过 `JoyHttpClientService` 的 `verify`、`budilerFn` 参数（见 [client.cj](../../src/httpx/client.cj)）完成；单次请求超时通过 `JoyHttpRequest.timeout` 设置；重试通过 `RetryClient(maxRetries:)` 包装；HTTPS 证书验证默认开启，可传 `verify: false` 关闭。

```cangjie
import std.net.{SocketAddress, TcpSocket}
import stdx.net.http.ClientBuilder
import cjoy.httpx.*

// 自定义构建器：限制读取超时与连接池大小
let client = JoyHttpClientService("https://api.example.com", budilerFn: { url: String, verify: Bool =>
    let cb = ClientBuilder()
    cb.readTimeout(Duration.minute)
    cb.poolSize(20)
    cb.connector({ sa: SocketAddress =>
        let socket = TcpSocket(sa)
        socket.connect(timeout: Duration.second * 15)
        socket
    })
    cb
})

// 单次请求超时
let request = JoyHttpRequest.of("/slow").get().timeout(Duration.second * 10)
let response = client.send(ctx, request)
```

## 五、性能优化与注意事项

### 5.1 性能优化策略

| 优化策略 | 说明 | 实现方式 |
|-----------|------|----------|
| **连接复用** | 复用HTTP连接减少握手开销 | 使用连接池或Keep-Alive |
| **并发控制** | 控制并发请求数量避免资源耗尽 | 设置合理的连接池大小 |
| **请求合并** | 将多个小请求合并为一个大请求 | 实现批量操作接口 |
| **缓存响应** | 缓存不常变化的响应数据 | 实现本地缓存机制 |
| **压缩传输** | 启用gzip压缩减少传输量 | 设置Accept-Encoding头 |

### 5.2 错误处理最佳实践

```cangjie
import std.net.SocketException
import std.core.TimeoutException

@Get[path = "/robust-request"]
func robustRequest(ctx: JoyContext): Unit {
    let client = ctx.getService<JoyHttpClient>("apiClient").getOrThrow()
    
    try {
        let response = client.get(ctx, "/data")
        
        match (response.status) {
            case s where s >= 200 && s < 300 =>
                // 成功响应处理
                let data = response.json<ApiResponse>()
                ctx.json(SuccessResponse(data: data))
                
            case s where s >= 400 && s < 500 =>
                // 客户端错误
                ctx.status(response.status).json(ErrorResponse(
                    code: "CLIENT_ERROR",
                    message: "请求参数错误: ${response.text}"
                ))
                
            case s where s >= 500 && s < 600 =>
                // 服务器错误，可以重试
                ctx.status(503).json(ErrorResponse(
                    code: "SERVICE_UNAVAILABLE",
                    message: "服务暂时不可用，请稍后重试"
                ))
                
            case _ =>
                ctx.status(response.status).json(ErrorResponse(
                    code: "UNKNOWN_ERROR",
                    message: "未知错误"
                ))
        }
        
    } catch (e: SocketException) {
        ctx.status(503).json(ErrorResponse(
            code: "NETWORK_ERROR",
            message: "网络连接失败: ${e.message}"
        ))
        
    } catch (e: TimeoutException) {
        ctx.status(408).json(ErrorResponse(
            code: "TIMEOUT_ERROR",
            message: "请求超时"
        ))
        
    } catch (e: Exception) {
        ctx.status(500).json(ErrorResponse(
            code: "INTERNAL_ERROR",
            message: "内部服务器错误: ${e.message}"
        ))
    }
}
```

### 5.3 注意事项

| 注意事项 | 说明 | 最佳实践 |
|----------|------|----------|
| **资源清理** | 确保连接和流正确关闭 | 使用try-with-resources或显式清理 |
| **超时设置** | 合理设置连接和读取超时 | 根据网络环境和业务需求调整 |
| **HTTPS证书** | 生产环境需要验证证书有效性 | 开发环境可适当放宽限制 |
| **重试策略** | 避免无限重试导致雪崩效应 | 实现指数退避和最大重试限制 |
| **监控日志** | 记录请求响应和性能指标 | 实现完整的请求链路追踪 |
| **并发限制** | 避免过多并发请求导致资源耗尽 | 根据服务能力设置合理并发数 |

---
<< [返回](../../README.md#使用指导)