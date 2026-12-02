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

import std.collection.HashMap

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
 */
public class IdGenerators {
    private static let _generators: HashMap<String, IdGenerator> = HashMap<String, IdGenerator>()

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
     * 按名称生成主键值
     *
     * @param name 生成器名称
     * @return 生成的值，未注册时返回 Unit
     */
    public static func generate(name: String): Any {
        match (_generators.get(name)) {
            case Some(generator) => generator.genId()
            case None => ()
        }
    }

    /**
     * 判断指定名称是否已注册
     *
     * @param name 生成器名称
     * @return 已注册时返回 true
     */
    public static func contains(name: String): Bool {
        _generators.get(name).isSome()
    }

    /**
     * 移除指定名称的生成器
     *
     * @param name 生成器名称
     */
    public static func remove(name: String): Unit {
        _generators.remove(name)
    }

    /** 清空所有已注册的生成器 */
    public static func clear(): Unit {
        _generators.clear()
    }
}
