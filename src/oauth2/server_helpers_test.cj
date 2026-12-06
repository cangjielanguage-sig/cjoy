/*
 * Copyright (c) 2026 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.oauth2

import std.collection.HashMap
import std.time
import std.unittest.mock.*
import std.unittest.mock.mockmacro.*
import stdx.encoding.json.stream.JsonSerializable
import stdx.encoding.url.URL
import std.unittest.testmacro.*
import cjoy.framework.JoyContext

@Test
public class ServerHelpersTestCaseSuit {
    private func makeRequest(responseType!: String = "code"): AuthorizeRequest {
        return AuthorizeRequest(
            responseType: responseType,
            clientId: "client",
            scope: "",
            redirectURI: "https://client.example.com/cb?existing=1#frag",
            state: "",
            userId: "user",
            codeChallenge: "",
            codeChallengeMethod: "",
            accessTokenExp: Duration.Zero,
            request: mock<JoyContext>()
        )
    }

    /**
     * 测试 URL 片段拆分 - 保留查询参数并正确提取片段
     */
    @TestCase
    public func testUrlFragmentHelpers() {
        let url = "https://client.example.com/cb?a=1&b=2#frag"
        @Assert(urlWithoutFragment(url), "https://client.example.com/cb?a=1&b=2")
        @Assert(urlFragment(url), "#frag")
        @Assert(urlWithoutFragment("https://client.example.com/cb"), "https://client.example.com/cb")
        @Assert(urlFragment("https://client.example.com/cb"), "")
    }

    /**
     * 测试查询串合并与 URL 追加 - 处理已有查询串和空值
     */
    @TestCase
    public func testQueryHelpers() {
        @Assert(mergeEncodedQueries("a=1", "b=2"), "a=1&b=2")
        @Assert(mergeEncodedQueries("", "b=2"), "b=2")
        @Assert(mergeEncodedQueries("a=1", ""), "a=1&")
        @Assert(appendEncodedQuery("https://x/cb#frag", "b=2"), "https://x/cb?b=2#frag")
        @Assert(appendEncodedQuery("https://x/cb", "b=2"), "https://x/cb?b=2")
    }

    /**
     * 测试授权码重定向 URI - 保留已有查询串与片段，不重复编码片段
     */
    @TestCase
    public func testCodeRedirectPreservesQueryAndFragment() {
        let req = makeRequest()
        let data = HashMap<String, JsonSerializable>()
        data.add("code", "abc")
        data.add("state", "a b")
        let uri = buildRedirectURI(req, data)
        @Assert(uri, "https://client.example.com/cb?existing=1&code=abc&state=a+b#frag")
    }

    /**
     * 测试隐式授权重定向 URI - 丢弃查询串，在片段中编码参数
     */
    @TestCase
    public func testTokenRedirectDropsQuery() {
        let req = makeRequest(responseType: "token")
        let data = HashMap<String, JsonSerializable>()
        data.add("access_token", "token")
        let uri = buildRedirectURI(req, data)
        let parsed = URL.parse(uri)
        @Assert(parsed.queryForm.get("existing").isNone(), true)
        let fragmentForm = URL.parse("?${parsed.rawFragment.getOrThrow()}").queryForm
        @Assert(fragmentForm.get("access_token").getOrThrow(), "token")
    }

    /**
     * 测试响应表单构建 - 空值不写入表单
     */
    @TestCase
    public func testBuildResponseForm() {
        let req = makeRequest()
        let data = HashMap<String, JsonSerializable>()
        data.add("code", "abc")
        data.add("empty", "")
        let form = buildResponseForm(req, data)
        @Assert(form.get("code").getOrThrow(), "abc")
        @Assert(form.get("empty").getOrThrow(), "")
    }
}
