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

import std.time.DateTime
import stdx.crypto.keys.RSAPublicKey
import cjoy.json.JsonTool
import cjoy.utils.{rawBase64URLEncode, rawBase64URLDecode}

/**
 * 用于认证和信息交换的 JWT (JSON Web Token)
 */
public class Jwt {
    private var _headers: MapHeaders = MapHeaders()
    private var _claims: MapClaims = MapClaims()
    private var _method: ?SigningMethod = None

    private var _valid: Bool = false
    private var _signature: String = ""
    private var _text: String = ""
    private var _parseConfig: ?ParserConfig = None

    private init() {
        _headers.header("typ", "JWT")
    }

    /**
     * 创建 JWT 实例
     *
     * @return JWT 实例，需随后调用 alg() 指定算法并 signWith() 签名
     */
    public static func create(): Jwt {
        Jwt()
    }

    /**
     * 返回 JWT 的头部
     *
     * @return 可修改的头部对象（包含 typ、alg 等字段）
     */
    public prop headers: Headers {
        get() {
            _headers
        }
    }

    /**
     * 返回 JWT 的声明
     *
     * @return 可修改的声明对象（如 exp、iat、iss 等标准声明）
     */
    public prop claims: Claims {
        get() {
            _claims
        }
    }

    /**
     * 指定签名算法
     *
     * @param alg 算法标识符，如 "HS256"
     * @return 当前 JWT 实例，便于链式调用
     * @throws JwtException 如果未找到签名算法
     */
    public func alg(alg: String): Jwt {
        _method = SigningMethods.getMethod(alg)
        if (_method.isNone()) {
            throw JwtException("not found signing methods for ${alg}")
        }
        _headers.header("alg", alg)
        this
    }

    /**
     * 从原始 JWT 复制声明
     *
     * @param jwt 原始 JWT
     */
    public func copyClaims(jwt: Jwt): Unit {
        _claims.add(all: jwt._claims)
    }

    /**
     * 使用算法和密钥将 JWT 签名为字符串
     *
     * @param key 算法密钥，如 Array<Byte> 或 RSAPrivateKey
     * @return 已签名的 JWT 字符串
     * @throws JwtException 如果未调用 alg
     */
    public func signWith(key: Any): String {
        if (_method.isNone()) {
            throw JwtException("must invoke alg(str) firstly.")
        }

        let sstr = signingString()
        let sig = _method?.sign(sstr, key) ?? Array<Byte>()
        sstr + "." + encodeSegment(sig)
    }

    /**
     * 将字符串令牌解析为 JWT
     *
     * @param token 要解析的令牌
     * @param config 解析器配置
     * @return JWT 对象
     */
    public static func parse(token: String, config!: ParserConfig = ParserConfig()): Jwt {
        let jwt = Jwt()
        jwt._parseConfig = config
        jwt.parseToken(token)
        jwt
    }

    /**
     * 使用算法密钥验证 JWT
     *
     * @param key 算法密钥，如 Array<Byte> 或 RSAPublicKey
     * @return 当前 JWT 实例，便于链式调用
     * @throws JwtException 如果验证失败
     */
    public func verifyWith(key: Any): Jwt {
        if (_valid) {
            return this
        }

        let cfg = _parseConfig.getOrThrow()
        validateMethod(cfg)
        // 密钥类型决定允许的算法族，未配置 validMethods 时也必须阻止算法混淆
        // （例如把 RS256 公钥当作 HMAC 密钥重新签名，利用 header 中 alg:HS256 绕过校验）
        validateKeyType(key)

        let sig = decodeSegemnt(_signature)
        _method.getOrThrow({=> JwtException("token is unverifiable, signing method is unspecified")})
            .verify(_text, sig, key)

        if (cfg.skipClaimsValidation) {
            _valid = true
            return this
        }

        let now = if (let Some(fn) <- cfg.timeFunc) {
            fn()
        } else {
            DateTime.now()
        }

        validateExpirationTime(cfg, now)
        validateNotBefore(cfg, now)
        validateIssuedAt(cfg, now)
        validateAudience(cfg)
        validateIssuer(cfg)
        validateSubject(cfg)

        _valid = true
        this
    }

    /**
     * @throws JwtException
     */
    private func validateMethod(cfg: ParserConfig): Unit {
        if (!cfg.validMethods.isEmpty()) {
            let alg = _method?.alg ?? ""
            if (!cfg.validMethods.contains(alg)) {
                throw JwtException("token signature is invalid, signing method ${alg} is invalid")
            }
        }
    }

    /**
     * 校验令牌声明的算法是否与传入密钥类型匹配，防止算法混淆攻击
     *
     * @param key 验签密钥
     * @throws JwtException 当算法族与密钥类型不匹配时抛出
     */
    private func validateKeyType(key: Any): Unit {
        let alg = _method?.alg ?? ""
        if (key is Array<Byte>) {
            if (!alg.startsWith("HS")) {
                throw JwtException("token signature is invalid, signing method ${alg} does not match the key type")
            }
        } else if (key is RSAPublicKey) {
            if (!alg.startsWith("RS") && !alg.startsWith("PS")) {
                throw JwtException("token signature is invalid, signing method ${alg} does not match the key type")
            }
        }
        // 其它密钥类型交由具体 SigningMethod.verify 按自身规则校验
    }

    /**
     * 校验数值日期类型声明：声明存在但类型不是 NumericDate 时必须拒绝，
     * 避免字符串等类型的 exp/nbf/iat 被静默忽略而绕过时间校验
     *
     * @param key 声明名称
     * @throws JwtException 当声明存在但不是合法数值日期时抛出
     */
    private func validateNumericClaim(key: String): Unit {
        if (_claims.get(key).isSome() && _claims.toNumberDate(key).isNone()) {
            throw JwtException("token claim '${key}' must be a NumericDate")
        }
    }

    /**
     *
     *  The "exp" (expiration time) claim identifies the expiration time on
     *  or after which the JWT MUST NOT be accepted for processing.  The
     *  processing of the "exp" claim requires that the current date/time
     *  MUST be before the expiration date/time listed in the "exp" claim.
     * @throws JwtException if validate failed
     */
    private func validateExpirationTime(cfg: ParserConfig, now: DateTime): Unit {
        validateNumericClaim("exp")
        if (let Some(v) <- _claims.getExpirationTime()) {
            if ((v.value + cfg.leeway) <= now) {
                throw JwtException("token is expired")
            }
        } else {
            if (cfg.expirationRequired) {
                throw JwtException("token is missing required claim, not found expireTime")
            }
        }
    }

    /**
     *
     *  The "nbf" (not before) claim identifies the time before which the JWT
     *  MUST NOT be accepted for processing.  The processing of the "nbf"
     *  claim requires that the current date/time MUST be after or equal to
     *  the not-before date/time listed in the "nbf" claim.  Implementers MAY
     *  provide for some small leeway, usually no more than a few minutes, to
     *  account for clock skew.  Its value MUST be a number containing a
     *  NumericDate value.  Use of this claim is OPTIONAL.
     *    
     * @throws JwtException if validate failed
     */
    private func validateNotBefore(cfg: ParserConfig, now: DateTime): Unit {
        validateNumericClaim("nbf")
        if (let Some(v) <- _claims.getNotBefore()) {
            if ((v.value - cfg.leeway) > now) {
                throw JwtException("token is not valid yet")
            }
        } else {
            if (cfg.notBeforeRequired) {
                throw JwtException("token is missing required claim, not found notBefore")
            }
        }
    }

    /**
     *
     *  The "iat" (issued at) claim identifies the time at which the JWT was
     *  issued.  This claim can be used to determine the age of the JWT.  Its
     *  value MUST be a number containing a NumericDate value.  Use of this
     *  claim is OPTIONAL.
     *
     * @throws JwtException if validate failed
     */
    private func validateIssuedAt(cfg: ParserConfig, now: DateTime): Unit {
        validateNumericClaim("iat")
        if (let Some(v) <- _claims.getIssuedAt()) {
            if ((v.value - cfg.leeway) > now) {
                throw JwtException("token used before issued")
            }
        } else {
            if (cfg.issueAtRequired) {
                throw JwtException("token is missing required claim, not found issuedAt")
            }
        }
    }

    /**
     * @throws JwtException
     */
    private func validateAudience(cfg: ParserConfig): Unit {
        let aud = _claims.getAudience()
        if (!cfg.expectedAud.isEmpty()) {
            if (aud.isNone()) {
                throw JwtException("token is missing required claim, not found audience")
            }
        } else {
            return
        }

        let auds = aud.getOrThrow().claims
        if (cfg.expectedAllAud) {
            for (a in cfg.expectedAud) {
                if (!auds.contains(a)) {
                    throw JwtException("token has invalid audience")
                }
            }
        } else {
            if (cfg.expectedAud.isEmpty()) {
                return
            }
            var found = false
            for (a in auds) {
                if (cfg.expectedAud.contains(a)) {
                    found = true
                    break
                }
            }
            if (!found) {
                throw JwtException("token has invalid audience")
            }
        }
    }

    private func validateIssuer(cfg: ParserConfig): Unit {
        if (!cfg.expectedIss.isEmpty()) {
            let iss = _claims.getIssuer()
            if (iss.isNone() || iss.getOrThrow() != cfg.expectedIss) {
                throw JwtException("token has invalid issuer")
            }
        }
    }

    private func validateSubject(cfg: ParserConfig): Unit {
        if (!cfg.expectedSub.isEmpty()) {
            let sub = _claims.getSubject()
            if (sub.isNone() || sub.getOrThrow() != cfg.expectedSub) {
                throw JwtException("token has invalid subject")
            }
        }
    }

    private func encodeSegment(seg: Array<Byte>): String {
        rawBase64URLEncode(seg)
    }

    private func signingString(): String {
        let h = JsonTool.toJsonBytes(_headers)
        let c = JsonTool.toJsonBytes(_claims)
        encodeSegment(h) + "." + encodeSegment(c)
    }

    /**
     * @throws JwtException
     */
    private func parseToken(token: String): Unit {
        if (token.isEmpty()) {
            throw JwtException("token is malformed, token is empty")
        }

        let segs = token.split(".")
        if (segs.size != 3) {
            throw JwtException("token is malformed, token contains an invalid number of segments")
        }
        let (header, claims, signature) = (segs[0], segs[1], segs[2])

        var bs: Array<Byte> = decodeSegemnt(header)
        try {
            _headers = (JsonTool.fromJsonToSerializable(bs) as MapHeaders).getOrThrow()
        } catch (ex: Exception) {
            throw JwtException("token is malformed, could not JSON decode header")
        }

        bs = decodeSegemnt(claims)
        try {
            _claims = (JsonTool.fromJsonToSerializable(bs) as MapClaims).getOrThrow()
        } catch (ex: Exception) {
            throw JwtException("token is malformed, could not JSON decode claim")
        }

        let alg = _headers
            .getString("alg")
            .getOrThrow({=> JwtException("token is unverifiable, signing method (alg) is unspecified")})
        _method = SigningMethods.getMethod(alg)
        if (_method.isNone()) {
            throw JwtException("token is unverifiable, signing method (alg) is unavailable")
        }

        _signature = signature
        _text = String.join([header, claims], delimiter: ".")
    }

    private func decodeSegemnt(seg: String): Array<Byte> {
        // JWT 必须使用无填充的 base64url 字母表，拒绝标准 base64 的 + / 和填充符
        for (c in seg.toArray()) {
            let valid = c >= b'A' && c <= b'Z' || c >= b'a' && c <= b'z' || c >= b'0' && c <= b'9' ||
                c == b'-' || c == b'_'
            if (!valid) {
                throw JwtException("token is malformed, could not base64 decode")
            }
        }
        rawBase64URLDecode(seg).getOrThrow({=> JwtException("token is malformed, could not base64 decode")})
    }
}

/**
 * JWT (JSON Web Token) 解析器配置
 */
public struct ParserConfig {
    /**
     * 创建解析器配置
     *
     * @param validMethods 允许的签名算法，为空时不限制
     * @param skipClaimsValidation 是否跳过声明验证，默认 false
     * @param leeway 时间校验容差窗口，默认 0
     * @param timeFunc 自定义当前时间函数，主要用于测试，默认使用系统时间
     * @param issueAtRequired 是否要求 iat 声明，默认 false
     * @param expirationRequired 是否要求 exp 声明，默认 false
     * @param notBeforeRequired 是否要求 nbf 声明，默认 false
     * @param expectedAud 预期受众列表，为空时不校验；非空时要求 aud 声明至少包含一个
     * @param expectedAllAud 是否要求 aud 声明包含全部预期受众，默认 false
     * @param expectedIss 预期签发者，为空时不校验
     * @param expectedSub 预期主题，为空时不校验
     */
    public ParserConfig(
        let validMethods!: Array<String> = Array(),
        let skipClaimsValidation!: Bool = false,
        let leeway!: Duration = Duration.second * 0,
        let timeFunc!: ?() -> DateTime = None,
        let issueAtRequired!: Bool = false,
        let expirationRequired!: Bool = false,
        let notBeforeRequired!: Bool = false,
        let expectedAud!: Array<String> = [],
        let expectedAllAud!: Bool = false,
        let expectedIss!: String = "",
        let expectedSub!: String = "") {
    }
}
