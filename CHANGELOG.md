Changelog
------

# v1.1.1

- 修复：数值范围校验优先按目标类型精确比较，避免大整数在 Float64 下丢失精度导致越界值通过校验
- 修复：JSON-RPC 在分支派发前统一校验 result/error 与 method 的互斥关系，拒绝非法请求与通知
- 修复：MCP SSE 客户端将 verify 选项透传到 SSE 连接，使证书校验配置真正生效
- 修复：OAuth2 重定向保留 code 响应原有 query 与 fragment，刷新令牌时校验客户端密钥
- 修复：FileServer 对越界 Range 请求返回 416 与 Content-Range，并对 200 响应设置 Accept-Ranges
- 修复：JSON 子类型 discriminator 正确转义、显式 required 与不支持的 Any 值处理
- 修复：绑定与校验按 Unicode 字符计数并支持可选集合元素，修正窄数值类型边界校验
- 修复：宏属性值诊断、常量时间比较复用及安全、认证相关边界问题
- 重构：OAuth2 配置改用配置对象并抽取协议常量，启动引导代码拆分为配置、服务与日志模块
- 变更：版本升级至 v1.1.1，README 版本号同步更新
- 增强：补充覆盖上述修复的回归测试，全量 1046 项用例通过（1044 通过、2 跳过）

# v1.1.0

- 特性：新增 ORM 模块，支持方言抽象、连接池配置、实体宏、CRUD、关联查询与事务
- 特性：新增 sqlite_driver 集成测试，覆盖会话、实体增删改查、过滤、JOIN、事务与主键生成等场景（1000+ 用例）
- 特性：ORM 查询支持 forUpdate/forShare 行锁，并按方言适配（MySQL/PostgreSQL FOR SHARE、MariaDB LOCK IN SHARE MODE、SQLite 不支持时抛异常）
- 特性：QueryMapperSpec 支持多种 JOIN 类型（INNER/LEFT/RIGHT/FULL/CROSS），保留原有 join 接口兼容
- 修复：Optional 字段绑定查询结果时解包类型处理，加固数据源设置与类型绑定
- 变更：版本升级至 v1.1.0，README 用例数更新为 1000+

# v1.0.6

- 修复：修正安全、Range 请求、multipart 与校验逻辑，并修正畸形/越界 Range 请求的状态码映射
- 修复：加固 httpx 流式响应、IoC 按名查找、事件总线订阅顺序与配置环境变量键
- 修复：隔离 websocket 回调并修正 Windows 下失败的测试
- 特性：新增 ProxyLogger，支持在 main 启动后注册 LoggerCreator 时重新委托已创建的 Logger
- 特性：新增自定义 Logger 示例（examples/src/customlogger）
- 重构：将 tree、api、chunked、fs 与 route 实现拆分为独立子包，并通过 pkg.cj 重新导出保持兼容
- 变更：附件下载统一走 JoyContext.attachment，downloadAttachment 保留为兼容包装
- 变更：测试文件改用系统临时目录生成，兼容 Linux 与 Windows
- 增强：补充上述修复与重构的回归测试

# v1.0.5

- 修复：修正路由树正则空值匹配与匹配失败后的错误回退，避免空参数绕过约束
- 修复：修正 TimeoutCache 过期判断反转与超时回调缺失，避免 MCP 客户端响应被丢弃
- 修复：修正 SSE 字段前缀解析、多行 data 拼接、EOF 待处理事件与纯注释事件处理
- 修复：修正 WebSocket onOpen 异常连接泄漏、分片帧状态、关闭状态码校验与异常断线 onClose
- 修复：修正 MCP 事件存储并发与重复事件 ID、实时事件缺少 ID、畸形 JSON 解析错误、会话用户绑定与 keepalive 退出
- 修复：修正 MCP 客户端协商协议版本未透传与 SSE data 前缀解析错误
- 修复：修正 OAuth2 隐式流程 redirect fragment 注入、错误回调钩子失效、Bearer 大小写与零有效期授权码
- 修复：为密码、客户端密钥、PKCE 与 CSRF 令牌比较引入常量时间比较
- 修复：修正 Host 白名单对 IPv6 与带端口条目的处理，HTTPS 证书校验默认开启
- 修复：新增会话 ID 轮换接口并在认证后刷新 Cookie，避免会话固定攻击
- 修复：修正循环配置引用导致的栈溢出、prototype Bean 按名注入、初始化失败无法重试与后置函数重复注册
- 修复：修正目录列表链接、多范围 HEAD 响应头、空文件 Range 响应、MIME 大小写与 multipart 同名文件处理
- 修复：修正 RetryClient 连接泄漏、仅重试 500 与不可重放请求体被重复发送的问题
- 变更：按函数 50 行、生产文件 650 行、嵌套 5 层的规则重构代码，并将规则写入 AGENTS.md
- 变更：testdata 配置文件统一移入 testdata/config 目录，清理测试中的敏感占位信息
- 增强：补充上述修复的回归测试，全量 889 项用例全部通过

# v1.0.4

- 修复：修正 JSON 数字、字符、时间与 Schema 处理
- 修复：修正 IoC 控制器宏、Bean 生命周期与依赖深度处理
- 修复：修正认证、CORS、CSRF 与安全中间件处理
- 修复：增强 JWT 校验并修正定时任务调度
- 修复：修正绑定、校验与事件订阅处理
- 修复：修正文件会话数据一致性与路径处理，防止路径穿越
- 修复：修正配置加载、合并与键名转换，以及启动配置接线
- 修复：修正文件服务范围请求、缓存与 MIME 处理
- 修复：修正 OAuth2 令牌、作用域与校验问题
- 修复：修正 multipart 解析与文件处理
- 修复：修正 MCP 客户端请求 ID、协议协商、参数默认值与 DNS 重绑定保护
- 增强：完善 MCP Streamable HTTP 会话、事件重放与流生命周期管理，新增流模式客户端
- 修复：修复失败的测试用例，补充回归测试

# v1.0.3

- 修复：修正客户端 IP 解析与 IPv6 远程地址处理
- 修复：修正 405/OPTIONS 分发，并保留 OPTIONS 请求的分组中间件
- 修复：修正分块传输与 Expect: 100-continue 请求体读取
- 修复：修正不区分大小写路由破坏参数与正则的问题
- 修复：修正文件/附件未找到时的处理
- 修复：修正同一分组多个中间件被覆盖的问题
- 修复：修正 HeaderBindParam 的 Option 分支与元组返回类型判断
- 修复：修正 SSE 多行数据、group("/")、staticFs 空路径与 WebSocket 关闭处理
- 增强：补充上述修复的回归测试

# v1.0.2

 - 变更：清理一些unused import与variable
 - 变更：IOC生成的factory代码清理unused variable

# v1.0.1

 - 变更：适配仓颉1.1.0版本

# v1.0.0

- 增强：增加各模块的测试桥覆盖率
- 增强：所有API文档转成中文
- 增强：所有测试用例增加功能描述
- 增强：完善MCP的流式传输
- 特性：validation模块支持when条件表达式与@EqualField

# v0.90.0

 - 变更：废弃LogTool，启用JoyLoggerFactory适配其它的日志框架
 - 特性：增加JoyBoot，简化应用启动引导
 - 增强：提升API Doc规范性与准确性
 - 特性：Handler宏的入参支持命名参数

# v0.80.0

 - 变更：宏统一由cjoy.macros重新导出
 - 特性：文件服务支持断点继传
 - 增强：API Doc注释

# v0.70.0

- 特性：支持IoC框架
- 特性：Handler宏支持在Bean中使用
- 特性：Scheduled宏支持在Bean中使用
- 特性：EventBus服务
- 特性：配置服务

# v0.61.0

- 特性：增加downloadAttachment支持单独以附件方式下载文件
- 优化：清理部分cjlint codecheck告警
- 修复：增加一些测试用例并修改其中的Bug

# v0.60.0

- 特性：增加日志宏
- 特性：增加Service框架，Schedule与Http client服务
- 特性：增加AccessLog, Session，JWT、Token认证等中间件
- 变更：引入STDX包采用环境变量CANGJIE_STDX_PATH
- 变更：样例代码examples移到独立工程
- 变更：删除JoyRender接口

# v0.50.0

- 特性：增加CORS中间件
- 变更：JoyContent从类为变成接口，方便测试Mock
- 优化：宏实现逻辑统一都移到对应模块的macros目录下

# v0.40.0

- 特性：支持MCP Tool, Resource, Prompt服务端开发
- 特性：Json序列化与反序列支持范型，支持Any类型，支持DSL
- 特性：增加参数校验框架
- 变更：把样例代码移到src/examples目录下
- 变更：使用文档拆到多个文件中

# v0.30.0

- 特性：支持Query, PostForm， Header参数绑定到对象
- 优化：重构Bind相关的代码减少重复代码
- 变更：JoyContext.readXXX方法变更为getXXX
- 变更：JoyMultiPart.file, text, fileContent由方法变更为属性

# v0.22.0

- 特性：支持Websocket，以及examples
- 特性：支持multipart，以及examples
- 特性：支持文件上传，以及examples

# v0.21.0

- 特性：增加静态文件服务器能力
- 变更：JoyContext.readJsonBody变更为readJson

# V0.20.0

- 特性：增加宏支持Handler与Middleware自动注册与参数注入
- 特性：JoyContext增加支持Chunked与SSE API
- 样例：增加上述功能的examples

# V0.10.0

- 特性：Web框架
- 特性：4种路由格式，路由分组
- 特性：中间件能力，预置2个中间件(BasicAuth, ExceptionHandler)
- 特性：基于编译宏的Json序列化与反序列