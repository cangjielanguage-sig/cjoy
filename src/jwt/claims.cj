/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.jwt

import std.collection.{HashMap, map, collectArray}
import std.time.DateTime
import std.math.trunc
import stdx.encoding.json.stream.{JsonDeserializable, JsonSerializable, JsonWriter, JsonReader, JsonToken}

/**
 * JWT 相关错误的 JWT 异常
 */
public class JwtException <: Exception {
    /**
     * 创建 JWT 异常
     *
     * @param message 异常信息
     */
    public init(message: String) {
        super(message)
    }
}

/**
 * 控制单元素 ClaimStrings 是否序列化为 JSON 数组，默认 true
 */
public var serializableSingleStringAsArray: Bool = true

/**
 * JWT 数值日期声明类型，按 Unix 秒序列化为 JSON
 */
public class NumberData <: JsonSerializable & JsonDeserializable<NumberData> {
    /**
     * 创建数值日期声明
     *
     * @param value 日期时间值
     */
    public NumberData(public let value: DateTime) {}

    /**
     * 从 float64 创建数字数据
     *
     * @param number float64 数字
     * @return 数字数据
     */
    public static func of(number: Float64): NumberData {
        let a = trunc(number)
        let b = (number - a) * 1e9
        NumberData(DateTime.ofEpoch(second: Int64(a), nanosecond: Int64(b)))
    }

    /**
     * 从 int64 创建数字数据
     *
     * @param number int64 数字
     * @return 数字数据
     */
    public static func of(number: Int64): NumberData {
        NumberData(DateTime.ofEpoch(second: number, nanosecond: 0))
    }

    /**
     * 将数值日期序列化为 Unix 秒
     *
     * @param writer JSON 写入器
     */
    public func toJson(writer: JsonWriter): Unit {
        let uts = value.toUnixTimeStamp()
        writer.writeValue(uts.toSeconds())
    }

    /**
     * 从 JSON 数值反序列化数值日期
     *
     * @param reader JSON 读取器
     * @return 数值日期声明
     */
    public static func fromJson(reader: JsonReader): NumberData {
        let number = reader.readValue<Float64>()
        NumberData.of(number)
    }
}

/**
 * JWT 字符串数组声明类型，可序列化为 JSON 数组或单个字符串
 */
public class ClaimStrings <: JsonSerializable & JsonDeserializable<ClaimStrings> {
    /**
     * 创建字符串数组声明
     *
     * @param claims 声明值数组
     */
    public ClaimStrings(public let claims: Array<String>) {
    }

    /**
     * 将声明序列化为 JSON：单元素时受 serializableSingleStringAsArray 控制
     *
     * @param writer JSON 写入器
     */
    public func toJson(writer: JsonWriter): Unit {
        if (claims.size == 1 && !serializableSingleStringAsArray) {
            writer.writeValue(claims[0])
        } else {
            writer.writeValue(claims)
        }
    }

    /**
     * 从 JSON 数组或单个字符串反序列化声明
     *
     * @param reader JSON 读取器
     * @return 字符串数组声明
     * @throws JwtException 如果负载 JSON 无效
     */
    public static func fromJson(reader: JsonReader): ClaimStrings {
        let token = reader.peek()
        if (let Some(t) <- token) {
            if (t == JsonToken.BeginArray) {
                return ClaimStrings(reader.readValue<Array<String>>())
            } else if (t == JsonToken.JsonString) {
                return ClaimStrings(reader.readValue<String>())
            }
        }
        throw JwtException("deserialize claim strings failed")
    }

    /**
     * 获取第一个声明值
     *
     * @return 第一个声明值或空字符串
     */
    public func getFirstValue(): String {
        if (claims.size >= 1) {
            return claims[0]
        }
        return ""
    }
}

/**
 * JWT 声明接口
 */
public interface Claims {
    /**
     * 获取过期时间
     *
     * @return 过期时间或 None
     */
    func getExpirationTime(): ?NumberData

    /**
     * 获取签发时间
     *
     * @return 签发时间或 None
     */
    func getIssuedAt(): ?NumberData

    /**
     * 获取生效时间
     *
     * @return 生效时间或 None
     */
    func getNotBefore(): ?NumberData

    /**
     * 获取签发者
     *
     * @return 签发者或 None
     */
    func getIssuer(): ?String

    /**
     * 获取主题
     *
     * @return 主题或 None
     */
    func getSubject(): ?String

    /**
     * 获取受众
     *
     * @return 受众或 None
     */
    func getAudience(): ?ClaimStrings

    /**
     * 按名称获取声明字符串
     *
     * @param name 声明名称
     * @return 声明值或 None
     */
    func getClaimString(name: String): ?String

    /**
     * 按名称获取声明字符串数组
     *
     * @param name 声明名称
     * @return 声明值或 None
     */
    func getClaimStrings(name: String): ?ClaimStrings

    /**
     * 设置过期时间
     *
     * @param exp 过期时间
     * @return 声明
     */
    func expirationTime(exp: DateTime): Claims

    /**
     * 设置签发时间
     *
     * @param iat 签发时间
     * @return 声明
     */
    func issuedAt(iat: DateTime): Claims

    /**
     * 设置生效时间
     *
     * @param nbf 生效时间
     * @return 声明
     */
    func notBefore(nbf: DateTime): Claims

    /**
     * 设置签发者
     *
     * @param iss 签发者
     * @return 声明
     */
    func issuer(iss: String): Claims

    /**
     * 设置主题
     *
     * @param sub 主题
     * @return 声明
     */
    func subject(sub: String): Claims

    /**
     * 设置受众
     *
     * @param aud 受众
     * @return 声明
     */
    func audience(aud: String): Claims

    /**
     * 设置多个受众
     *
     * @param auds 受众数组
     * @return 声明
     */
    func audiences(auds: Array<String>): Claims

    /**
     * 设置声明
     *
     * @param name 声明名称
     * @param value 声明值数组
     * @return 声明
     */
    func claim(name: String, value: Array<String>): Claims
}

/**
 * JWT 声明的映射类型：声明名到可序列化 JSON 值
 */
public type MapClaims = HashMap<String, JsonSerializable>

extend MapClaims <: Claims {
    public func getExpirationTime(): ?NumberData {
        toNumberDate("exp")
    }

    public func getNotBefore(): ?NumberData {
        toNumberDate("nbf")
    }

    public func getIssuedAt(): ?NumberData {
        toNumberDate("iat")
    }

    public func getAudience(): ?ClaimStrings {
        toClaimStrings("aud")
    }

    public func getIssuer(): ?String {
        toString("iss")
    }

    public func getSubject(): ?String {
        toString("sub")
    }

    public func getClaimString(name: String): ?String {
        match (toClaimStrings(name)) {
            case Some(v) => v.getFirstValue()
            case _ => None
        }
    }

    public func getClaimStrings(name: String): ?ClaimStrings {
        toClaimStrings(name)
    }

    public func expirationTime(exp: DateTime): Claims {
        add("exp", NumberData(exp))
        this
    }

    public func issuedAt(iat: DateTime): Claims {
        add("iat", NumberData(iat))
        this
    }
    public func notBefore(nbf: DateTime): Claims {
        add("nbf", NumberData(nbf))
        this
    }

    public func issuer(iss: String): Claims {
        add("iss", iss)
        this
    }

    public func subject(sub: String): Claims {
        add("sub", sub)
        this
    }

    public func audience(aud: String): Claims {
        add("aud", ClaimStrings([aud]))
        this
    }

    public func audiences(auds: Array<String>): Claims {
        add("aud", ClaimStrings(auds))
        this
    }

    public func claim(name: String, value: Array<String>): Claims {
        add(name, ClaimStrings(value))
        this
    }

    func toNumberDate(key: String): ?NumberData {
        if (let Some(v) <- get(key)) {
            return match (v) {
                case x: Float16 => NumberData.of(Float64(x))
                case x: Float32 => NumberData.of(Float64(x))
                case x: Float64 => NumberData.of(x)
                case x: Int16 => NumberData.of(Int64(x))
                case x: UInt16 => NumberData.of(Int64(x))
                case x: Int32 => NumberData.of(Int64(x))
                case x: UInt32 => NumberData.of(Int64(x))
                case x: Int64 => NumberData.of(Int64(x))
                case x: UInt64 => NumberData.of(Int64(x))
                case _ => None
            }
        }
        None
    }

    func toClaimStrings(key: String): ?ClaimStrings {
        if (let Some(v) <- get(key)) {
            return match (v) {
                case x: String => ClaimStrings([x])
                case x: Array<String> => ClaimStrings(x)
                case x: Collection<JsonSerializable> =>
                    let arr = x |> map {it => (it as String).getOrThrow()} |> collectArray
                    ClaimStrings(arr)
                case x: ClaimStrings => x
                case _ => None
            }
        }
        None
    }

    func toString(key: String): ?String {
        (get(key) ?? Option<JsonSerializable>.None) as String
    }
}
