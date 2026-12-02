/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.orm.entity

import std.collection.concurrent.ConcurrentHashMap

/**
 * 主键值生成器，生成值通常为 String 或 Int。
 */
public interface IdGenerator {
    /**
     * 生成一个新的主键值
     *
     * @return 主键值
     */
    func genId(): Any
}

/**
 * 主键生成器注册中心。
 *
 * 按名称注册生成器，实体通过 `@PrimaryKey[idgen = "name"]` 引用。
 * 内部使用并发映射，可被多个线程同时注册、查找与生成。
 */
public class IdGenerators {
    private static let _generators: ConcurrentHashMap<String, IdGenerator> =
        ConcurrentHashMap<String, IdGenerator>()

    /**
     * 按名称注册生成器，同名注册会覆盖已有生成器
     *
     * @param name 生成器名称
     * @param generator 生成器实例
     */
    public static func register(name: String, generator: IdGenerator): Unit {
        _generators.add(name, generator)
    }

    /**
     * 按名称查找已注册的生成器
     *
     * @param name 生成器名称
     * @return 生成器实例，未注册时返回 None
     */
    public static func get(name: String): ?IdGenerator {
        _generators.get(name)
    }

    /**
     * 判断指定名称是否已注册
     *
     * @param name 生成器名称
     * @return 已注册时返回 true
     */
    public static func contains(name: String): Bool {
        _generators.contains(name)
    }

    /**
     * 移除指定名称的生成器
     *
     * @param name 生成器名称
     */
    public static func remove(name: String): Unit {
        _generators.remove(name)
    }
}
