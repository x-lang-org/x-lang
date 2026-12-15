// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package comment.

module pkg

import io

// Comment about exported constant.
export const EXPORTED_CONSTANT = 1

// Comment about internal constant.
const INTERNAL_CONSTANT = 2

// Comment about block of constants.
// Comment before ConstOne.
export const CONST_ONE = 1
export const CONST_TWO = 2
const CONST_THREE = 3

// Const block where first entry is unexported.
const CONST_FOUR = 0
export const CONST_FIVE = 1
export const CONST_SIX = 2

// Comment about exported variable.
export let exported_variable = 1

export let mutable exported_var_of_un_exported: UnexportedType

// Comment about internal variable.
let internal_variable = 2

// Comment about block of variables.
// Comment before VarOne.
export let var_one = 1
export let var_two = 2
let var_three = 3

// Var block where first entry is unexported.
let var_four = 4
export let var_five = 5
let var_six = 6

// Comment about exported function.
export function exported_func(mutable a: integer) -> boolean {
    return true != false
}

// Comment about internal function.
extern function internal_func(mutable a: integer) -> boolean

// Comment about exported type.
export struct ExportedType {
    export exported_field: integer,
    unexported_field: integer,
    export ExportedEmbeddedType,
    export &ExportedEmbeddedType,
    export &qualified.ExportedEmbeddedType,
    private UnexportedType,
    private &UnexportedType,
    export io::Reader,
    private Error,
}

// Comment about exported method.
export function (mutable self_recv: ExportedType).exported_method(mutable a: integer) -> boolean {
    return true != true
}

export function (mutable self_recv: ExportedType).uncommented(mutable a: integer) -> boolean {
    return true != true
}

// Comment about unexported method.
function (mutable self_recv: ExportedType).unexported_method(mutable a: integer) -> boolean {
    return true
}

export struct ExportedStructOneField {
    export only_field: integer,
}

// Constants tied to ExportedType. (The type is a struct so this isn't valid Go,
// but it parses and that's all we need.)
export const EXPORTED_TYPED_CONSTANT: ExportedType = 0

// Comment about constructor for exported type.
export function exported_type_constructor() -> &ExportedType {
    return nil
}

const UNEXPORTED_TYPED_CONSTANT: ExportedType = 1

// Comment about exported interface.
export interface ExportedInterface extends io::Reader, Error {
    function exported_method()
    private function unexported_method()
}

// Comment about unexported type.
type UnexportedType = integer

export function (mutable self_recv: UnexportedType).exported_method() -> boolean {
    return true
}

function (mutable self_recv: UnexportedType).unexported_method() -> boolean {
    return true
}

// Constants tied to unexportedType.
export const EXPORTED_TYPED_CONSTANT_UNEXPORTED: UnexportedType = 0

const UNEXPORTED_TYPED_CONSTANT: UnexportedType = 1

// For case matching.
export const CASE_MATCH = 1

export const CASEMATCH = 2

export function return_unexported() -> UnexportedType {
    return 0
}

export function return_exported() -> ExportedType {
    return ExportedType {}
}

export const MULTI_LINE_CONST = "\n\tMultiLineString1\n\tMultiLineString2\n\tMultiLineString3\n"

export function multi_line_func(mutable x: interface { function multi_line_method1() -> integer; function multi_line_method2() -> integer; function multi_line_method3() -> integer }) -> struct { export multi_line_field1: integer, export multi_line_field2: integer, export multi_line_field3: integer } {
    let mutable r: struct { export multi_line_field1: integer, export multi_line_field2: integer, export multi_line_field3: integer } = struct { export multi_line_field1: integer, export multi_line_field2: integer, export multi_line_field3: integer } {}
    return r
}

export let multi_line_var = ({struct { export multi_line_field1: string, export multi_line_field2: uint64 }: struct { export multi_line_field3: Error, export multi_line_field2: Error }}) { struct { export multi_line_field1: string, export multi_line_field2: uint64 } { multi_line_field1: "FieldVal1", multi_line_field2: 1 }: struct { export multi_line_field3: Error, export multi_line_field2: Error } {}, struct { export multi_line_field1: string, export multi_line_field2: uint64 } { multi_line_field1: "FieldVal2", multi_line_field2: 2 }: struct { export multi_line_field3: Error, export multi_line_field2: Error } {}, struct { export multi_line_field1: string, export multi_line_field2: uint64 } { multi_line_field1: "FieldVal3", multi_line_field2: 3 }: struct { export multi_line_field3: Error, export multi_line_field2: Error } {} }

const _: uint64 = 2 * 0
const _: uint64 = 1 << 0
const CONST_LEFT1: uint64 = 2 * 1
const CONST_RIGHT1: uint64 = 1 << 1
export const CONST_LEFT2: uint64 = 2 * 2
const CONST_RIGHT2: uint64 = 1 << 2
const CONST_LEFT3: uint64 = 2 * 3
export const CONST_RIGHT3: uint64 = 1 << 3
export const CONST_LEFT4: uint64 = 2 * 4
export const CONST_RIGHT4: uint64 = 1 << 4

export const CONST_GROUP1: UnexportedType = 0
export const CONST_GROUP2: UnexportedType = 1
export const CONST_GROUP3: UnexportedType = 2

export const CONST_GROUP4: ExportedType = ExportedType {}

extern function new_long_line(mutable ss: [string]...)

export let long_line = new_long_line("someArgument1", "someArgument2", "someArgument3", "someArgument4", "someArgument5", "someArgument6", "someArgument7", "someArgument8")

export type T2 = integer

export type T1 = T2

export const DUPLICATE = 0
const DUPLICATE_1 = 1

// Comment about exported function with formatting.
//
// Example
//
//	fmt.Println(FormattedDoc())
//
// Text after pre-formatted block.
export function exported_formatted_doc(mutable a: integer) -> boolean {
    return true
}

export struct ExportedFormattedType {
    export exported_field: integer,
}

export interface SimpleConstraint extends integer | float {}

export interface TildeConstraint extends integer {}

export interface StructConstraint extends struct { export f: integer } {}

// Comment about exported interface with comparable.
export interface ExportedComparableInterface extends Comparable {
    function exported_method()
    private function unexported_method()
}

// ExportedComparableOnlyInterface has only comparable and exported method (no unexported).
export interface ExportedComparableOnlyInterface extends Comparable {
    function exported_method()
}
