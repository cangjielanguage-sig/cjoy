/*
 * Copyright (c) 2026 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

package cjoy.ioc

import std.unittest.testmacro.*
import std.sync.AtomicInt64

class TestLifecycleBean <: BeanLifecycle {
    var destroyed = false

    public override func beforeDestroy(): Unit {
        destroyed = true
    }
}

class TestBeanFactory <: BeanFactory {
    TestBeanFactory(let beanTypeName: String, let scope: BeanScope) {}

    public prop beanType: String {
        get() { beanTypeName }
    }

    public prop beanScope: BeanScope {
        get() { scope }
    }

    public func create(ctx: ApplicationContext): (String, BeanLifecycle) {
        ("test-bean", TestLifecycleBean())
    }
}

@Test
public class DefaultApplicationContextTestCaseSuit {
    /**
     * 测试销毁后重新初始化 - 验证按类型缓存被清理且容器可以再次创建 Bean
     */
    @TestCase
    public func testDestroyAndReinit(): Unit {
        let ctx = DefaultApplicationContext()
        ctx._beanDependManager.addDepends("X", [])
        ctx._factories.add("X", TestBeanFactory("X", SINGLETON))

        ctx.createAllBeans()
        @Assert(ctx.getBeanByTypeName<TestLifecycleBean>("X").isSome(), true)

        ctx.destroyAllBeans()
        @Assert(ctx.getBeanByTypeName<TestLifecycleBean>("X").isNone(), true)

        ctx.createAllBeans()
        @Assert(ctx.getBeanByTypeName<TestLifecycleBean>("X").isSome(), true)
    }

    /**
     * 测试复数查询包含原型 Bean - 验证接口存在多个实现时不会抛异常
     */
    @TestCase
    public func testPrototypeBeansInPluralLookup(): Unit {
        let ctx = DefaultApplicationContext()
        ctx._beanDependManager.addDepends("A", [])
        ctx._beanDependManager.addDepends("B", [])
        ctx._beanDependManager.addTypes("A", ["I"])
        ctx._beanDependManager.addTypes("B", ["I"])
        ctx._factories.add("A", TestBeanFactory("A", PROTOTYPE))
        ctx._factories.add("B", TestBeanFactory("B", PROTOTYPE))

        let beans = ctx.getBeansByTypeName<TestLifecycleBean>("I")
        @Assert(beans.size, 2)
    }
}


// ---- 回归测试（合并自专项验证用例） ----


// 原型 Bean：用自增 id 区分每次创建的不同实例
class ProtoBeanForFix <: BeanLifecycle {
    static let seq = AtomicInt64(0)
    static let created = AtomicInt64(0)
    let id: Int64 = ProtoBeanForFix.seq.fetchAdd(1)
    var inited = false

    init() {
        ProtoBeanForFix.created.fetchAdd(1)
    }

    public override func afterInit(): Unit {
        inited = true
    }
}

class ProtoFactoryForFix <: BeanFactory {
    public prop beanType: String {
        get() { "ProtoTypeForFix" }
    }

    public prop beanName: String {
        get() { "foo" }
    }

    public prop beanScope: BeanScope {
        get() { PROTOTYPE }
    }

    public func create(ctx: ApplicationContext): (String, BeanLifecycle) {
        ("foo", ProtoBeanForFix())
    }
}

// 另一个原型 Bean：用于验证按名称查找时不会误创建其它原型 Bean
class OtherProtoBeanForFix <: BeanLifecycle {
    static let created = AtomicInt64(0)

    init() {
        OtherProtoBeanForFix.created.fetchAdd(1)
    }
}

class OtherProtoFactoryForFix <: BeanFactory {
    public prop beanType: String {
        get() { "OtherProtoTypeForFix" }
    }

    public prop beanName: String {
        get() { "bar2" }
    }

    public prop beanScope: BeanScope {
        get() { PROTOTYPE }
    }

    public func create(ctx: ApplicationContext): (String, BeanLifecycle) {
        ("bar2", OtherProtoBeanForFix())
    }
}

// 单例 Bean
class SingleBeanForFix <: BeanLifecycle {
    static let seq = AtomicInt64(0)
    let id: Int64 = SingleBeanForFix.seq.fetchAdd(1)
}

// 通用单例工厂，可指定注册的类型名与 Bean 名称
class SingleFactoryForFix <: BeanFactory {
    SingleFactoryForFix(let typeName: String, let customName: String) {}

    public prop beanType: String {
        get() { typeName }
    }

    public prop beanName: String {
        get() { customName }
    }

    public prop beanScope: BeanScope {
        get() { SINGLETON }
    }

    public func create(ctx: ApplicationContext): (String, BeanLifecycle) {
        (customName, SingleBeanForFix())
    }
}

@Test
public class IocRegressionTestCaseSuit {
    /**
     * 测试按名称获取原型 Bean - 每次调用都应返回全新实例并执行初始化回调
     */
    @TestCase
    public func testPrototypeLookupByName(): Unit {
        let ctx = DefaultApplicationContext()
        ctx._factories.add("ProtoTypeForFix", ProtoFactoryForFix())

        let b1 = ctx.getBean<ProtoBeanForFix>("foo").getOrThrow()
        let b2 = ctx.getBean<ProtoBeanForFix>("foo").getOrThrow()
        @Assert(b1.id != b2.id, true)
        @Assert(b1.inited, true)
        @Assert(b2.inited, true)
        @Assert(ctx.getBean<ProtoBeanForFix>("unknown").isNone(), true)
    }

    /**
     * 测试单例按名称获取行为不变 - 始终返回同一实例
     */
    @TestCase
    public func testSingletonLookupByNameUnchanged(): Unit {
        let ctx = DefaultApplicationContext()
        ctx._beanDependManager.addDepends("SingleTypeForFix", [])
        ctx._factories.add("SingleTypeForFix", SingleFactoryForFix("SingleTypeForFix", "bar"))
        ctx.createAllBeans()

        let b1 = ctx.getBean<SingleBeanForFix>("bar").getOrThrow()
        let b2 = ctx.getBean<SingleBeanForFix>("bar").getOrThrow()
        @Assert(b1.id, b2.id)
    }

    /**
     * 测试销毁后不重新启用后置函数执行标志 - 避免 destroy → init 重复执行路由/任务/订阅注册
     */
    @TestCase
    public func testDestroyDoesNotReenablePostFuncs(): Unit {
        let original = BeanFactoryManager.EXECUTED.load()
        try {
            let ctx = DefaultApplicationContext()
            BeanFactoryManager.EXECUTED.store(true)
            ctx.destroyAllBeans()
            @Assert(BeanFactoryManager.EXECUTED.load(), true)
        } finally {
            BeanFactoryManager.EXECUTED.store(original)
        }
    }

    /**
     * 测试初始化失败后可重试 - 失败时回滚 _inited 并清理已创建的 Bean
     */
    @TestCase
    public func testCreateAllBeansRetryAfterFailure(): Unit {
        let ctx = DefaultApplicationContext()
        ctx._beanDependManager.addDepends("SingleTypeForFix", [])
        ctx._beanDependManager.addDepends("MissingTypeForFix", [])
        ctx._factories.add("SingleTypeForFix", SingleFactoryForFix("SingleTypeForFix", "bar"))

        var threw = false
        try {
            ctx.createAllBeans()
        } catch (_: IocException) {
            threw = true
        }
        @Assert(threw, true)
        @Assert(ctx._inited.load(), false)
        @Assert(ctx.getAllBeans().size, 0)

        // 补齐缺失的工厂后重试，应能成功创建全部 Bean
        ctx._factories.add("MissingTypeForFix", SingleFactoryForFix("MissingTypeForFix", "baz"))
        ctx.createAllBeans()
        @Assert(ctx._inited.load(), true)
        @Assert(ctx.getAllBeans().size, 2)
    }

    /**
     * 按名称查找原型 Bean 时不应构造无关的原型 Bean（原型构造可能带副作用）
     */
    @TestCase
    public func testPrototypeLookupDoesNotCreateUnrelatedBeans(): Unit {
        let ctx = DefaultApplicationContext()
        ctx._factories.add("ProtoTypeForFix", ProtoFactoryForFix())
        ctx._factories.add("OtherProtoTypeForFix", OtherProtoFactoryForFix())

        let otherBefore = OtherProtoBeanForFix.created.load()
        let bean = ctx.getBean<ProtoBeanForFix>("foo").getOrThrow()
        @Assert(bean.inited, true)
        // 无关的同作用域原型 Bean 一次都没有被创建
        @Assert(OtherProtoBeanForFix.created.load() - otherBefore, 0)
    }

    /**
     * 按类型查询必须包含原型 Bean
     */
    @TestCase
    public func testPluralByTypeIncludesPrototypes(): Unit {
        let ctx = DefaultApplicationContext()
        ctx._factories.add("ProtoTypeForFix", ProtoFactoryForFix())

        let beans = ctx.getBeans<ProtoBeanForFix>()
        @Assert(beans.size, 1)
        @Assert(beans.toArray()[0].inited, true)
    }

    /**
     * 类型唯一时按类型获取原型 Bean 应返回新实例
     */
    @TestCase
    public func testSingleByTypeReturnsPrototype(): Unit {
        let ctx = DefaultApplicationContext()
        ctx._factories.add("ProtoTypeForFix", ProtoFactoryForFix())

        let b1 = ctx.getBean<ProtoBeanForFix>().getOrThrow()
        let b2 = ctx.getBean<ProtoBeanForFix>().getOrThrow()
        @Assert(b1.id != b2.id, true)
    }
}
