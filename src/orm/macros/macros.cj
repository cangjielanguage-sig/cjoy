/*
 * Copyright (c) 2025 lanlingx(xiaotengfei) All rights reserved.
 * CJoy is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan PSL v2.
 * You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 * See the Mulan PSL v2 for more details.
 */

macro package cjoy.orm.macros

import std.ast.Tokens

// 公开转出运行时类型，这样只引用本宏包就可以编译生成的代码
public import cjoy.orm.entity.{TableEntity, ResultMapper, Column, columnValueOrNull}
public import cjoy.orm.sql.SqlValue

/**
 * Table 宏作用于类或结构体，为其生成 TableEntity 接口实现。
 *
 * @attribute name 表名，缺省时使用类名的小写形式
 * @attribute schema 模式名，缺省为空字符串
 */
public macro Table(input: Tokens): Tokens {
    parseTable(None, input)
}

/**
 * Table 宏作用于类或结构体，为其生成 TableEntity 接口实现。
 *
 * @attribute name 表名，缺省时使用类名的小写形式
 * @attribute schema 模式名，缺省为空字符串
 */
public macro Table(attr: Tokens, input: Tokens): Tokens {
    parseTable(attr, input)
}

/**
 * TableField 宏用于注解实体字段与数据库列的映射关系。
 *
 * @attribute name 列名，缺省时使用字段名
 * @attribute exist 表中是否存在该列，缺省为 true
 * @attribute select 是否参与默认查询，缺省为 true
 * @attribute nullable 数据库列是否允许 NULL，缺省为 false
 */
public macro TableField(attr: Tokens, input: Tokens): Tokens {
    parseTableField(attr, input)
    input
}

/**
 * PrimaryKey 宏用于注解实体的主键字段。
 *
 * @attribute name 主键列名，缺省时使用字段名
 */
public macro PrimaryKey(input: Tokens): Tokens {
    parsePrimaryKey(None, input)
    input
}

/**
 * PrimaryKey 宏用于注解实体的主键字段。
 *
 * @attribute name 主键列名，缺省时使用字段名
 */
public macro PrimaryKey(attr: Tokens, input: Tokens): Tokens {
    parsePrimaryKey(attr, input)
    input
}

/**
 * Mapper 宏作用于类或结构体，为其生成 ResultMapper 接口实现。
 * 被注解类型的字段可以使用 TableField 宏指定映射列名。
 */
public macro Mapper(input: Tokens): Tokens {
    parseMapper(input)
}
