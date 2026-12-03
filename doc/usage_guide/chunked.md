# 分块传输

CJoy 提供分块传输（Chunked）和 SSE（Server-Sent Events）支持，用于大数据流式响应或实时事件推送场景。

## 概述

CJoy 分块传输系统基于以下核心概念设计：

- **分块传输**：支持 HTTP 分块编码（Chunked）发送大文件
- **SSE 服务推送**：支持 Server-Sent Events 服务，用于实时事件推送
- **零拷贝**：数据写入直接到 HTTP 响应流，零内存拷贝
- **类型泛型**：支持字符串、字节数组、字节流、JSON 对象等
- **链式调用**：响应方法支持链式调用，如 `.json(obj).header(h, v).status(200)`

核心类型定义：
- `ChunkedWriter` / `JoyChunkedWriter`：分块响应写入器（类），参见 [chunked.cj](../../src/framework/chunked/chunked.cj)
- `JoySseBuilder`：SSE 事件构建器，参见 [sse.cj](../../src/framework/chunked/sse.cj)
- `JoySseEmitter`：SSE 事件发送器（类），参见 [sse.cj](../../src/framework/chunked/sse.cj)

---

## 一、Chunked 分块传输

### 1.1 JoyChunkedWriter 接口

`JoyChunkedWriter` 是 `ChunkedWriter` 的子类（不是接口），提供 `write(data: String)`、`write(data: Array<Byte>)`、`writeJson<T>(data: T)` 三个写入方法，均返回 `JoyChunkedWriter` 以支持链式调用；基类还提供 `header(name, value)` 与 `end()`。完整定义参见 [chunked.cj](../../src/framework/chunked/chunked.cj)。

### 1.2 创建 ChunkedWriter

```cangjie
// 通过 JoyContext 创建 ChunkedWriter
let writer = ctx.chunkedWriter()
```

### 1.3 基本用法

```cangjie
// 写入字符串
writer.write("Hello, World!")

```

### 1.4 链式调用

```cangjie
// 写入 JSON（自动序列化）
writer.writeJson(UserInfo())

// 写入 JSON 与 Header
writer.writeJson(userInfo).header("Some-Header", "xxxx")
```

### 1.5 写入字节流

```cangjie
// 写入字节数组（writer 本身没有 flush() 方法）
let bytes = [72u, 101u, 108u]
writer.write(bytes)

// 写入字节流
try (file = File("/path/to/file.txt", Read)) {
    writer.write(readToEnd(file))
}

```

---

## 二、JoySseEmitter SSE 事件发送

### 2.1 JoySseEmitter 接口

`JoySseEmitter` 是 `ChunkedWriter` 的子类（不是接口），其 `sendEvent(data: JoySseBuilder)` 接收构建好的 SSE 事件并返回 `JoySseEmitter`。完整定义参见 [sse.cj](../../src/framework/chunked/sse.cj)。

### 2.2 创建 SseEmitter

```cangjie
// 通过 JoyContext 创建 SseEmitter
let emitter = ctx.eventEmitter()
```

### 2.3 基本用法

```cangjie
// 发送事件
emitter.sendEvent(JoySseBuilder().data("message"))
```

## 三、JoyContext 扩展方法

`JoyContext` 提供以下分块传输相关的方法：

| 函数 | 说明 |
|---|---|---|
| `chunkedWriter()` | 创建 ChunkedWriter 实例 |
| `eventEmitter()` | 创建 SSE 事件发送器实例 |


## 四、路由注册

### 4.1 Chunked 路由

```cangjie
// 注册 /chunked 路由
router.get("/stream", { ctx: JoyContext =>
    let writer = ctx.chunkedWriter()
    writer.writeJson(["line1", "line2"]).end()
})
```

### 4.2 SSE 路由

```cangjie
// 注册 /sse 路由
router.get("/events", { ctx: JoyContext =>
    let emitter = ctx.eventEmitter()
    let counter = SyncCounter(1)
    spawn {
        for (num in 1..10) {
            emitter.sendEvent(JoySseBuilder().data("${num}"))
            sleep(Duration.millisecond*200)
        }
        counter.dec()
    }
    counter.waitUntilZero()
    emitter.end()
})
```

## 五、完整示例

```cangjie
import std.io.{File, InputStream}
import stdx.net.http.{HttpContext, HttpStatusCode}
import cjoy.*
import cjoy.macros.*

@Get[path = "/stream"]
func streamFile(ctx: JoyContext): String {
    // 创建 ChunkedWriter
    let writer = ctx.chunkedWriter()

    try {
        try (file = File("/path/to/file.txt", Read)) {
            // 写入文件流
            writer.write(readToEnd(file))
        }
        return "stream complete"
    } catch (e: IOException) {
        e.printStackTrace()
        return "stream error: ${e.message}"
    }
}

@Post[path = "/upload"]
func uploadFile(ctx: JoyContext): String {
    let writer = ctx.chunkedWriter()

    try {
        // 获取请求体大小
        let contentLength = ctx.httpContext.request.bodySize.getOrThrow()

        // 限制大小
        if (contentLength > 10 * 1024 * 1024) {
            ctx.status(413)
            return "File too large"
        }

        // 写入文件流
        try (file = File("/path/to/file.txt", Read)) {
            // 写入文件流
            writer.write(readToEnd(file))
        }
        return "Upload successful"
    } catch (e: IOException) {
        e.printStackTrace()
        return "Upload error: ${e.message}"
    }
}

@Get[path = "/sse"]
func sseHandler(ctx: JoyContext): String {
    let emitter = ctx.eventEmitter()
    // sendEvent 接收 JoySseBuilder，构建器自动添加 data: 等 SSE 字段前缀
    for (num in 1..10) {
        emitter.sendEvent(JoySseBuilder().event("num").data("{\"num\":\"${num}\"}"))
    }
    emitter.end()
    return "SSE complete"
}
```

```cangjie
main(): Int64 {
    let joy = Joy.default()

    // 注册路由
    joy.router.get("/stream", streamFile)
    joy.router.post("/upload", uploadFile)
    joy.router.get("/sse", sseHandler)

    joy.run("127.0.0.1", 18881)
    return 0
}
```

## 六、注意事项

1. **JSON 序列化**：使用 `writeJson<T>()` 方法时，对象必须实现 `JsonSerializable` 接口

2. **SSE 发送**：`sendEvent()` 接收 `JoySseBuilder`，构建器会自动为每行数据添加 `data: ` 前缀，并可设置 `event:`、`id:`、`retry:` 字段（见 [sse.cj](../../src/framework/chunked/sse.cj)）

3. **重试间隔**：SSE 重连间隔通过 `JoySseBuilder.retry(ms)` 写入 `retry:` 字段，而不是 `Retry-After` 响应头

4. **响应头设置**：使用 `header()` 方法时，会设置响应头（如 Content-Type、Retry-After）

5. **Writer 生命周期**：`ChunkedWriter` 实例的生命周期与请求响应绑定，请求结束后 Writer 自动失效

6. **并发安全**：`JoyChunkedWriter` 是线程不安全的，但底层的流和连接需要并发安全考虑


----
<< [返回](../../README.md#使用指导)