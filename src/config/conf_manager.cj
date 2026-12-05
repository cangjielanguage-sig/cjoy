/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.config

import std.collection.{ArrayList, HashMap, Map, List}
import std.sort.sort
import std.env.getVariables
import cjoy.bind.{JoyBindable, MapContainer}
import cjoy.context.ServiceContainer
import cjoy.log.macros.*

class ConfigData <: ToString {
    ConfigData(let data: Map<String, Any>, let priority: Int) {
    }

    /**
     * 返回配置数据的字符串表示，包含映射内容和优先级
     *
     * @return 配置数据的字符串表示
     */
    public func toString(): String {
        "{data:${MapContainer.mapToString(data)},priority:${priority}}"
    }

    func copy(other: ConfigData): Unit {
        copy(other.data, data)
    }

    func copy(src: Map<String, Any>, dest: Map<String, Any>): Unit {
        for ((k, v) in src) {
            match (v) {
                case x: Map<String, Any> => copyMapValue(x, k, dest)
                case x: List<Any> => copyListValue(x, k, dest)
                case _ => dest[k] = v
            }
        }
    }

    // 目标已有映射时在其副本上递归合并，否则以空映射接收源数据
    private func copyMapValue(src: Map<String, Any>, key: String, dest: Map<String, Any>): Unit {
        let m = HashMap<String, Any>()
        match (dest.get(key)) {
            case Some(y: Map<String, Any>) => m.add(all: y)
            case _ => ()
        }
        dest[key] = m
        copy(src, m)
    }

    // 目标已有数组时按元素合并，否则直接写入源数组
    private func copyListValue(src: List<Any>, key: String, dest: Map<String, Any>): Unit {
        match (dest.get(key)) {
            case Some(y: List<Any>) => dest[key] = mergeListValues(y, src)
            case _ => dest[key] = src
        }
    }

    // 数组按元素合并，避免高优先级的单个元素覆盖整个低优先级数组
    private func mergeListValues(base: List<Any>, incoming: List<Any>): ArrayList<Any> {
        let merged = ArrayList<Any>()
        for (item in base) {
            merged.add(item)
        }
        for (i in 0..incoming.size) {
            let nv = incoming[i]
            if (i >= merged.size) {
                merged.add(nv)
                continue
            }
            merged[i] = mergeListElement(merged[i], nv)
        }
        merged
    }

    // 数组元素同为映射时递归合并，否则以新元素覆盖
    private func mergeListElement(oldValue: Any, newValue: Any): Any {
        let oldMap = oldValue as Map<String, Any>
        let newMap = newValue as Map<String, Any>
        match (oldMap) {
            case Some(ov) => match (newMap) {
                case Some(nd) =>
                    let m = HashMap<String, Any>()
                    m.add(all: ov)
                    copy(nd, m)
                    m
                case _ => newValue
            }
            case _ => newValue
        }
    }
}

/**
 * 中央配置管理器，加载并提供对配置值的访问
 * 支持多个配置源，基于优先级覆盖
 * 环境变量具有最高优先级
 */
public class ConfigManager <: Config {
    /**
     * 配置管理器的单例实例
     */
    public static let INSTANCE: Config = ConfigManager()

    private let envData = HashMap<String, String>()
    private let data = ArrayList<ConfigData>()

    init() {
        // 加载环境变量，环境变量优先级最高；同时保存归一化 key，使 camelCase 环境变量可被 kebabCase 查询命中
        loadEnvVariables()
        // 第一个为合并所有配置源的配置集
        data.add(ConfigData(HashMap<String, Any>(), Int64.Max))
    }

    private func loadEnvVariables(): Unit {
        for ((key, value) in getVariables()) {
            envData.add(key, value)
            let normalized = convertKey(key)
            if (normalized != key) {
                envData.addIfAbsent(normalized, value)
            }
        }
    }

    /**
     * 重置配置管理器到初始状态。
     *
     * 清除所有已加载的配置源并重新加载环境变量，单例实例身份保持不变。
     * 用于多次启动（如 JoyBoot 重复运行）时避免上一次运行的配置残留。
     */
    public func reset(): Unit {
        envData.clear()
        loadEnvVariables()
        data.clear()
        data.add(ConfigData(HashMap<String, Any>(), Int64.Max))
    }

    private func getEnvValue(key: String): ?String {
        envData.get(key) ?? envData.get(convertKey(key))
    }

    /**
     * 判断配置键是否存在（包括环境变量）
     *
     * @param key 配置键
     * @return 键存在则返回 true，否则返回 false
     */
    public func hashKey(key: String): Bool {
        if (getEnvValue(key).isSome()) {
            return true
        }

        let cfgKey = splitKey(convertKey(key))
        for (d in data) {
            if (let Some(v) <- getDataValue(d.data, cfgKey)) {
                return true
            }
        }
        false
    }

    /**
     * 根据键获取配置值，并展开值中嵌入的占位符
     *
     * @param key 配置键
     * @return 配置值，未找到则返回 None
     */
    public func getValue(key: String): ?String {
        match (getValueInner(key)) {
            case Some(val) =>
                if (val.contains(#"${"#)) {
                    resolve(val)
                } else {
                    val
                }
            case _ => None
        }
    }

    /**
     * 根据键获取配置值，未找到时返回默认值
     *
     * @param key 配置键
     * @param defaultValue 默认值
     * @return 配置值或默认值
     */
    public func getValue(key: String, defaultValue: String): String {
        getValue(key) ?? defaultValue
    }

    private func getValueInner(key: String): ?String {
        let v = getEnvValue(key)
        match (v) {
            case Some(x) => x
            case _ =>
                let cfgKey = splitKey(convertKey(key))
                for (d in data) {
                    let val = getDataValue(d.data, cfgKey)
                    if (let Some(v) <- getStringValue(val)) {
                        return v
                    }
                }
                None
        }
    }

    /**
     * 将配置绑定到指定类型的对象
     *
     * @param key 配置键
     * @return 绑定后的对象，未找到或绑定失败则返回 None
     */
    public func bind<T>(key: String): ?T where T <: JoyBindable<T> {
        let v = getEnvValue(key)
        match (v) {
            // 环境变量可能以原始 key 或归一化 key 存储，分别尝试绑定
            case Some(x) => T.bind(envData, key, None, None) ?? T.bind(envData, convertKey(key), None, None)
            case _ => bindInner<T>(key)
        }
    }

    private func bindInner<T>(key: String): Option<T> where T <: JoyBindable<T> {
        let cfgKey = splitKey(convertKey(key))
        let map = HashMap<String, Any>()
        let container = MapContainer(map)
        for (d in data) {
            if (let Some(val) <- getDataValue(d.data, cfgKey)) {
                map["obj"] = val
                @JoyLogInfo("[Config] bind data is ${container}")
                let obj = T.bind(container, "obj", None, None)
                if (let Some(y) <- obj) {
                    return y
                }
            }
        }
        None
    }

    /**
     * 解析配置表达式中的占位符，例如 ${host}:${port} -> 127.0.0.1:18881
     *
     * @param exp 带占位符的表达式字符串
     * @return 解析后的字符串
     */
    public func resolve(exp: String): String {
        // 传入“原始值访问器”，所有占位符在同一个 ResolveHelp 实例内一次展开，
        // 深度计数不会因重新进入 getValue 而被重置，从而可靠地检测循环引用
        ResolveHelp({key => getValueInner(key)}).resolveString(exp)
    }

    /**
     * 添加配置加载器，并按优先级合并到统一的配置集
     *
     * @param loaders 要添加的配置加载器
     */
    public func addLoader(loaders: Array<ConfigLoader>): Unit {
        for (loader in loaders) {
            let ld = loader.load()
            let cd = ConfigData(ld, loader.priority)
            @JoyLogDebug("[Config] load data ${cd}")
            data.add(cd)
        }

        if (data.size > 1) {
            sort(data, by: {a, b => b.priority.compare(a.priority)}, stable: true)
            // 依次把级别低到最高的容器中
            for (i in (data.size - 1)..0 : -1) {
                data[0].copy(data[i])
            }
        }
    }
}

private let _: Unit = ServiceContainer.GLOBAL.addService("config", ConfigManager.INSTANCE)
