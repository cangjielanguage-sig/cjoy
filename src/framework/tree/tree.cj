/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.framework.tree

import std.regex.{Regex, RegexFlag}
import std.collection.ArrayList

/**
 * 路由匹配的树节点
 */
public class TreeNode<T> {
    // 正则节点的正则匹配器
    var _regex: ?Regex = None

    // 叶子节点上的处理器端点
    var _endpoints: Endpoints<T> = Endpoints()

    // 前缀是我们忽略的公共前缀
    var _prefix: String = ""

    // 子节点应按节点类型的组迭代顺序存储
    var _children: Array<TreeNodes<T>> = Array<TreeNodes<T>>(NT_CATCH_ALL + 1, {_ => TreeNodes<T>()})

    // 节点类型
    var _type: NodeType = 0

    // 是否进行大小写不敏感匹配
    var _caseInsensitive: Bool = false

    // 前缀的第一个字节
    var _label: Byte = b'\0'
    // 子前缀的第一个字节
    var _tail: Byte = b'\0'

    /**
     * 使用指定的类型、标签、前缀和尾部创建新的树节点
     *
     * @param cat 节点类型（静态、正则、参数、全匹配）
     * @param label 前缀的第一个字节
     * @param prefix 此节点的公共前缀
     * @param tail 子前缀的第一个字节
     * @param caseInsensitive 是否进行大小写不敏感匹配
     */
    init(cat: NodeType, label: Byte, prefix: String, tail!: Byte = b'\0', caseInsensitive!: Bool = false) {
        _type = cat
        _label = label
        _prefix = prefix
        _tail = tail
        _caseInsensitive = caseInsensitive
    }

    /**
     * 使用默认值创建新的静态树节点
     */
    public init() {
        this(NT_STATIC, b'\0', "")
    }

    /**
     * 创建静态树节点，并指定是否大小写不敏感匹配
     *
     * @param caseInsensitive 是否进行大小写不敏感匹配
     */
    public init(caseInsensitive!: Bool) {
        this(NT_STATIC, b'\0', "", caseInsensitive: caseInsensitive)
    }

    /**
     * 设置特定 HTTP 方法的端点
     *
     * @param method HTTP 方法
     * @param pattern URL 模式
     * @param handler 路由处理器
     */
    private func setEndpoint(method: String, pattern: String, handler: T) {
        let paramKeys = Segment.parseParamKeys(pattern)
        _endpoints.add(method, Endpoint(handler, pattern, paramKeys))
    }

    /**
     * 用给定的标签和尾部替换子节点
     *
     * @param label 要替换的子节点的标签字节
     * @param tail 要替换的子节点的尾部字节
     * @param child 新的子节点
     * @throws IllegalStateException 如果未找到要替换的子节点
     */
    private func replaceChild(label: Byte, tail: Byte, child: TreeNode<T>) {
        let ns = _children[child._type]
        for (i in 0..ns.size) {
            if (ns[i]._label == label && ns[i]._tail == tail) {
                ns[i] = child
                ns[i]._label = label
                ns[i]._tail = tail
                return
            }
        }
        throw IllegalStateException("replace missing child")
    }

    // 路由以参数/通配段开头时配置节点，并返回后续静态边缘节点
    private func applyLeadingParam(child: TreeNode<T>, seg: Segment, search: String): TreeNode<T> {
        child._type = seg.typ
        var segStartIdx = if (seg.typ == NT_CATCH_ALL) {
            seg.startPos - 1
        } else {
            seg.endPos
        }
        if (segStartIdx < 0) {
            segStartIdx = search.size
        }
        child._tail = seg.tail
        if (segStartIdx == search.size) {
            return child
        }
        let rest = search[segStartIdx..search.size]
        let nn = TreeNode<T>(NT_STATIC, rest[0], rest)
        child.addChild(nn, rest)
    }

    // 按段类型配置子节点，返回实际承载端点的边缘节点
    private func applySegment(child: TreeNode<T>, seg: Segment, search: String): TreeNode<T> {
        var hn = child
        if (seg.typ == NT_REGEXP) {
            child._prefix = seg.rex
            child._regex = if (_caseInsensitive) {
                Regex(seg.rex, [RegexFlag.IgnoreCase])
            } else {
                Regex(seg.rex)
            }
        }
        if (seg.typ == NT_STATIC) {
            return hn
        }
        if (seg.startPos == 0) {
            return applyLeadingParam(child, seg, search)
        }
        if (seg.startPos > 0) {
            child._type = NT_STATIC
            child._prefix = search[0..seg.startPos]
            let rest = search[seg.startPos..search.size]
            let nn = TreeNode<T>(seg.typ, rest[0], "", tail: seg.tail)
            hn = child.addChild(nn, rest)
        }
        hn
    }

    /**
     * 将具有给定前缀的子节点添加到此节点
     *
     * @param child 要添加的子节点
     * @param prefix 子节点的前缀
     * @return 添加的子节点
     */
    private func addChild(child: TreeNode<T>, prefix: String): TreeNode<T> {
        // 子节点继承大小写匹配配置
        child._caseInsensitive = _caseInsensitive
        // 解析下一个段
        let seg = Segment.parseNext(prefix)
        let hn = applySegment(child, seg, prefix)
        _children[child._type].add(child)
        _children[child._type].sortByLableTail()
        hn
    }

    // 拆分静态边：新前缀节点接管旧节点，必要时写入当前路由端点
    private func splitStaticEdge(parent: TreeNode<T>, node: TreeNode<T>, search: String, tail: Byte,
        method: String, pattern: String, handler: T): (String, ?TreeNode<T>) {
        let nprefix = longestPrefix(search, node._prefix)
        if (nprefix == node._prefix.size) {
            return (search[nprefix..search.size], None)
        }
        let child = TreeNode<T>(NT_STATIC, search[0], search[0..nprefix])
        child._caseInsensitive = _caseInsensitive
        parent.replaceChild(search[0], tail, child)
        // 恢复已存在的节点
        node._label = node._prefix[nprefix]
        node._prefix = node._prefix[nprefix..node._prefix.size]
        child.addChild(node, node._prefix)
        let rest = search[nprefix..search.size]
        if (rest.isEmpty()) {
            child.setEndpoint(method, pattern, handler)
            return (rest, child)
        }
        let schild = TreeNode<T>(NT_STATIC, rest[0], rest)
        let hn = child.addChild(schild, rest)
        hn.setEndpoint(method, pattern, handler)
        (rest, hn)
    }

    /**
     * 向树中添加路由
     *
     * @param method HTTP 方法（GET、POST 等）
     * @param pattern URL 模式（例如："/users/{id}"）
     * @param handler 路由处理器
     * @return 树节点
     */
    public func addRoute(method: String, pattern: String, handler: T): TreeNode<T> {
        var parent = this
        var node = this
        var search = pattern
        while (true) {
            if (search.isEmpty()) {
                node.setEndpoint(method, pattern, handler)
                return node
            }
            let label = search[0]
            let seg = if (label == b'{' || label == b'*') {
                Segment.parseNext(search)
            } else {
                Segment()
            }
            let prefix = if (seg.typ == NT_REGEXP) {
                seg.rex
            } else {
                ""
            }
            parent = node
            let edge = node.getEdge(seg.typ, label, seg.tail, prefix)
            if (edge.isNone()) {
                let child = TreeNode<T>(NT_STATIC, label, search, tail: seg.tail)
                let hn = parent.addChild(child, search)
                hn.setEndpoint(method, pattern, handler)
                return hn
            }
            node = edge.getOrThrow()
            if (node._type > NT_STATIC) {
                search = search[seg.endPos..search.size]
                continue
            }
            let (rest, result) = splitStaticEdge(parent, node, search, seg.tail, method, pattern, handler)
            if (let Some(r) <- result) {
                return r
            }
            search = rest
        }
        throw IllegalStateException("can not run to this line")
    }

    /**
     * 在给定的树节点中查找静态路由
     *
     * @param nds 要搜索的树节点
     * @param search 搜索路径
     * @param label 要匹配的标签字节
     * @return （找到的节点，剩余搜索路径）的元组
     */
    private func findStaticRoute(nds: ArrayList<TreeNode<T>>, search: String, label: Byte): (?TreeNode<T>, String) {
        let en = nds.findEdge(label)
        if (let Some(n) <- en) {
            if (!search.startsWith(n._prefix)) {
                return (None, "")
            }
            return (en, search[n._prefix.size..search.size])
        }
        return (None, "")
    }

    // 正则的分隔符在开头时，仅当正则接受空串才尝试用空值继续匹配
    private func tryEmptyRegexMatch(ri: RouteInfo<T>, xn: TreeNode<T>, method: String,
        xsearch: String): ?TreeNode<T> {
        let acceptsEmpty = xn._regex.map({re => re.matches("")}) ?? false
        if (!acceptsEmpty) {
            return None
        }
        let prevlen = ri.routeParamValues.size
        ri.routeParamValues.add("")
        let fin = findRouteByMethod(ri, xn, method, xsearch)
        if (fin.isSome()) {
            return fin
        }
        // 该分支没有匹配到处理器，恢复已记录的参数后继续尝试下一个节点
        ri.routeParamValues = ri.routeParamValues[0..prevlen]
        None
    }

    // 校验参数值并沿该分支继续查找，返回（节点，剩余路径）
    private func matchParamValue(ri: RouteInfo<T>, xn: TreeNode<T>, nt: NodeType, search: String,
        p: Int, method: String): (?TreeNode<T>, String) {
        if (let Some(re) <- xn._regex && nt == NT_REGEXP) {
            if (!re.matches(search[0..p])) {
                return (None, "")
            }
        } else if (search[0..p].indexOf(b'/').isSome()) {
            // 避免跨路径段匹配
            return (None, "")
        }
        let prevlen = ri.routeParamValues.size
        ri.routeParamValues.add(search[0..p])
        let rest = search[p..search.size]
        let fin = findRouteByMethod(ri, xn, method, rest)
        if (fin.isSome()) {
            return (fin, rest)
        }
        // 该分支未找到处理器，重置参数
        ri.routeParamValues = ri.routeParamValues[0..prevlen]
        (None, "")
    }

    /**
     * 在给定的树节点中查找参数或正则路由
     *
     * @param ri 用于存储匹配数据的路由信息
     * @param nds 要搜索的树节点
     * @param nt 要搜索的节点类型
     * @param search 搜索路径
     * @param method HTTP 方法
     * @return （找到的节点，剩余搜索路径，是否匹配）的元组
     */
    private func findParamOrRegexRoute(ri: RouteInfo<T>, nds: ArrayList<TreeNode<T>>, nt: NodeType, search: String,
        method: String): (?TreeNode<T>, String, Bool) {
        var xsearch = search
        var ret: ?TreeNode<T> = None
        // 逐个遍历按尾部分组的节点
        for (n in nds) {
            let xn = n
            ret = n
            // 参数节点的 label 是分隔符字节
            var p = xsearch.indexOf(xn._tail) ?? -1
            if (p < 0) {
                if (xn._tail != b'/') {
                    continue
                }
                p = xsearch.size
            } else if (nt == NT_REGEXP && p == 0) {
                // 正则节点的分隔符位于开头，参数值为空
                if (let Some(fin) <- tryEmptyRegexMatch(ri, xn, method, xsearch)) {
                    return (fin, xsearch, true)
                }
                continue
            }

            let (matched, rest) = matchParamValue(ri, xn, nt, xsearch, p, method)
            if (let Some(fin) <- matched) {
                return (fin, rest, true)
            }
            xsearch = search
        }

        // 未找到真正匹配的分支，不添加空参数，由调用方跳过后续回退匹配
        return (ret, xsearch, false)
    }

    /**
     * 在给定的树节点中按方法查找路由处理器
     *
     * @param ri 用于存储匹配数据的路由信息
     * @param xn 要搜索的树节点
     * @param method HTTP 方法
     * @param search 剩余的搜索路径
     * @return 找到的树节点，如果未找到则返回 None
     */
    private func findRouteByMethod(ri: RouteInfo<T>, xn: TreeNode<T>, method: String, search: String): ?TreeNode<T> {
        if (search.isEmpty() && xn.isLeaf()) {
            let epOpt = xn._endpoints.get(method)
            if (let Some(ep) <- epOpt) {
                ri.routeParamKeys.add(all: ep.paramKeys)
                return xn
            }

            ri.methodsAllowed.add(all: xn._endpoints.keys())
            // 标记：路由上下文已找到路由，但未找到相应的受支持的方法
            ri.methodNotAllowed = true
        }

        // recursively find the next node on this branch
        xn.findRoute(ri, method, search)
    }

    // 大小写不敏感时逐个尝试同前缀的静态节点
    private func findStaticIgnoreCase(ri: RouteInfo<T>, nds: ArrayList<TreeNode<T>>, search: String,
        method: String): ?TreeNode<T> {
        for (n in nds) {
            if (!startsWithIgnoreCase(search, n._prefix)) {
                continue
            }
            let remain = search[n._prefix.size..search.size]
            if (let Some(fin) <- findRouteByMethod(ri, n, method, remain)) {
                return fin
            }
        }
        None
    }

    // 通配节点回退匹配：方法不允许时不回退到通配路由（OPTIONS 例外）
    private func findCatchAll(ri: RouteInfo<T>, nds: ArrayList<TreeNode<T>>, search: String,
        method: String): (?TreeNode<T>, String) {
        if (ri.methodNotAllowed && method != METHOD_OPTIONS) {
            return (None, "")
        }
        ri.routeParamValues.add(search)
        (nds[0], "")
    }

    // 对候选节点做最终方法匹配，失败时回滚已记录的参数
    private func tryFinishMatch(ri: RouteInfo<T>, tnode: TreeNode<T>, method: String, xsearch: String): ?TreeNode<T> {
        if (let Some(fin) <- findRouteByMethod(ri, tnode, method, xsearch)) {
            return fin
        }
        if (tnode._type > NT_STATIC && !ri.routeParamValues.isEmpty()) {
            ri.routeParamValues = ri.routeParamValues[0..(ri.routeParamValues.size - 1)]
        }
        None
    }

    /**
     * 在树中按方法和路径查找路由处理器
     *
     * @param ri 用于存储匹配数据的路由信息
     * @param method HTTP 方法
     * @param path 要搜索的 URL 路径
     * @return 找到的树节点，如果未找到则返回 None
     */
    func findRoute(ri: RouteInfo<T>, method: String, path: String): ?TreeNode<T> {
        let label = if (path.isEmpty()) { b'\0' } else { path[0] }
        for (idx in 0.._children.size) {
            let nt: NodeType = idx
            let nds = _children[idx]
            if (nds.isEmpty()) {
                continue
            }
            var node: ?TreeNode<T> = None
            var xsearch = path
            if (nt == NT_STATIC) {
                if (_caseInsensitive) {
                    if (let Some(fin) <- findStaticIgnoreCase(ri, nds, path, method)) {
                        return fin
                    }
                    continue
                }
                (node, xsearch) = findStaticRoute(nds, path, label)
                if (node.isNone()) {
                    continue
                }
            } else if (nt == NT_PARAM || nt == NT_REGEXP) {
                if (xsearch.isEmpty()) {
                    continue
                }
                var matched = false
                (node, xsearch, matched) = findParamOrRegexRoute(ri, nds, nt, path, method)
                if (!matched) {
                    // 没有真正匹配（如正则不接受空值），继续尝试下一种节点类型
                    continue
                }
                if (let Some(n) <- node) {
                    return n
                }
                continue
            } else {
                (node, xsearch) = findCatchAll(ri, nds, path, method)
                if (node.isNone()) {
                    continue
                }
            }
            let tnode = node.getOrThrow()
            if (let Some(fin) <- tryFinishMatch(ri, tnode, method, xsearch)) {
                return fin
            }
        }
        None
    }

    /**
     * 按方法和路径查找路由处理器
     *
     * @param ri 用于存储匹配路由数据的路由信息
     * @param method HTTP 方法
     * @param path URL 路径
     * @return 如果找到返回树节点，否则返回 None
     */
    public func findRouteHandler(ri: RouteInfo<T>, method: String, path: String): ?TreeNode<T> {
        let rn = findRoute(ri, method, path)
        if (let Some(node) <- rn) {
            let ep = node._endpoints[method]
            if (ep.pattern != "") {
                ri.pattern = ep.pattern
                ri.patterns.add(ri.pattern)
            }
            ri.handler = ep.handler
        }
        rn
    }

    /**
     * 检查树是否包含具有给定模式的路由
     *
     * @param pattern 要检查的路由模式
     * @return 如果模式存在返回 True，否则返回 False
     */
    public func findPattern(pattern: String): Bool {
        for (nds in _children) {
            if (nds.isEmpty()) {
                continue
            }

            let edge = findEdge(nds[0]._type, pattern[0])
            if (edge.isNone()) {
                continue
            }
            let node = edge.getOrThrow()

            var idx = 0
            if (node._type == NT_STATIC) {
                idx = longestPrefix(pattern, node._prefix)
                if (idx < node._prefix.size) {
                    continue
                }
            } else if (node._type == NT_PARAM || node._type == NT_REGEXP) {
                idx = (pattern.lastIndexOf(b'}') ?? -1) + 1
            } else if (node._type == NT_CATCH_ALL) {
                idx = longestPrefix(pattern, "*")
            }

            let xpattern = pattern[idx..pattern.size]
            if (xpattern.isEmpty()) {
                return true
            }
            return node.findPattern(xpattern)
        }

        false
    }

    /**
     * 按类型和标签在子节点中查找边
     *
     * @param ntype 要搜索的节点类型
     * @param label 要搜索的标签字节
     * @return 找到的树节点，如果未找到则返回 None
     */
    private func findEdge(ntype: NodeType, label: Byte): ?TreeNode<T> {
        let nds = _children[ntype]
        return if (ntype == NT_CATCH_ALL) {
            nds[0]
        } else {
            nds.findEdge(label)
        }
    }

    /**
     * 检查节点是否为叶子节点（有端点）
     *
     * @return 如果节点是叶子返回 True，否则返回 False
     */
    private func isLeaf(): Bool {
        return !_endpoints.isEmpty()
    }

    /**
     * 按类型、标签、尾部和前缀从子节点中获取边
     *
     * @param nt 要搜索的节点类型
     * @param label 要搜索的标签字节
     * @param tail 要搜索的尾部字节
     * @param prefix 要匹配的前缀（用于正则节点）
     * @return 找到的树节点，如果未找到则返回 None
     */
    private func getEdge(nt: NodeType, label: Byte, tail: Byte, prefix: String): ?TreeNode<T> {
        let nds = _children[nt]
        for (node in nds) {
            if (node._label == label && node._tail == tail) {
                if (nt == NT_REGEXP && node._prefix != prefix) {
                    continue
                }
                return node
            }
        }
        None
    }

    /**
     * 递归将树结构转储到字符串构建器
     *
     * @param builder 要写入的字符串构建器
     * @param layer 树中的当前层/深度
     * @param prefix 用于缩进的前缀字符串
     * @param node 要转储的当前树节点
     */
    private static func dumpTreeInner(builder: StringBuilder, layer: Int, prefix: String, node: TreeNode<T>): Unit {
        var num = 0
        for (nds in node._children) {
            num += nds.size
        }

        builder.append("${prefix}${layer}")
        builder.append(",type:${node._type.str()}")
        builder.append(",prefix:${node._prefix}")
        builder.append(",label:${String.fromUtf8([node._label])}")
        builder.append(",tail:${String.fromUtf8([node._tail])}")
        builder.append(",numEdges:${num}")
        builder.append(",isLeaf:${node.isLeaf()}")
        if (!node._endpoints.isEmpty()) {
            builder.append(",endpoints:{${node._endpoints.keys().toArray()} ${node._endpoints.values().toArray()[0]}}")
        }
        builder.append("\n")

        for (nds in node._children) {
            let prefixStr = prefix + "  "
            for (node in nds) {
                dumpTreeInner(builder, layer + 1, prefixStr, node)
            }
        }
    }

    /**
     * 将树结构转储为字符串用于调试
     *
     * @return 树结构字符串
     */
    public func dumpTree(): String {
        let builder = StringBuilder()
        dumpTreeInner(builder, 0, "", this)
        builder.toString()
    }

}
