// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains tests for the printf checker.

module print

import fmt
import log as logpkg
import math
import os
import testing
import unsafe

export function unsafe_pointer_printf_test() {
    let mutable up: unsafe::Pointer = nil
    fmt::printf("%p, %x %X", up, up, up)
}

// Error methods that do not satisfy the Error interface and should be checked.
type ErrorTest1 = integer

export function (mutable self_recv: ErrorTest1).error(_: [any]...) -> string {
    return "hi"
}

type ErrorTest2 = integer

export function (mutable self_recv: ErrorTest2).error(_: [any]...) {
}

type ErrorTest3 = integer

export function (mutable self_recv: ErrorTest3).error() {
}

type ErrorTest4 = integer

export function (mutable self_recv: ErrorTest4).error() -> integer {
    return 3
}

type ErrorTest5 = integer

function (mutable self_recv: ErrorTest5).error() {
}

// This function never executes, but it serves as a simple test for the program.
// Test with make test.
export function printf_tests() {
    let mutable b: boolean = false
    let mutable i: integer = 0
    let mutable r: character = 0
    let mutable s: string = ""
    let mutable x: float = 0.0
    let mutable p: &integer = nil
    let mutable imap: {integer: integer} = nil
    let mutable fslice: [float] = nil
    let mutable c: complex32 = 0.0
    fmt::printf("")
    fmt::printf("%b %b %b", 3, i, x)
    fmt::printf("%c %c %c %c", 3, i, 'x', r)
    fmt::printf("%d %d %d", 3, i, imap)
    fmt::printf("%e %e %e %e", 3e9, x, fslice, c)
    fmt::printf("%E %E %E %E", 3e9, x, fslice, c)
    fmt::printf("%f %f %f %f", 3e9, x, fslice, c)
    fmt::printf("%F %F %F %F", 3e9, x, fslice, c)
    fmt::printf("%g %g %g %g", 3e9, x, fslice, c)
    fmt::printf("%G %G %G %G", 3e9, x, fslice, c)
    fmt::printf("%b %b %b %b", 3e9, x, fslice, c)
    fmt::printf("%o %o", 3, i)
    fmt::printf("%p", p)
    fmt::printf("%q %q %q", (3 as character), 'x', r)
    fmt::printf("%s %s %s", "hi", s, ([byte]) { 65 })
    fmt::printf("%t %t", true, b)
    fmt::printf("%T %T", 3, i)
    fmt::printf("%U %U", 3, i)
    fmt::printf("%v %v", 3, i)
    fmt::printf("%x %x %x %x %x %x %x", 3, i, "hi", s, x, c, fslice)
    fmt::printf("%X %X %X %X %X %X %X", 3, i, "hi", s, x, c, fslice)
    fmt::printf("%.*s %d %g", 3, "hi", 23, 2.3)
    fmt::printf("%s", &stringerv)
    fmt::printf("%v", &stringerv)
    fmt::printf("%T", &stringerv)
    fmt::printf("%s", &embedded_stringerv)
    fmt::printf("%v", &embedded_stringerv)
    fmt::printf("%T", &embedded_stringerv)
    fmt::printf("%v", notstringerv)
    fmt::printf("%T", notstringerv)
    fmt::printf("%q", stringerarrayv)
    fmt::printf("%v", stringerarrayv)
    fmt::printf("%s", stringerarrayv)
    fmt::printf("%v", notstringerarrayv)
    fmt::printf("%T", notstringerarrayv)
    fmt::printf("%d", new(fmt::Formatter))
    fmt::printf("%*%", 2)
    fmt::printf("%s", (nil as any))
    fmt::printf("%g", 1 + 2i)
    fmt::printf("%#e %#E %#f %#F %#g %#G", 1.2, 1.2, 1.2, 1.2, 1.2, 1.2)
    fmt::printf("%b", "hi")
    fmt::printf("%t", c)
    fmt::printf("%t", 1 + 2i)
    fmt::printf("%c", 2.3)
    fmt::printf("%d", 2.3)
    fmt::printf("%e", "hi")
    fmt::printf("%E", true)
    fmt::printf("%f", "hi")
    fmt::printf("%F", 'x')
    fmt::printf("%g", "hi")
    fmt::printf("%g", imap)
    fmt::printf("%G", i)
    fmt::printf("%o", x)
    fmt::printf("%p", nil)
    fmt::printf("%p", 23)
    fmt::printf("%q", x)
    fmt::printf("%s", b)
    fmt::printf("%s", (65 as byte))
    fmt::printf("%t", 23)
    fmt::printf("%U", x)
    fmt::printf("%x", nil)
    fmt::printf("%s", stringerv)
    fmt::printf("%t", stringerv)
    fmt::printf("%s", embedded_stringerv)
    fmt::printf("%t", embedded_stringerv)
    fmt::printf("%q", notstringerv)
    fmt::printf("%t", notstringerv)
    fmt::printf("%t", stringerarrayv)
    fmt::printf("%t", notstringerarrayv)
    fmt::printf("%q", notstringerarrayv)
    fmt::printf("%d", (true as BoolFormatter))
    fmt::printf("%z", (true as FormatterVal))
    fmt::printf("%d", (true as FormatterVal))
    fmt::printf("%s", nonemptyinterface)
    fmt::printf("%.*s %d %6g", 3, "hi", 23, 'x')
    fmt::println()
    fmt::println("%s", "hi")
    fmt::println("%v", "hi")
    fmt::println("%T", "hi")
    fmt::println("0.0%")
    fmt::printf("%s", "hi", 3)
    _ = fmt::sprintf("%" + ("s"), "hi", 3)
    fmt::printf("%s%%%d", "hi", 3)
    fmt::printf("%08s", "woo")
    fmt::printf("% 8s", "woo")
    fmt::printf("%.*d", 3, 3)
    fmt::printf("%.*d x", 3, 3, 3, 3)
    fmt::printf("%.*d x", "hi", 3)
    fmt::printf("%.*d x", i, 3)
    fmt::printf("%.*d x", s, 3)
    fmt::printf("%*% x", 0.22)
    fmt::printf("%q %q", multi()...)
    fmt::printf("%#q", "blah")
    printf("now is the time", "buddy")
    printf("hi")
    const FORMAT = "%s %s\n"
    printf(FORMAT, "hi", "there")
    printf(FORMAT, "hi")
    printf("%s %d %.3v %q", "str", 4)
    let mutable f = new(PtrStringer)
    f.warn(0, "%s", "hello", 3)
    f.warnf(0, "%s", "hello", 3)
    f.warnf(0, "%r", "hello")
    f.warnf(0, "%#s", "hello")
    f.warn2(0, "%s", "hello", 3)
    f.warnf2(0, "%s", "hello", 3)
    f.warnf2(0, "%r", "hello")
    f.warnf2(0, "%#s", "hello")
    f.wrap(0, "%s", "hello", 3)
    f.wrapf(0, "%s", "hello", 3)
    f.wrapf(0, "%r", "hello")
    f.wrapf(0, "%#s", "hello")
    f.wrap2(0, "%s", "hello", 3)
    f.wrapf2(0, "%s", "hello", 3)
    f.wrapf2(0, "%r", "hello")
    f.wrapf2(0, "%#s", "hello")
    fmt::printf("%#s", (true as FormatterVal))
    printf("d%", 2)
    printf("%d", percent_dv)
    printf("%d", &percent_dv)
    printf("%d", not_percent_dv)
    printf("%d", &not_percent_dv)
    printf("%p", &not_percent_dv)
    printf("%q", &percent_dv)
    printf("%s", percent_sv)
    printf("%s", &percent_sv)
    printf("%[1]d", 3)
    printf("%[1]*d", 3, 1)
    printf("%[2]*[1]d", 1, 3)
    printf("%[2]*.[1]*[3]d", 2, 3, 4)
    fmt::fprintf(os::stderr, "%[2]*.[1]*[3]d", 2, 3, 4)
    printf("%[xd", 3)
    printf("%[x]d x", 3)
    printf("%[3]*s x", "hi", 2)
    _ = fmt::sprintf("%[3]d x", 2)
    printf("%[2]*.[1]*[3]d x", 2, "hi", 4)
    printf("%[0]s x", "arg1")
    printf("%[0]d x", 1)
    let mutable e: Error = nil
    fmt::println(e.error())
    let mutable et1: &testing::T = nil
    et1.error()
    et1.error("hi")
    et1.error("%d", 3)
    let mutable et3: ErrorTest3 = 0
    et3.error()
    let mutable et4: ErrorTest4 = 0
    et4.error()
    let mutable et5: ErrorTest5 = 0
    et5.error()
    let mutable iface: interface { function to_the_madness() -> boolean } = nil
    fmt::printf("%f", iface)
    printf("%d", some_function)
    printf("%v", some_function)
    println(some_function)
    printf("%p", some_function)
    printf("%T", some_function)
    printf("%p %x", recursive_structv, recursive_structv.next)
    printf("%p %x", recursive_struct1_v, recursive_struct1_v.next)
    printf("%p %x", recursive_slicev, recursive_slicev)
    printf("%p %x", recursive_mapv, recursive_mapv)
    math::log(3)
    let mutable t: &testing::T = nil
    t.log("%d", 3)
    t.logf("%d", 3)
    t.logf("%d", "hi")
    errorf(1, "%d", 3)
    errorf(1, "%d", "hi")
    errorf_1("WARNING", "foobar")
    errorf_1("INFO", "s=%s, n=%d", "foo", 1)
    errorf_1("ERROR", "%d")
    let mutable ss = &SomeStruct {}
    ss.log(some_function, "foo")
    ss.error(some_function, some_function)
    ss.println()
    ss.println(1.234, "foo")
    ss.println(1, some_function)
    ss.log_1(some_function)
    ss.log_1(some_function, "bar", 1.33)
    ss.log_1(some_function, some_function)
    printf("%d %[3]d %d %[2]d x", 1, 2, 3, 4)
    printf("%d %[0]d %d %[2]d x", 1, 2, 3, 4)
    printf("%d %[3]d %d %[-2]d x", 1, 2, 3, 4)
    printf("%d %[3]d %d %[2234234234234]d x", 1, 2, 3, 4)
    printf("%d %[3]d %-10d %[2]d x", 1, 2, 3)
    printf("%[1][3]d x", 1, 2)
    printf("%[1]d x", 1, 2)
    printf("%d %[3]d %d %[2]d x", 1, 2, 3, 4, 5)
    printf("%p\n", os::stdout)
    println(os::stdout, "hello")
    printf(some_string(), "hello")
    logpkg::fatal("%d", 1)
    logpkg::fatalf("%d", "x")
    logpkg::fatalln("%d", 1)
    logpkg::panic("%d", 1)
    logpkg::panicf("%d", "x")
    logpkg::panicln("%d", 1)
    logpkg::print("%d", 1)
    logpkg::printf("%d", "x")
    logpkg::println("%d", 1)
    let mutable l: &logpkg::Logger = nil
    l.fatal("%d", 1)
    l.fatalf("%d", "x")
    l.fatalln("%d", 1)
    l.panic("%d", 1)
    l.panicf("%d", "x")
    l.panicln("%d", 1)
    l.print("%d", 1)
    l.printf("%d", "x")
    l.println("%d", 1)
    dbg("", 1)
}

function some_string() -> string {
    return "X"
}

struct SomeStruct {
}

// Log is non-variadic user-define Println-like function.
// Calls to this func must be skipped when checking
// for Println-like arguments.
export function (mutable ss: &SomeStruct).log(mutable f: () -> unit, mutable s: string) {
}

// Error is variadic user-define Println-like function.
// Calls to this func mustn't be checked for Println-like arguments,
// since variadic arguments type isn't interface{}.
export function (mutable ss: &SomeStruct).error(mutable args: [() -> unit]...) {
}

// Println is variadic user-defined Println-like function.
// Calls to this func must be checked for Println-like arguments.
export function (mutable ss: &SomeStruct).println(mutable args: [any]...) {
}

// log is variadic user-defined Println-like function.
// Calls to this func must be checked for Println-like arguments.
function (mutable ss: &SomeStruct).log_1(mutable f: () -> unit, mutable args: [any]...) {
}

// A function we use as a function value; it has no other purpose.
function some_function() {
}

// Printf is used by the test so we must declare it.
export function printf(mutable format: string, mutable args: [any]...) {
    fmt::printf(format, args...)
}

// Println is used by the test so we must declare it.
export function println(mutable args: [any]...) {
    fmt::println(args...)
}

// printf is used by the test so we must declare it.
function printf_1(mutable format: string, mutable args: [any]...) {
    fmt::printf(format, args...)
}

// Errorf is used by the test for a case in which the first parameter
// is not a format string.
export function errorf(mutable i: integer, mutable format: string, mutable args: [any]...) {
    _ = fmt::errorf(format, args...)
}

// errorf is used by the test for a case in which the function accepts multiple
// string parameters before variadic arguments
function errorf_1(mutable level: string, mutable format: string, mutable args: [any]...) {
    _ = fmt::errorf(format, args...)
}

// multi is used by the test.
function multi() -> [any] {
    panic("don't call - testing only")
}

type Stringer = integer

export function (mutable self_recv: Stringer).string() -> string {
    return "string"
}

type PtrStringer = float

let mutable stringerv: PtrStringer

export function (mutable self_recv: &PtrStringer).string() -> string {
    return "string"
}

export function (mutable p: &PtrStringer).warn2(mutable x: integer, mutable args: [any]...) -> string {
    return p.warn(x, args...)
}

export function (mutable p: &PtrStringer).warnf2(mutable x: integer, mutable format: string, mutable args: [any]...) -> string {
    return p.warnf(x, format, args...)
}

export function (mutable self_recv: &PtrStringer).warn(mutable x: integer, mutable args: [any]...) -> string {
    return "warn"
}

export function (mutable self_recv: &PtrStringer).warnf(mutable x: integer, mutable format: string, mutable args: [any]...) -> string {
    return "warnf"
}

export function (mutable p: &PtrStringer).wrap2(mutable x: integer, mutable args: [any]...) -> string {
    return p.wrap(x, args...)
}

export function (mutable p: &PtrStringer).wrapf2(mutable x: integer, mutable format: string, mutable args: [any]...) -> string {
    return p.wrapf(x, format, args...)
}

export function (mutable self_recv: &PtrStringer).wrap(mutable x: integer, mutable args: [any]...) -> string {
    return fmt::sprint(args...)
}

export function (mutable self_recv: &PtrStringer).wrapf(mutable x: integer, mutable format: string, mutable args: [any]...) -> string {
    return fmt::sprintf(format, args...)
}

export function (mutable self_recv: &PtrStringer).bad_wrap(mutable x: integer, mutable args: [any]...) -> string {
    return fmt::sprint(args)
}

export function (mutable self_recv: &PtrStringer).bad_wrapf(mutable x: integer, mutable format: string, mutable args: [any]...) -> string {
    return fmt::sprintf(format, args)
}

export function (mutable self_recv: &PtrStringer).wrapf_false_positive(mutable x: integer, mutable arg1: string, mutable arg2: [any]...) -> string {
    return fmt::sprintf("%s %v", arg1, arg2)
}

struct EmbeddedStringer {
    foo: string,
    private PtrStringer,
    bar: integer,
}

let mutable embedded_stringerv: EmbeddedStringer

struct Notstringer {
    f: float,
}

let mutable notstringerv: Notstringer

type Stringerarray = [float; 4]

export function (mutable self_recv: Stringerarray).string() -> string {
    return "string"
}

let mutable stringerarrayv: Stringerarray

type Notstringerarray = [float; 4]

let mutable notstringerarrayv: Notstringerarray

let nonemptyinterface = (nil as interface { private function f() })

// A data type we can print with "%d".
struct PercentDStruct {
    a: integer,
    b: [byte],
    c: &float,
}

let mutable percent_dv: PercentDStruct

// A data type we cannot print correctly with "%d".
struct NotPercentDStruct {
    a: integer,
    b: [byte],
    c: boolean,
}

let mutable not_percent_dv: NotPercentDStruct

// A data type we can print with "%s".
struct PercentSStruct {
    a: string,
    b: [byte],
    export c: Stringerarray,
}

let mutable percent_sv: PercentSStruct

type RecursiveStringer = integer

export function (mutable s: RecursiveStringer).string() -> string {
    _ = fmt::sprintf("%d", s)
    _ = fmt::sprintf("%#v", s)
    _ = fmt::sprintf("%v", s)
    _ = fmt::sprintf("%v", &s)
    _ = fmt::sprintf("%T", s)
    return fmt::sprintln(s)
}

type RecursivePtrStringer = integer

export function (mutable p: &RecursivePtrStringer).string() -> string {
    _ = fmt::sprintf("%v", *p)
    _ = fmt::sprint(&p)
    return fmt::sprintln(p)
}

export type BoolFormatter = boolean

export function (mutable self_recv: &BoolFormatter).format(_: fmt::State, _: character) {
}

// Formatter with value receiver
export type FormatterVal = boolean

export function (mutable self_recv: FormatterVal).format(_: fmt::State, _: character) {
}

export type RecursiveSlice = [RecursiveSlice]

let recursive_slicev = &RecursiveSlice::with_length(0)

export type RecursiveMap = {integer: RecursiveMap}

let recursive_mapv = make(RecursiveMap)

export struct RecursiveStruct {
    next: &RecursiveStruct,
}

let recursive_structv = &RecursiveStruct {}

export struct RecursiveStruct1 {
    next: &RecursiveStruct2,
}

export struct RecursiveStruct2 {
    next: &RecursiveStruct1,
}

let recursive_struct1_v = &RecursiveStruct1 {}

struct UnexportedInterface {
    f: any,
}

// Issue 17798: unexported ptrStringer cannot be formatted.
struct UnexportedStringer {
    t: PtrStringer,
}

struct UnexportedStringerOtherFields {
    s: string,
    t: PtrStringer,
    export s_1: string,
}

// Issue 17798: unexported error cannot be formatted.
struct UnexportedError {
    e: Error,
}

struct UnexportedErrorOtherFields {
    s: string,
    e: Error,
    export s_1: string,
}

struct Errorer {
}

export function (mutable e: Errorer).error() -> string {
    return "errorer"
}

struct UnexportedCustomError {
    e: Errorer,
}

interface ErrorInterface extends Error {
    function extra_method()
}

struct UnexportedErrorInterface {
    e: ErrorInterface,
}

export function unexported_stringer_or_error() {
    fmt::printf("%s", UnexportedInterface { f: "foo" })
    fmt::printf("%s", UnexportedInterface { f: 3 })
    let mutable us = UnexportedStringer {}
    fmt::printf("%s", us)
    fmt::printf("%s", &us)
    let mutable usf = UnexportedStringerOtherFields { s: "foo", s_1: "bar" }
    fmt::printf("%s", usf)
    fmt::printf("%s", &usf)
    let mutable ue = UnexportedError { e: &Errorer {} }
    fmt::printf("%s", ue)
    fmt::printf("%s", &ue)
    let mutable uef = UnexportedErrorOtherFields { s: "foo", e: &Errorer {}, s_1: "bar" }
    fmt::printf("%s", uef)
    fmt::printf("%s", &uef)
    let mutable uce = UnexportedCustomError { e: Errorer {} }
    fmt::printf("%s", uce)
    let mutable uei = UnexportedErrorInterface {}
    fmt::printf("%s", uei)
    fmt::println("foo\n", "bar")
    fmt::println("foo\n")
    fmt::println("foo\\n")
    fmt::println("foo\\n")
    let mutable int_slice = ([integer]) { 3, 4 }
    fmt::printf("%s", int_slice)
    let mutable non_stringer_array = ([UnexportedStringer; 1]) { UnexportedStringer {} }
    fmt::printf("%s", non_stringer_array)
    fmt::printf("%s", ([Stringer]) { 3, 4 })
    fmt::printf("%s", ([Stringer; 2]) { 3, 4 })
}

// TODO: Disable complaint about '0' for Go 1.10. To be fixed properly in 1.11.
// See issues 23598 and 23605.
export function disable_error_for_flag0() {
    fmt::printf("%0t", true)
}

// Issue 26486.
function dbg(mutable format: string, mutable args: [any]...) {
    if format == "" {
        format = "%v"
    }
    fmt::printf(format, args...)
}

export function pointers_to_compound_types() {
    let mutable string_slice = ([string]) { "a", "b" }
    fmt::printf("%s", &string_slice)
    let mutable int_slice = ([integer]) { 3, 4 }
    fmt::printf("%s", &int_slice)
    let mutable string_array = ([string; 2]) { "a", "b" }
    fmt::printf("%s", &string_array)
    let mutable int_array = ([integer; 2]) { 3, 4 }
    fmt::printf("%s", &int_array)
    let mutable string_struct = struct { export f: string } { f: "foo" }
    fmt::printf("%s", &string_struct)
    let mutable int_struct = struct { export f: integer } { f: 3 }
    fmt::printf("%s", &int_struct)
    let mutable string_map = ({string: string}) { "foo": "bar" }
    fmt::printf("%s", &string_map)
    let mutable int_map = ({integer: integer}) { 3: 4 }
    fmt::printf("%s", &int_map)
    struct T2 {
        export x: string,
    }
    struct T1 {
        export x: &T2,
    }
    fmt::printf("%s\n", T1 { x: &T2 { x: "x" } })
}

// Regression test for #68796: materialized aliases cause printf
// checker not to recognize "any" as identical to "interface{}".
function printf_using_any_not_empty_interface(mutable format: string, mutable args: [any]...) {
    _ = fmt::sprintf(format, args...)
}

function _() {
    printf_using_any_not_empty_interface("%s", 123)
}
