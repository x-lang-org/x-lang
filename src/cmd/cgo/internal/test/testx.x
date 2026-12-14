// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test cases for cgo.
// Both the import "C" prologue and the main file are sorted by issue number.
// This file contains //export directives on Go functions
// and so it must NOT contain C definitions (only declarations).
// See test.go for C definitions.

// Translated from go1.27.5 src/cmd/cgo/internal/test/testx.go
module cgotest

import internal.runtime.sys
import runtime
import runtime.cgo
import runtime.debug
import strings
import sync
import sync.atomic
import testing
import unsafe
import "C" as c

//export ReturnIntLong
export function return_int_long() -> (integer, c::Long) {
    return (1, 2)
}

//export gc
function gc() {
    runtime::gc()
}

let mutable sum = struct { export mutex: sync::Mutex, i: integer } {}

//export Add
export function add(x: integer) {
    defer function() {
        recover()
    }()
    sum.mutex.lock()
    sum.i += x
    sum.mutex.unlock()
    let mutable p: &integer = nil
    *p = 2
}

//export goDummy
function go_dummy() {
}

function test_cthread(mutable t: &testing::T) {
    if (runtime::GOOS == "darwin" or runtime::GOOS == "ios") and runtime::GOARCH == "arm64" {
        t.common.skip("the iOS exec wrapper is unable to properly handle the panic from Add")
    }
    sum.i = 0
    c::do_add(10, 6)
    let want = 10 * (10 - 1) / 2 * 6
    if sum.i != want {
        t.common.fatalf("sum=%d, want %d", sum.i, want)
    }
}

// Benchmark measuring overhead from C to Go in a C thread.
// Create a new C thread and invoke Go function repeatedly in the new C thread.
function bench_c_go_in_cthread(mutable b: &testing::B) {
    let n = c::call_go_in_c_thread(c::int(b.n))
    if n as integer != b.n {
        b.common.fatal("unmatch loop times")
    }
}

//export BackIntoGo
export function back_into_go() {
    let x = 1
    {
        let mutable i = 0
        while i < 10000 {
            xvariadic(x)
            if x != 1 {
                panic("x is not 1?")
            }
            i += 1
        }
    }
}

function xvariadic(x: [any]...) {
}

function test1328(t: &testing::T) {
    c::into_c()
}

let mutable issue1560: int32 = 0

let issue1560_ch = Channel<boolean>::new(2)

//export Issue1560FromC
export function issue1560_from_c() {
    while atomic::load_int32(&issue1560) != 1 {
        runtime::gosched()
    }
    atomic::add_int32(&issue1560, 1)
    while atomic::load_int32(&issue1560) != 3 {
        runtime::gosched()
    }
    issue1560_ch.send(true)
}

export function issue1560_from_go() {
    atomic::add_int32(&issue1560, 1)
    while atomic::load_int32(&issue1560) != 2 {
        runtime::gosched()
    }
    atomic::add_int32(&issue1560, 1)
    issue1560_ch.send(true)
}

function test1560(t: &testing::T) {
    concurrently { issue1560_from_go() }
    concurrently { c::issue1560_in_c() }
    issue1560_ch.receive()
    issue1560_ch.receive()
}

//export exportbyte
function exportbyte() -> byte {
    return 0
}

//export exportbool
function exportbool() -> boolean {
    return false
}

//export exportrune
function exportrune() -> character {
    return 0
}

//export exporterror
function exporterror() -> Error {
    return nil
}

//export exportint
function exportint() -> integer {
    return 0
}

//export exportuint
function exportuint() -> uint {
    return 0
}

//export exportuintptr
function exportuintptr() -> uintptr {
    return 0 as uintptr
}

//export exportint8
function exportint8() -> int8 {
    return 0
}

//export exportuint8
function exportuint8() -> uint8 {
    return 0
}

//export exportint16
function exportint16() -> int16 {
    return 0
}

//export exportuint16
function exportuint16() -> uint16 {
    return 0
}

//export exportint32
function exportint32() -> int32 {
    return 0
}

//export exportuint32
function exportuint32() -> uint32 {
    return 0
}

//export exportint64
function exportint64() -> int64 {
    return 0
}

//export exportuint64
function exportuint64() -> uint64 {
    return 0
}

//export exportfloat32
function exportfloat32() -> float32 {
    return 0
}

//export exportfloat64
function exportfloat64() -> float {
    return 0
}

//export exportcomplex64
function exportcomplex64() -> complex32 {
    return 0
}

//export exportcomplex128
function exportcomplex128() -> complex64 {
    return 0
}

//export exportSliceIn
function export_slice_in(s: [byte]) -> boolean {
    return s.length() == s.capacity()
}

//export exportSliceOut
function export_slice_out() -> [byte] {
    return [1]
}

//export exportSliceInOut
function export_slice_in_out(s: [byte]) -> [byte] {
    return s
}

function init() {
    if runtime::GOOS == "android" {
        return
    }
    c::lock_os_thread_c()
}

function test3775(t: &testing::T) {
    if runtime::GOOS == "android" {
        return
    }
    c::lock_os_thread_c()
}

//export lockOSThreadCallback
function lock_os_thread_callback() {
    runtime::lock_os_thread()
    runtime::unlock_os_thread()
    concurrently { c::usleep(10000) }
    runtime::gosched()
}

let issue4054b = [c::a, c::b, c::c, c::d, c::e, c::f, c::g, c::h, c::ii, c::j]

//export issue5548FromC
function issue5548_from_c(s: string, i: integer) -> integer {
    if s.length() == 4 and s == "test" and i == 42 {
        return 12345
    }
    println("got", s.length(), i)
    return 9876
}

function test5548(mutable t: &testing::T) {
    {
        let x = c::issue5548_in_c()
        if x != 12345 {
            t.common.errorf("issue5548_in_c = %d, want %d", x, 12345)
        }
    }
}

//export GoIssue6833Func
export function go_issue6833_func(aui: uint, aui64: uint64) -> uint64 {
    return aui64 + (aui as uint64)
}

function test6833(mutable t: &testing::T) {
    let ui = 7
    let ull = 0x4000300020001000 as uint64
    let v = c::issue6833_func(c::uint(ui), c::ulonglong(ull)) as uint64
    let exp = (ui as uint64) + ull
    if v != exp {
        t.common.errorf("issue6833Func() returns %x, expected %x", v, exp)
    }
}

export const C_STRING = "C string"

//export CheckIssue6907Go
export function check_issue6907_go(s: string) -> c::Int {
    if s == C_STRING {
        return 1
    }
    return 0
}

function test6907_go(mutable t: &testing::T) {
    {
        let got = c::check_issue6907_c(C_STRING)
        if got != 1 {
            t.common.errorf("C.CheckIssue6907C() == %d, want %d", got, 1)
        }
    }
}

let bad7665: unsafe::Pointer = c::f7665

let good7665: uintptr = c::f7665 as uintptr

function test7665(mutable t: &testing::T) {
    if bad7665 == nil or bad7665 as uintptr != good7665 {
        t.common.errorf("ptrs = %p, %#x, want same non-nil pointer", bad7665, good7665)
    }
}

let mutable issue7978sync: uint32 = 0

function issue7978check(mutable t: &testing::T, want_func: string, bad_func: string, depth: integer) {
    runtime::gc()
    let buf = ([byte])::with_length(65536)
    let trace = buf[..<runtime::stack(buf, true)] as string
    for goroutine in strings::split_seq(trace, "\n\n") {
        if strings::contains(goroutine, "test.issue7978go") {
            let trace = strings::split(goroutine, "\n")
            {
                let mutable i = 0
                while i < depth {
                    if bad_func != "" and strings::contains(trace[1 + 2 * i], bad_func) {
                        t.common.errorf("bad stack: found %s in the stack:\n%s", bad_func, goroutine)
                        return
                    }
                    if strings::contains(trace[1 + 2 * i], want_func) {
                        return
                    }
                    i += 1
                }
            }
            t.common.errorf("bad stack: didn't find %s in the stack:\n%s", want_func, goroutine)
            return
        }
    }
    t.common.errorf("bad stack: goroutine not found. Full stack dump:\n%s", trace)
}

function issue7978wait(store: uint32, wait: uint32) {
    if store != 0 {
        atomic::store_uint32(&issue7978sync, store)
    }
    while atomic::load_uint32(&issue7978sync) != wait {
        runtime::gosched()
    }
}

//export issue7978cb
function issue7978cb() {
    grow_stack(64)
    issue7978wait(3, 4)
}

function grow_stack(n: integer) -> integer {
    let buf: [integer; 128] = ([integer; 128])::zero()
    if n == 0 {
        return 0
    }
    return buf[grow_stack(n - 1)]
}

function issue7978go() {
    c::issue7978c((*c::uint32_t)(&issue7978sync))
    issue7978wait(7, 8)
}

function test7978(mutable t: &testing::T) {
    if runtime::COMPILER == "gccgo" {
        t.common.skip("gccgo can not do stack traces of C code")
    }
    debug::set_traceback("2")
    issue7978sync = 0
    concurrently { issue7978go() }
    issue7978wait(0, 1)
    issue7978check(t, "_Cfunc_issue7978c(", "", 1)
    issue7978wait(2, 3)
    issue7978check(t, "test.issue7978cb(", "test.issue7978go", 3)
    issue7978wait(4, 5)
    issue7978check(t, "_Cfunc_issue7978c(", "_cgoexpwrap", 1)
    issue7978wait(6, 7)
    issue7978check(t, "test.issue7978go(", "", 3)
    atomic::store_uint32(&issue7978sync, 8)
}

let mutable issue8331_var: c::Issue8331 = any::zero()

//export Test8945
export function test8945() {
    _ = c::func8945
}

//export multi
function multi() -> (&c::Char, c::Int) {
    return (c::c_string("multi"), 0)
}

function test20910(t: &testing::T) {
    c::call_multi()
}

const ISSUE28772_CONSTANT2 = c::issue28772_constant2

//export useIssue31891A
function use_issue31891_a(c: &c::Issue31891A) {
}

//export useIssue31891B
function use_issue31891_b(c: &c::Issue31891B) {
}

function test31891(t: &testing::T) {
    c::call_issue31891()
}

let issue37033 = 42

//export GoFunc37033
export function go_func37033(handle: c::Uintptr_t) {
    let h = handle as cgo::Handle
    let ch = assert_as<Channel<integer>>(h.value())
    ch.send(issue37033)
}

struct Data49633 {
    msg: string,
}

//export GoFunc49633
export function go_func49633(context: unsafe::Pointer) {
    let h = *(context as &cgo::Handle)
    let mutable v = assert_as<&Data49633>(h.value())
    v.msg = "hello"
}

function test49633(mutable t: &testing::T) {
    let v = &Data49633 {}
    let mutable h = cgo::new_handle(v)
    defer h.delete()
    c::cfunc49633((&h) as unsafe::Pointer)
    if v.msg != "hello" {
        t.common.errorf("msg = %q, want 'hello'", v.msg)
    }
}

//export exportAny76340Param
function export_any76340_param(obj: any) -> c::Int {
    if obj == nil {
        return 0
    }
    return 1
}

//export exportAny76340Return
function export_any76340_return(val: c::Int) -> any {
    if val == 0 {
        return nil
    }
    return val as integer
}

//export ditCallback
function dit_callback() -> uint8 {
    if sys::dit_enabled() {
        return 1
    }
    return 0
}

let mutable callback_in_init_var: integer = 0

function init() {
    c::callback_in_init_c()
    callback_in_init_var = 123
}

let callback_in_init_chan = Channel<integer>::new()

//export callbackInInit
function callback_in_init() {
    if callback_in_init_var != 123 {
        panic("callbackInInitVar not initialized to 123")
    }
    callback_in_init_chan.send(1)
}

function test_callback_in_init(t: &testing::T) {
    callback_in_init_chan.receive()
}
