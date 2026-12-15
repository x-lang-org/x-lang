// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p1

import p2 as ptwo

export const CONST_CHASE2 = CONST_CHASE
const CONST_CHASE = A_IS_LOWERA
// Deprecated: use B.
export const A = 1
const A_1 = 11
export const A64: int64 = 1
export const A_IS_LOWERA = A_1

export const CONVERSION_CONST = (5 as MyInt)

// Variables from function calls.
export let v = ptwo::f()
// Deprecated: use WError.
export let v_error = bare()
export let v1 = bar1(1, 2, 3)
export let v2 = ptwo::g()

// Variables with conversions:
export let str_conv = ("foo" as string)
export let byte_conv = ("foo" as [byte])

export let checksum_error = ptwo::new_error("gzip checksum error")

export const B0 = 2

export const STR_CONST = "foo"

export const FLOAT_CONST = 1.5

type MyInt_1 = integer

export type MyInt = integer

export struct Time {
}

export struct S {
    export public: &integer,
    private: &integer,
    export public_time: Time,
}

// Deprecated: use URI.
export struct URL {
}

export struct EmbedURLPtr {
    export &URL,
}

export struct S2 {
    export S,
    export extra: boolean,
}

export let mutable x0: int64

export let mutable y: integer
export let mutable x: I

export interface Namer {
    function name() -> string
}

export interface I extends Namer, ptwo::Twoer {
    function set(name: string, balance: int64)
    function get(string) -> int64
    function get_named(string) -> int64
    private function private()
}

export interface Public {
    function x()
    function y()
}

// Deprecated: Use Unexported.
export interface Private {
    function x()
    private function y()
}

export interface ErrorValue extends Error {
    function temporary() -> boolean
}

function (mutable self_recv: MyInt_1).private_type_method() {
}

export function (mutable self_recv: MyInt_1).capital_method_unexported_type() {
}

// Deprecated: use TMethod.
export function (mutable s: &S2).s_method(mutable x_2: int8, mutable y_1: int16, mutable z: int64) {
}

struct S_1 {
}

extern function (mutable self_recv: S_1).method_1()

extern export function (mutable self_recv: S_1).method()

extern export function (mutable self_recv: S).struct_value_method()

extern export function (mutable ignored: S).struct_value_method_named_recv()

function (mutable s: &S2).unexported(mutable x_2: int8, mutable y_1: int16, mutable z: int64) {
}

export function bar(mutable x_2: int8, mutable y_1: int16, mutable z: int64) {
}

export function bar1(mutable x_2: int8, mutable y_1: int16, mutable z: int64) -> uint64 {
}

export function bar2(mutable x_2: int8, mutable y_1: int16, mutable z: int64) -> (uint8, uint64) {
}

export function bare() -> ErrorValue {
}

function unexported(mutable x_2: int8, mutable y_1: int16, mutable z: int64) {
}

extern export function takes_func(mutable f: (dont_want_name: integer) -> integer)

export struct Codec {
    export func: (x: integer, y: integer) -> integer,
}

export struct SI {
    export i: integer,
}

export let si_val = SI {}

export let si_ptr = &SI {}

export let mutable si_ptr2: &SI

export struct T {
    private Common,
}

export struct B {
    private Common,
}

struct Common {
    i: integer,
}

export struct TPtrUnexported {
    private &Common,
}

export struct TPtrExported {
    export &Embedded,
}

export type FuncType = (x: integer, y: integer, s: string) -> (&B, Error)

export struct Embedded {
}

extern export function plain_func(mutable x_2: integer, mutable y_1: integer, mutable s: string) -> (&B, Error)

export function (mutable self_recv: &Embedded).on_embedded() {
}

export function (mutable self_recv: &T).just_ont() {
}

export function (mutable self_recv: &B).just_onb() {
}

export function (mutable self_recv: &Common).on_both_tandb_ptr() {
}

export function (mutable self_recv: Common).on_both_tandb_val() {
}

export struct EmbedSelector {
    export Time,
}

const FOO = "foo"
const FOO2: string = "foo2"
const TRUTH = (FOO == "foo") or (FOO2 == "foo2")

function ellipsis(_: [string]...) {
}

export function now() -> Time {
    let mutable now_1: Time = Time {}
    return now_1
}

let x_1 = &S { public: nil, private: nil, public_time: now() }

let paren_expr = (1 + 5)

let func_lit = function() {
}

let mutable m: {string: integer}

let mutable chan_var: Channel<integer>

let iface_var: any = 5

let assert_var = assert_as<integer>(iface_var)

let index_var = m["foo"]

export let mutable byte: byte

export let mutable byte_func: (byte) -> character

export struct ByteStruct {
    export b: byte,
    export r: character,
}
