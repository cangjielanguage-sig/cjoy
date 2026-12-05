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

import std.collection.ArrayList
import std.sort.sort

/**
 * 树节点列表的类型别名
 *
 * @param T 处理器的类型
 */
type TreeNodes<T> = ArrayList<TreeNode<T>>

/**
 * TreeNodes 的扩展函数
 *
 * @param T 处理器的类型
 */
extend<T> TreeNodes<T> {
    /**
     * 按标签和尾部分隔符对树节点进行排序
     * 静态节点按标签排序
     * 带有 '/' 尾部的参数节点被推到列表末尾
     */
    func sortByLabelTail() {
        // 根据标签对节点列表进行排序
        sort(this, by: {a, b => a._label.compare(b._label)})
        // 将尾部为 '/' 的参数节点推到列表末尾
        let last = this.size - 1
        for (i in last..=0 : -1) {
            if (this[i]._type > NT_STATIC && this[i]._tail == b'/') {
                (this[i], this[last]) = (this[last], this[i])
                return
            }
        }
    }

    /**
     * 使用二分查找按标签在树节点列表中查找边
     *
     * @param label 要搜索的标签字节
     * @return 找到的树节点，如果未找到则返回 None
     */
    func findEdge(label: Byte): ?TreeNode<T> {
        let num = this.size
        var idx = 0
        var i = 0
        var j = num - 1
        while (i <= j) {
            idx = i + (j - i) / 2
            if (label > this[idx]._label) {
                i = idx + 1
            } else if (label < this[idx]._label) {
                j = idx - 1
            } else {
                // 退出 while 循环
                i = num
            }
        }

        if (this[idx]._label != label) {
            None
        } else {
            this[idx]
        }
    }
}
