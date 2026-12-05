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

import std.collection.{HashMap, ArrayList}
import stdx.net.tls.{TlsClientIdentificationMode, TlsServerConfig}
import stdx.net.tls.common.{CertificateVerifyMode, TlsVersion}
import stdx.net.http.{ServerBuilder, ServicePoolConfig}
import stdx.crypto.x509.X509Certificate
import stdx.crypto.keys.GeneralPrivateKey
import stdx.crypto.kit.*
import std.io.readToEnd
import std.fs.{File, OpenMode}
import cjoy.log.macros.*

/**
 * 根据配置创建 ServerBuilder，包含 HTTP 参数、TLS、HTTP/2 与线程池配置。
 *
 * @param properties Joy 配置属性
 * @return 已配置的 ServerBuilder
 */
func createServerBuilder(properties: JoyProperties): ServerBuilder {
    validateHttp2Tls(properties)
    let sb = createBaseServerBuilder(properties)
    if (properties.server.tls.enabled) {
        var tlsConfig = loadTlsConfig(properties.server.tls)
        if (properties.server.http.h2.enabled) {
            tlsConfig.supportedAlpnProtocols = ["h2"]
        }
        sb.tlsConfig(tlsConfig)
        loadHttp2Config(sb, properties.server.http.h2)
    }
    loadServicePoolConfig(sb, properties.server.pool)
    sb
}

/**
 * HTTP/2 必须启用 TLS 且配置证书与私钥文件。
 *
 * @param properties Joy 配置属性
 * @throws IllegalArgumentException 缺少必要的 TLS 配置时抛出
 */
private func validateHttp2Tls(properties: JoyProperties): Unit {
    if (!properties.server.http.h2.enabled) {
        return
    }
    properties.server.tls.enabled = true
    if (properties.server.tls.keyFile.isEmpty()) {
        throw IllegalArgumentException("http2 should enable tls set keyFile")
    }
    if (properties.server.tls.certFile.isEmpty()) {
        throw IllegalArgumentException("http2 should enable tls set certFile")
    }
}

/**
 * 创建基础 ServerBuilder 并设置地址、端口、请求体大小、超时等 HTTP 参数。
 *
 * @param properties Joy 配置属性
 * @return 基础 ServerBuilder
 */
private func createBaseServerBuilder(properties: JoyProperties): ServerBuilder {
    @JoyLogInfo("server.http.maxRequestBodySize=${properties.server.http.maxRequestBodySize}")
    @JoyLogInfo("server.http.maxRequestHeaderSize=${properties.server.http.maxRequestHeaderSize}")
    @JoyLogInfo("server.http.readHeaderTimeout=${properties.server.http.readHeaderTimeout}ms")
    @JoyLogInfo("server.http.readTimeout=${properties.server.http.readTimeout}ms")
    @JoyLogInfo("server.http.writeTimeout=${properties.server.http.writeTimeout}ms")
    ServerBuilder()
        .addr(properties.server.address)
        .port(properties.server.port)
        .maxRequestBodySize(properties.server.http.maxRequestBodySize)
        .maxRequestHeaderSize(properties.server.http.maxRequestHeaderSize)
        .readHeaderTimeout(Duration.millisecond * properties.server.http.readHeaderTimeout)
        .readTimeout(Duration.millisecond * properties.server.http.readTimeout)
        .writeTimeout(Duration.millisecond * properties.server.http.writeTimeout)
}

/**
 * 将 HTTP/2 相关参数应用到 ServerBuilder。
 *
 * @param sb ServerBuilder 实例
 * @param h2Cfg HTTP/2 配置
 */
private func loadHttp2Config(sb: ServerBuilder, h2Cfg: JoyServerHttp2Properties): Unit {
    @JoyLogInfo("server.http.h2.enabled=${h2Cfg.enabled}")
    if (!h2Cfg.enabled) {
        return
    }
    @JoyLogInfo("server.http.h2.maxHeaderListSize=${h2Cfg.maxHeaderListSize}")
    @JoyLogInfo("server.http.h2.maxFrameSize=${h2Cfg.maxFrameSize}")
    @JoyLogInfo("server.http.h2.maxConcurrentStreams=${h2Cfg.maxConcurrentStreams}")
    @JoyLogInfo("server.http.h2.initialWindowSize=${h2Cfg.initialWindowSize}")
    @JoyLogInfo("server.http.h2.headerTableSize=${h2Cfg.headerTableSize}")
    @JoyLogInfo("server.http.h2.enableConnectProtocol=${h2Cfg.enableConnectProtocol}")
    sb
        .maxHeaderListSize(h2Cfg.maxHeaderListSize)
        .maxFrameSize(h2Cfg.maxFrameSize)
        .maxConcurrentStreams(h2Cfg.maxConcurrentStreams)
        .initialWindowSize(h2Cfg.initialWindowSize)
        .headerTableSize(h2Cfg.headerTableSize)
        .enableConnectProtocol(h2Cfg.enableConnectProtocol)
}

/**
 * 将服务线程池配置应用到 ServerBuilder。
 *
 * @param sb ServerBuilder 实例
 * @param poolCfg 线程池配置
 */
private func loadServicePoolConfig(sb: ServerBuilder, poolCfg: JoyServerPoolProperties): Unit {
    @JoyLogInfo("server.pool.capacity=${poolCfg.capacity}")
    @JoyLogInfo("server.pool.queueCapacity=${poolCfg.queueCapacity}")
    @JoyLogInfo("server.pool.preheat=${poolCfg.preheat}")
    let cfg = ServicePoolConfig(capacity: poolCfg.capacity, queueCapacity: poolCfg.queueCapacity,
        preheat: poolCfg.preheat)
    sb.servicePoolConfig(cfg)
}

/**
 * 创建 TLS 服务端配置，加载证书与私钥，并应用验证模式、版本与加密套件。
 *
 * @param tlsCfg TLS 配置属性
 * @return TLS 服务端配置
 */
func loadTlsConfig(tlsCfg: JoyServerTlsProperties): TlsServerConfig {
    @JoyLogInfo("server.tls.certFile=${tlsCfg.certFile}")
    let certText = readPermFile(tlsCfg.certFile)
    @JoyLogInfo("server.tls.keyFile=${tlsCfg.keyFile}")
    let keyText = readPermFile(tlsCfg.keyFile)
    let password: ?String = if (tlsCfg.keyPassword.isEmpty()) { None } else { tlsCfg.keyPassword }

    let certificate = X509Certificate.decodeFromPem(certText)
    let privateKey = GeneralPrivateKey.decodeFromPem(keyText, password: password)
    var tlsServerCfg = TlsServerConfig(certificate, privateKey)

    @JoyLogInfo("server.tls.trustAll=${tlsCfg.trustAll}")
    if (tlsCfg.trustAll) {
        @JoyLogWarn("tls trust all is not security")
        tlsServerCfg.verifyMode = CertificateVerifyMode.TrustAll
    }
    @JoyLogInfo("server.tls.clientAuth=${tlsCfg.clientAuth}")
    if (tlsCfg.clientAuth) {
        tlsServerCfg.clientIdentityRequired = TlsClientIdentificationMode.Required
    }

    @JoyLogInfo("server.tls.ciphers=${tlsCfg.ciphers}")
    let ciphers = parseCiphers(tlsCfg.ciphers)
    @JoyLogInfo("server.tls.version=${tlsCfg.version}")
    match (tlsCfg.version) {
        case "1.2" =>
            tlsServerCfg.supportedVersions = [TlsVersion.V1_2]
            if (ciphers.size > 0) {
                tlsServerCfg.supportedCipherSuites = HashMap([(TlsVersion.V1_2, ciphers.toArray())])
            }
        case "1.3" =>
            tlsServerCfg.supportedVersions = [TlsVersion.V1_3]
            if (ciphers.size > 0) {
                tlsServerCfg.supportedCipherSuites = HashMap([(TlsVersion.V1_3, ciphers.toArray())])
            }
        case _ => ()
    }
    tlsServerCfg
}

/**
 * 读取权限文件并返回 UTF-8 字符串。
 *
 * @param path 文件路径
 * @return 文件内容，读取失败时返回空串
 */
private func readPermFile(path: String): String {
    try (file = File(path, Read)) {
        return String.fromUtf8(readToEnd(file))
    }
    ""
}

/**
 * 解析逗号分隔的加密套件列表。
 *
 * @param ciphersStr 逗号分隔的加密套件字符串
 * @return 去除空白后的加密套件列表
 */
private func parseCiphers(ciphersStr: String): ArrayList<String> {
    let ciphers = ArrayList<String>()
    for (c in ciphersStr.split(",")) {
        let cipher = c.trimAscii()
        if (!cipher.isEmpty()) {
            ciphers.add(cipher)
        }
    }
    ciphers
}
