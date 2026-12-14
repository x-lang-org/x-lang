// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test cases for cgo.
// Both the import "C" prologue and the main file are sorted by issue number.
// This file contains C definitions (not just declarations)
// and so it must NOT contain any //export directives on Go functions.
// See testx.go for exports.

// Translated from go1.27.5 src/cmd/cgo/internal/test/test.go
module cgotest

import "C" as c
import context
import crypto.subtle
import fmt
import internal.asan
import internal.runtime.sys
import math
import math.rand
import os
import os.signal
import reflect
import runtime
import runtime.cgo
import sync
import syscall
import testing
import time
import unsafe

function test_align(mutable t: &testing::T) {
    let mutable evt: c::SDL_KeyboardEvent = any::zero()
    c::make_event(&evt)
    if c::same(&evt, evt.typ, evt.which, evt.state, evt.keysym.scancode, evt.keysym.sym, evt.keysym.mod, evt.keysym.unicode) == 0 {
        t.common.error("*** bad alignment")
        c::c_test(&evt)
        t.common.errorf("Go: %#x %#x %#x %#x %#x %#x %#x\n", evt.typ, evt.which, evt.state, evt.keysym.scancode, evt.keysym.sym, evt.keysym.mod, evt.keysym.unicode)
        t.common.error(evt)
    }
}

const GREETING = "hello, world"

struct TestPair {
    export name: string,
    export got: any,
    export want: any,
}

let test_pairs: [TestPair] = [TestPair { name: "GoString", got: c::go_string(c::greeting), want: GREETING }, TestPair { name: "GoStringN", got: c::go_string_n(c::greeting, 5), want: GREETING[..<5] }, TestPair { name: "GoBytes", got: c::go_bytes(c::greeting as unsafe::Pointer, 5), want: GREETING[..<5] as [byte] }]

function test_helpers(mutable t: &testing::T) {
    for pair in test_pairs {
        if not reflect::deep_equal(pair.got, pair.want) {
            t.common.errorf("%s: got %#v, want %#v", pair.name, pair.got, pair.want)
        }
    }
}

export const EINVAL = c::einval

export let kilo = c::kilo

function uuidgen() {
    let mutable uuid: c::Cgo_uuid_t = any::zero()
    c::uuid_generate(&uuid[0])
}

export function strtol(s: string, base: integer) -> (integer, Error) {
    let p = c::c_string(s)
    let (n, err) = c::strtol(p, nil, c::int(base))
    c::free(p as unsafe::Pointer)
    return (n as integer, err)
}

export function atol(s: string) -> integer {
    let p = c::c_string(s)
    let n = c::atol(p)
    c::free(p as unsafe::Pointer)
    return n as integer
}

function test_const(t: &testing::T) {
    c::my_const_func(nil, 0, nil)
}

function test_enum(mutable t: &testing::T) {
    if c::enum1 != 1 or c::enum2 != 2 {
        t.common.error("bad enum", c::enum1, c::enum2)
    }
}

function test_named_enum(mutable t: &testing::T) {
    let mutable e = &c::Enum_E::zero()
    *e = c::enum1
    if *e != 1 {
        t.common.error("bad enum", c::enum1)
    }
    *e = c::enum2
    if *e != 2 {
        t.common.error("bad enum", c::enum2)
    }
}

function test_cast_to_enum(mutable t: &testing::T) {
    let mutable e = c::enum_e(c::enum1)
    if e != 1 {
        t.common.error("bad enum", c::enum1)
    }
    e = c::enum_e(c::enum2)
    if e != 2 {
        t.common.error("bad enum", c::enum2)
    }
}

function test_atol(mutable t: &testing::T) {
    let l = atol("123")
    if l != 123 {
        t.common.error("Atol 123: ", l)
    }
}

function test_errno(mutable t: &testing::T) {
    let p = c::c_string("no-such-file")
    let m = c::c_string("r")
    let (f, err) = c::fopen(p, m)
    c::free(p as unsafe::Pointer)
    c::free(m as unsafe::Pointer)
    if err == nil {
        c::fclose(f)
        t.common.fatalf("C.fopen: should fail")
    }
    if err != syscall::ENOENT {
        t.common.fatalf("C.fopen: unexpected error: %v", err)
    }
}

function test_multiple_assign(mutable t: &testing::T) {
    if runtime::GOOS == "windows" and uses_ucrt(t) {
        t.common.skip("skipping test on Windows when linking with UCRT")
    }
    let p = c::c_string("234")
    let n = c::strtol(p, nil, 345)
    let m = c::strtol(p, nil, 10)
    defer c::free(p as unsafe::Pointer)
    if runtime::GOOS == "openbsd" {
        if (n != 0 and n != 239089) or m != 234 {
            t.common.fatal("Strtol x2: ", n, m)
        }
    } else if n != 0 or m != 234 {
        t.common.fatal("Strtol x2: ", n, m)
    }
}

let cuint = c::uint(0)

let mutable culong: c::Ulong = any::zero()

let mutable cchar: c::Char = any::zero()

export struct Context {
    ctx: &c::Struct_ibv_context,
}

function bench_cgo_call(mutable b: &testing::B) {
    b.run("add-int", function(b: &testing::B) {
        const X = c::int(2)
        const Y = c::int(3)
        {
            let mutable i = 0
            while i < b.n {
                c::add(X, Y)
                i += 1
            }
        }
    })
    b.run("one-pointer", function(b: &testing::B) {
        let mutable a0: c::VkDeviceCreateInfo = any::zero()
        {
            let mutable i = 0
            while i < b.n {
                c::handle_complex_pointer(&a0)
                i += 1
            }
        }
    })
    b.run("string-pointer-escape", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let mutable s: string = ""
                c::handle_go_string_pointer_escape((&s) as unsafe::Pointer)
                i += 1
            }
        }
    })
    b.run("string-pointer-noescape", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let mutable s: string = ""
                c::handle_go_string_pointer_noescape((&s) as unsafe::Pointer)
                i += 1
            }
        }
    })
    b.run("eight-pointers", function(b: &testing::B) {
        let mutable a0: c::VkDeviceCreateInfo = any::zero()
        let mutable a1: c::VkDeviceCreateInfo = any::zero()
        let mutable a2: c::VkDeviceCreateInfo = any::zero()
        let mutable a3: c::VkDeviceCreateInfo = any::zero()
        let mutable a4: c::VkDeviceCreateInfo = any::zero()
        let mutable a5: c::VkDeviceCreateInfo = any::zero()
        let mutable a6: c::VkDeviceCreateInfo = any::zero()
        let mutable a7: c::VkDeviceCreateInfo = any::zero()
        {
            let mutable i = 0
            while i < b.n {
                c::handle_complex_pointer8(&a0, &a1, &a2, &a3, &a4, &a5, &a6, &a7)
                i += 1
            }
        }
    })
    b.run("eight-pointers-nil", function(b: &testing::B) {
        let a0: &c::VkDeviceCreateInfo = any::zero()
        let a1: &c::VkDeviceCreateInfo = any::zero()
        let a2: &c::VkDeviceCreateInfo = any::zero()
        let a3: &c::VkDeviceCreateInfo = any::zero()
        let a4: &c::VkDeviceCreateInfo = any::zero()
        let a5: &c::VkDeviceCreateInfo = any::zero()
        let a6: &c::VkDeviceCreateInfo = any::zero()
        let a7: &c::VkDeviceCreateInfo = any::zero()
        {
            let mutable i = 0
            while i < b.n {
                c::handle_complex_pointer8(a0, a1, a2, a3, a4, a5, a6, a7)
                i += 1
            }
        }
    })
    b.run("eight-pointers-array", function(b: &testing::B) {
        let mutable a: [c::VkDeviceCreateInfo; 8] = ([any; 8])::zero()
        {
            let mutable i = 0
            while i < b.n {
                c::handle_complex_pointer8(&a[0], &a[1], &a[2], &a[3], &a[4], &a[5], &a[6], &a[7])
                i += 1
            }
        }
    })
    b.run("eight-pointers-slice", function(b: &testing::B) {
        let mutable a = ([c::VkDeviceCreateInfo])::with_length(8)
        {
            let mutable i = 0
            while i < b.n {
                c::handle_complex_pointer8(&a[0], &a[1], &a[2], &a[3], &a[4], &a[5], &a[6], &a[7])
                i += 1
            }
        }
    })
}

// Benchmark measuring overhead from Go to C and back to Go (via a callback)
function bench_callback(mutable b: &testing::B) {
    let mutable x = false
    {
        let mutable i = 0
        while i < b.n {
            nested_call(function() {
                x = true
            })
            i += 1
        }
    }
    if not x {
        b.common.fatal("nestedCall was not invoked")
    }
}

let mutable sink_string: string = ""

function bench_go_string(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_string = c::go_string(c::cstr)
            i += 1
        }
    }
    const WANT = "abcefghijklmnopqrstuvwxyzABCEFGHIJKLMNOPQRSTUVWXYZ1234567890"
    if sink_string != WANT {
        b.common.fatalf("%q != %q", sink_string, WANT)
    }
}

// Static (build-time) test that syntax traversal visits all operands of s[i:j:k].
function slice_operands(array: [integer; 2000]) {
    _ = array[c::kilo..<c::kilo].clip()
}

// set in cgo_thread_lock.go init
let mutable test_thread_lock_func = function(_: &testing::T) {
}

export function test_complex_align(mutable t: &testing::T) {
    if c::cplx_align.x != 3.14 {
        t.common.errorf("got %v, expected 3.14", c::cplx_align.x)
    }
    if c::cplx_align.y != 2.17 {
        t.common.errorf("got %v, expected 2.17", c::cplx_align.y)
    }
}

function test_check_const(t: &testing::T) {
    let p = c::malloc(c::size_t(unsafe::sizeof(c::int(0))))
    defer c::free(p)
    c::check_const_func(&c::CheckConstStruct { (*c::int)(p) }, c::check_const_val)
}

function duplicate_symbols() {
    fmt::printf("%v %v %v\n", c::base_symbol, c::alias_one, c::alias_two)
}

// This is really an os package test but here for convenience.
function test_set_env(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.common.logf("skipping test")
        return
    }
    const KEY = "CGO_OS_TEST_KEY"
    const VAL = "CGO_OS_TEST_VALUE"
    os::setenv(KEY, VAL)
    let keyc = c::c_string(KEY)
    defer c::free(keyc as unsafe::Pointer)
    let v = c::getenv(keyc)
    if v as unsafe::Pointer as uintptr == 0 {
        t.common.fatal("getenv returned NULL")
    }
    let vs = c::go_string(v)
    if vs != VAL {
        t.common.fatalf("getenv() = %q; want %q", vs, VAL)
    }
}

function call_bridge(f: c::IntFunc) -> integer {
    return c::bridge_int_func(f) as integer
}

function call_c_bridge(f: c::IntFunc) -> c::Int {
    return c::bridge_int_func(f)
}

function test_fp_var(mutable t: &testing::T) {
    const EXPECTED = 42
    let f = c::int_func(c::fortytwo)
    let res1 = c::bridge_int_func(f)
    {
        let r1 = res1 as integer
        if r1 != EXPECTED {
            t.common.errorf("got %d, want %d", r1, EXPECTED)
        }
    }
    let res2 = call_c_bridge(f)
    {
        let r2 = res2 as integer
        if r2 != EXPECTED {
            t.common.errorf("got %d, want %d", r2, EXPECTED)
        }
    }
    let r3 = call_bridge(f)
    if r3 != EXPECTED {
        t.common.errorf("got %d, want %d", r3, EXPECTED)
    }
}

// issue 1222
export struct AsyncEvent {
    event: c::Struct_ibv_async_event,
}

function test1635(mutable t: &testing::T) {
    c::scatter()
    {
        let v = c::hola
        if v != 0 {
            t.common.fatalf("C.hola is %d, should be 0", v)
        }
    }
    {
        let v = c::test_hola()
        if v != 0 {
            t.common.fatalf("C.testHola() is %d, should be 0", v)
        }
    }
}

function test_unsigned_int(mutable t: &testing::T) {
    let a = c::uint32_val as int64
    let b = 0xc008427b as int64
    if a != b {
        t.common.errorf("Incorrect unsigned int - got %x, want %x", a, b)
    }
}

function test3250(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.common.skip("not applicable on windows")
    }
    t.common.skip("skipped, see golang.org/issue/5885")
    let thres = 1
    let sig = syscall_dot_sigchld
    struct Result {
        n: integer,
        sig: os::Signal,
    }
    let sig_ch = Channel<os::Signal>::new(10)
    let mutable wait_start = Channel<struct {}>::new()
    let wait_done = Channel<Result>::new()
    signal::notify(sig_ch, sig)
    concurrently { function() {
        let mutable n = 0
        let alarm = time::after(time::SECOND * 3)
        loop {
            wait race {
                wait_start.receive() => {
                    wait_start = nil
                }
                let v = sig_ch.receive() => {
                    n += 1
                    if v != sig or n > thres {
                        wait_done.send(Result { n: n, sig: v })
                        return
                    }
                }
                alarm.receive() => {
                    wait_done.send(Result { n: n, sig: sig })
                    return
                }
            }
        }
    }() }
    wait_start.send(struct {})
    c::test_send_sig()
    let r = wait_done.receive()
    if r.sig != sig {
        t.common.fatalf("received signal %v, but want %v", r.sig, sig)
    }
    t.common.logf("got %d signals\n", r.n)
    if r.n <= thres {
        t.common.fatalf("expected more than %d", thres)
    }
}

function test_libgcc(mutable t: &testing::T) {
    let table: [struct { in: c::Int, out: c::Int }] = [
        struct { in: any, out: any } { in: 0, out: 0 },
        struct { in: any, out: any } { in: 1, out: 1 },
        struct { in: any, out: any } { in: -42, out: 42 },
        struct { in: any, out: any } { in: 1000300, out: 1000300 },
        struct { in: any, out: any } { in: 1 - (1 << 31), out: (1 << 31) - 1 }
    ]
    for v in table {
        {
            let o = c::vabs(v.in)
            if o != v.out {
                t.common.fatalf("abs(%d) got %d, should be %d", v.in, o, v.out)
                return
            }
        }
    }
}

function test3729(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.common.skip("skipping on windows")
    }
    let (_, mutable e) = c::g()
    if e != syscall::E2_BIG {
        t.common.errorf("got %q, expect %q", e, syscall::E2_BIG)
    }
    (_, e) = c::g2(c::einval, c::exp_a, c::exp_b, c::exp_c, c::exp_d)
    if e != syscall::EINVAL {
        t.common.errorf("got %q, expect %q", e, syscall::EINVAL)
    }
}

function test_printf(t: &testing::T) {
    c::say()
}

let issue4054a = [c::a, c::b, c::c, c::d, c::e, c::f, c::g, c::h, c::i, c::j]

function test4339(t: &testing::T) {
    c::handle4339(&c::exported4339)
}

function test_bool_align(mutable t: &testing::T) {
    let mutable b = c::c_bool(true, true, 10, true, false)
    if b != 10 {
        t.common.fatalf("found %d expected 10\n", b)
    }
    b = c::c_bool(true, true, 5, true, true)
    if b != 5 {
        t.common.fatalf("found %d expected 5\n", b)
    }
    b = c::c_bool(true, true, 3, true, false)
    if b != 3 {
        t.common.fatalf("found %d expected 3\n", b)
    }
    b = c::c_bool(false, false, 1, true, false)
    if b != 1 {
        t.common.fatalf("found %d expected 1\n", b)
    }
    b = c::c_bool(false, true, 200, true, false)
    if b != 200 {
        t.common.fatalf("found %d expected 200\n", b)
    }
}

function test4857() {
    _ = c::issue4857()
}

function test_cflags(mutable t: &testing::T) {
    let is_windows = c::is_windows == 1
    if is_windows != (runtime::GOOS == "windows") {
        t.common.errorf("is_windows: %v, runtime.GOOS: %s", is_windows, runtime::GOOS)
    }
    if c::common != 123 {
        t.common.errorf("common: %v (expected 123)", c::common)
    }
}

function test5227(t: &testing::T) {
    c::init()
}

function selectfont() -> c::Fontinfo {
    return c::sans_typeface
}

function test5242(mutable t: &testing::T) {
    {
        let got = c::issue5242(c::Foo {}, c::Bar {})
        if got != 5242 {
            t.common.errorf("got %v", got)
        }
    }
}

function test5603(mutable t: &testing::T) {
    let mutable x: [int64; 5] = ([int64; 5])::zero()
    let exp = c::issue5603exp as int64
    x[0] = c::issue5603foo0() as int64
    x[1] = c::issue5603foo1(nil) as int64
    x[2] = c::issue5603foo2(nil, nil) as int64
    x[3] = c::issue5603foo3(nil, nil, nil) as int64
    x[4] = c::issue5603foo4(nil, nil, nil, nil) as int64
    for (i, v) in x {
        if v != exp {
            t.common.errorf("issue5603foo%d() returns %v, expected %v", i, v, exp)
        }
    }
}

function test5337(t: &testing::T) {
    c::test5337()
}

function test5740(mutable t: &testing::T) {
    {
        let v = c::test5740a() + c::test5740b()
        if v != 5 {
            t.common.errorf("expected 5, got %v", v)
        }
    }
}

function test5986(t: &testing::T) {
    c::output5986()
}

function test6128() {
    _ = c::x
}

function test6390(mutable t: &testing::T) {
    let p1 = c::malloc(1024)
    if p1 == nil {
        t.common.fatalf("C.malloc(1024) returned nil")
    }
    let p2 = c::malloc(0)
    if p2 == nil {
        t.common.fatalf("C.malloc(0) returned nil")
    }
    c::free(p1)
    c::free(p2)
}

function test6472() {
    let s = &c::Z::zero()
    println(s.y[0].x)
}

function test6506() {
    let mutable x: c::Size_t = any::zero()
    c::calloc(x, x)
    c::malloc(x)
    c::realloc(nil, x)
    c::memcpy(nil, nil, x)
    c::memcmp(nil, nil, x)
    c::memmove(nil, nil, x)
    c::strncpy(nil, nil, x)
    c::strncmp(nil, nil, x)
    c::strncat(nil, nil, x)
    x = c::strxfrm(nil, nil, x)
    c::memchr(nil, 0, x)
    x = c::strcspn(nil, nil)
    x = c::strspn(nil, nil)
    c::memset(nil, 0, x)
    x = c::strlen(nil)
    _ = x
}

function test_naming(mutable t: &testing::T) {
    c::myfunc()
    c::myfunc_def()
    {
        let v = c::myvar
        if v != 5 {
            t.common.errorf("C.myvar = %d, want 5", v)
        }
    }
    {
        let v = c::myvar_def
        if v != 5 {
            t.common.errorf("C.myvar_def = %d, want 5", v)
        }
    }
    {
        let s = c::go_string(c::mytext)
        if s != "abcdef" {
            t.common.errorf("C.mytext = %q, want %q", s, "abcdef")
        }
    }
    {
        let s = c::go_string(c::mytext_def)
        if s != "abcdef" {
            t.common.errorf("C.mytext_def = %q, want %q", s, "abcdef")
        }
    }
    {
        let c = c::myenum
        if c != 1234 {
            t.common.errorf("C.myenum = %v, want 1234", c)
        }
    }
    {
        let c = c::myenum_def
        if c != 1234 {
            t.common.errorf("C.myenum_def = %v, want 1234", c)
        }
    }
    {
        const C = c::myenum
        if C != 1234 {
            t.common.errorf("C.myenum as const = %v, want 1234", C)
        }
    }
    {
        const C = c::myenum_def
        if C != 1234 {
            t.common.errorf("C.myenum as const = %v, want 1234", C)
        }
    }
    {
        let c = c::myint_def
        if c != 12345 {
            t.common.errorf("C.myint_def = %v, want 12345", c)
        }
    }
    {
        const C = c::myint_def
        if C != 12345 {
            t.common.errorf("C.myint as const = %v, want 12345", C)
        }
    }
    {
        let c = c::myfloat_def
        if c != 1.5 {
            t.common.errorf("C.myint_def = %v, want 1.5", c)
        }
    }
    {
        const C = c::myfloat_def
        if C != 1.5 {
            t.common.errorf("C.myint as const = %v, want 1.5", C)
        }
    }
    {
        let s = c::mystring_def
        if s != "hello" {
            t.common.errorf("C.mystring_def = %q, want %q", s, "hello")
        }
    }
}

function test6907(mutable t: &testing::T) {
    let want = "yarn"
    let s = c::issue6907_copy_string(want)
    defer c::free(s as unsafe::Pointer)
    {
        let got = c::go_string(s)
        if got != want {
            t.common.errorf("C.GoString(C.Issue6907CopyString(%q)) == %q, want %q", want, got, want)
        }
    }
}

function test7560(mutable t: &testing::T) {
    if c::offset7560() != 1 {
        t.common.skip("C compiler did not pack struct")
    }
    let mutable v: c::Misaligned = any::zero()
    let rt = reflect::type_of(&v).elem()
    if rt.num_field() != 2 or rt.field(0).name != "x" or rt.field(1).name != "_" {
        t.common.errorf("unexpected fields in C.misaligned:\n")
        {
            let mutable i = 0
            while i < rt.num_field() {
                t.common.logf("%+v\n", rt.field(i))
                i += 1
            }
        }
    }
}

function f() {
    let mutable x1: &c::Typedef_test7786 = any::zero()
    let mutable x2: &c::Struct_test7786 = any::zero()
    x1 = x2
    x2 = x1
    c::f7786(x1)
    c::f7786(x2)
    c::g7786(x1)
    c::g7786(x2)
    let mutable b1: &c::Typedef_body7786 = any::zero()
    let mutable b2: &c::Struct_body7786 = any::zero()
    b1 = b2
    b2 = b1
    c::b7786(b1)
    c::b7786(b2)
    c::c7786(b1)
    c::c7786(b2)
    let mutable u1: &c::Typedef_union7786 = any::zero()
    let mutable u2: &c::Union_union7786 = any::zero()
    u1 = u2
    u2 = u1
    c::u7786(u1)
    c::u7786(u2)
    c::v7786(u1)
    c::v7786(u2)
}

function test8092(mutable t: &testing::T) {
    let tests: [struct { s: string, a: &c::Char, b: &c::Char }] = [struct { s: string, a: any, b: any } { s: "text", a: &c::text[0], b: c::ctext() }, struct { s: string, a: any, b: any } { s: "data", a: &c::data[0], b: c::cdata() }]
    for test in tests {
        if test.a != test.b {
            t.common.errorf("%s: pointer mismatch: %v != %v", test.s, test.a, test.b)
        }
        {
            let got = c::go_string(test.a)
            if got != test.s {
                t.common.errorf("%s: points at %#v, want %#v", test.s, got, test.s)
            }
        }
    }
}

function issue8368(one: &c::Struct_one, two: &c::Struct_two) {
}

function issue8441(one: &c::One, two: &c::Two) {
    issue8441(two.x, one.x)
}

function test8811(t: &testing::T) {
    c::issue8811_execute()
}

function test9557(mutable t: &testing::T) {
    let foo = c::issue9557foo
    {
        let v = foo.a
        if v != 42 {
            t.common.fatalf("foo.a expected 42, but got %d", v)
        }
    }
    {
        let v = (*c::issue9557foo).a
        if v != 42 {
            t.common.fatalf("(*C.issue9557foo).a expected 42, but is %d", v)
        }
    }
    {
        let v = c::issue9557foo.a
        if v != 42 {
            t.common.fatalf("C.issue9557foo.a expected 42, but is %d", v)
        }
    }
}

function issue8331a() -> c::Issue8331 {
    return issue8331_var
}

function test10303(mutable t: &testing::T, n: integer) {
    if asan::ENABLED {
        t.common.skip("variable z is heap-allocated due to extra allocations with -asan; see #70079")
    }
    if runtime::COMPILER == "gccgo" {
        t.common.skip("gccgo permits C pointers on the stack")
    }
    if n > 0 {
        test10303(t, n - 1)
    }
    if t.common.failed() {
        return
    }
    let mutable x: c::Int = any::zero()
    let mutable y: c::Int = any::zero()
    let mutable z: c::Int = any::zero()
    let mutable v: c::Int = any::zero()
    let mutable si: c::Int = any::zero()
    let mutable s: c::Struct = any::zero()
    c::setintstar(&x)
    c::setintptr(&y)
    c::setvoidptr((&v) as unsafe::Pointer)
    s.p = &si
    c::setstruct(s)
    if ((&x) as unsafe::Pointer as uintptr) & ~0xfff == ((&z) as unsafe::Pointer as uintptr) & ~0xfff {
        t.common.error("C int* argument on stack")
    }
    if ((&y) as unsafe::Pointer as uintptr) & ~0xfff == ((&z) as unsafe::Pointer as uintptr) & ~0xfff {
        t.common.error("C intptr argument on stack")
    }
    if ((&v) as unsafe::Pointer as uintptr) & ~0xfff == ((&z) as unsafe::Pointer as uintptr) & ~0xfff {
        t.common.error("C void* argument on stack")
    }
    if ((&si) as unsafe::Pointer as uintptr) & ~0xfff == ((&z) as unsafe::Pointer as uintptr) & ~0xfff {
        t.common.error("C struct field pointer on stack")
    }
}

function test11925(mutable t: &testing::T) {
    if c::sizeof_struct_a11925 != unsafe::sizeof(c::Struct_a11925 {}) {
        t.common.errorf("size of a changed: C %d, Go %d", c::sizeof_struct_a11925, unsafe::sizeof(c::Struct_a11925 {}))
    }
    if c::sizeof_struct_b11925 != unsafe::sizeof(c::Struct_b11925 {}) {
        t.common.errorf("size of b changed: C %d, Go %d", c::sizeof_struct_b11925, unsafe::sizeof(c::Struct_b11925 {}))
    }
}

function test12030(mutable t: &testing::T) {
    let buf = (*c::char)(c::malloc(256))
    defer c::free(buf as unsafe::Pointer)
    for f in [1.0, 2.0, 3.14] {
        c::issue12030conv(buf, c::double(f))
        let got = c::go_string(buf)
        {
            let want = fmt::sprintf("d=%g", f)
            if got != want {
                t.common.fatalf("C.sprintf failed for %g: %q != %q", f, got, want)
            }
        }
    }
}

function test14838(mutable t: &testing::T) {
    let data: [byte] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
    let c_data = c::c_bytes(data)
    defer c::free(c_data)
    if c::check_cbytes((*c::char)(c_data), c::size_t(data.length())) == 0 {
        t.common.fatalf("mismatched data: expected %v, got %v", data, (*(c_data as unsafe::Pointer as &[byte; 10]))[..])
    }
}

let mutable sink: c::Int = any::zero()

function test17065(mutable t: &testing::T) {
    if runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        t.common.skip("broken on darwin; issue 17065")
    }
    for i in c::ii {
        sink = c::ii[i]
    }
}

function test17537(mutable t: &testing::T) {
    let mutable v = c::S17537 { 17537 }
    {
        let got = c::i17537(&v)
        let want = c::int(17537)
        if got != want {
            t.common.errorf("got %d, want %d", got, want)
        }
    }
    let mutable p = (*c::char)(c::malloc(1))
    defer c::free(p as unsafe::Pointer)
    *p = 17
    {
        let got = c::f17537(&p)
        let want = c::int(17)
        if got != want {
            t.common.errorf("got %d, want %d", got, want)
        }
    }
    c::f18298(nil)
    let v18298: c::T18298_2 = any::zero()
    c::g18298(c::t18298_1(v18298))
}

function test_api() {
    let mutable cs: &c::Char = any::zero()
    cs = c::c_string("hello")
    defer c::free(cs as unsafe::Pointer)
    let mutable s: string = ""
    s = c::go_string((*c::char)(c::api_hello))
    s = c::go_string_n((*c::char)(c::api_hello), c::int(6))
    let mutable b: [byte] = nil
    b = c::go_bytes(c::api_hello as unsafe::Pointer, c::int(6))
    (_, _) = (s, b)
    c::cstring_pointer_fun(nil)
}

function test18126(t: &testing::T) {
    let mutable p = c::malloc(1)
    let (_, err) = c::issue18126_c(&p)
    c::free(p)
    _ = err
}

function test18720(mutable t: &testing::T) {
    {
        let got = c::hello_world
        let want = "hello\000world"
        if got != want {
            t.common.errorf("C.HELLO_WORLD == %q, expected %q", got, want)
        }
    }
    {
        let got = c::var1
        let want = c::int(5)
        if got != want {
            t.common.errorf("C.VAR1 == %v, expected %v", got, want)
        }
    }
    {
        let got = *c::addr
        let want = c::int(5)
        if got != want {
            t.common.errorf("*C.ADDR == %v, expected %v", got, want)
        }
    }
    {
        let got = c::call
        let want = c::int(6)
        if got != want {
            t.common.errorf("C.CALL == %v, expected %v", got, want)
        }
    }
    {
        let got = c::call
        let want = c::int(7)
        if got != want {
            t.common.errorf("C.CALL == %v, expected %v", got, want)
        }
    }
    {
        let got = c::size_of_foo
        let want = 1
        if got != want {
            t.common.errorf("C.SIZE_OF_FOO == %v, expected %v", got, want)
        }
    }
}

function test20129(mutable t: &testing::T) {
    if c::issue20129 != 0 {
        t.common.fatal("test is broken")
    }
    c::issue20129_foo()
    if c::issue20129 != 1 {
        t.common.errorf("got %v but expected %v", c::issue20129, 1)
    }
    c::issue20129_bar()
    if c::issue20129 != 2 {
        t.common.errorf("got %v but expected %v", c::issue20129, 2)
    }
}

function test20369(mutable t: &testing::T) {
    if c::xuint64_max != math::MAX_UINT64 {
        t.common.fatalf("got %v, want %v", c::xuint64_max as uint64, math::MAX_UINT64 as uint64)
    }
}

let issue21668_x = c::x21668

function test21708(mutable t: &testing::T) {
    {
        let got = c::cast_to_int64
        let want = -1
        if got != want {
            t.common.errorf("C.CAST_TO_INT64 == %v, expected %v", got, want)
        }
    }
}

function test21809(mutable t: &testing::T) {
    let long_var = c::long(3)
    let typedef_var = c::my_signed_t(4)
    let typedef_typedef_var = c::my_signed2_t(5)
    {
        let ret = c::takes_long(long_var)
        if ret != 9 {
            t.common.errorf("got %v but expected %v", ret, 9)
        }
    }
    {
        let ret = c::takes_long(typedef_var)
        if ret != 16 {
            t.common.errorf("got %v but expected %v", ret, 16)
        }
    }
    {
        let ret = c::takes_long(typedef_typedef_var)
        if ret != 25 {
            t.common.errorf("got %v but expected %v", ret, 25)
        }
    }
    {
        let ret = c::takes_typedef(long_var)
        if ret != 9 {
            t.common.errorf("got %v but expected %v", ret, 9)
        }
    }
    {
        let ret = c::takes_typedef(typedef_var)
        if ret != 16 {
            t.common.errorf("got %v but expected %v", ret, 16)
        }
    }
    {
        let ret = c::takes_typedef(typedef_typedef_var)
        if ret != 25 {
            t.common.errorf("got %v but expected %v", ret, 25)
        }
    }
}

function test22906(t: &testing::T) {
    let x1: c::Jobject = 0
    _ = x1
    let x2: c::Jclass = 0
    _ = x2
    let x3: c::Jthrowable = 0
    _ = x3
    let x4: c::Jstring = 0
    _ = x4
    let x5: c::Jarray = 0
    _ = x5
    let x6: c::JbooleanArray = 0
    _ = x6
    let x7: c::JbyteArray = 0
    _ = x7
    let x8: c::JcharArray = 0
    _ = x8
    let x9: c::JshortArray = 0
    _ = x9
    let x10: c::JintArray = 0
    _ = x10
    let x11: c::JlongArray = 0
    _ = x11
    let x12: c::JfloatArray = 0
    _ = x12
    let x13: c::JdoubleArray = 0
    _ = x13
    let x14: c::JobjectArray = 0
    _ = x14
    let x15: c::Jweak = 0
    _ = x15
}

// issue 22958
// Nothing to run, just make sure this compiles.
export let mutable vissue22958: c::Issue22958Type = any::zero()

function test23356(mutable t: &testing::T) {
    {
        let got = c::a()
        let want = c::int(5)
        if got != want {
            t.common.errorf("C.a() == %v, expected %v", got, want)
        }
    }
    {
        let got = c::r()
        let want = c::int(3)
        if got != want {
            t.common.errorf("C.r() == %v, expected %v", got, want)
        }
    }
}

export function issue23720_f() {
    let x: c::Issue23720A = any::zero()
    c::issue23720_f(x)
}

function test24206(mutable t: &testing::T) {
    if runtime::GOOS != "linux" or runtime::GOARCH != "amd64" {
        t.common.skipf("skipping on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
    {
        let l = c::go_string(c::dangerous_string1()).length()
        if l != 123 {
            t.common.errorf("Incorrect string length - got %d, want 123", l)
        }
    }
    {
        let l = c::go_string(c::dangerous_string2()).length()
        if l != 4096 + 123 {
            t.common.errorf("Incorrect string length - got %d, want %d", l, 4096 + 123)
        }
    }
}

function issue25143sum(ns: [c::Int]...) -> c::Int {
    let mutable total = c::int(0)
    for n in ns {
        total += n
    }
    return total
}

function test25143(mutable t: &testing::T) {
    {
        let got = issue25143sum(1, 2, 3)
        let want = c::int(6)
        if got != want {
            t.common.errorf("issue25143sum(1, 2, 3) == %v, expected %v", got, want)
        }
    }
}

function test26066(mutable t: &testing::T) {
    let i = c::issue26066 as int64
    if i != -1 {
        t.common.errorf("got %d, want -1", i)
    }
}

// issue 26517
let mutable a: c::TypeOne = any::zero()

let mutable b: c::TypeTwo = any::zero()

function test27660(t: &testing::T) {
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let mutable ints = ([integer])::with_length(100)
    let mutable locks = ([sync::Mutex])::with_length(100)
    {
        let mutable i = 0
        while i < 100 {
            concurrently { function() {
                while ctx.err() == nil {
                    c::usleep(1000)
                    runtime::gosched()
                }
            }() }
            concurrently { function() {
                let mutable i = 0
                while ctx.err() == nil {
                    let j = rand::intn(100)
                    locks[j].lock()
                    ints[j] += 1
                    locks[j].unlock()
                    if i % (1 << 24) == 0 {
                        runtime::gosched()
                    }
                    i += 1
                }
            }() }
            time::sleep(time::MILLISECOND)
            i += 1
        }
    }
}

function twoargs_f() {
    let mutable v = struct { p: &byte } {}
    c::twoargs1(c::twoargs2(), c::twoargs3((&v) as unsafe::Pointer))
}

function issue28545_g(p: &&c::Char) {
    c::issue28545_f(p, -1, 0)
    c::issue28545_f(p, 2 + 3, complex(1, 1))
    c::issue28545_f(p, ISSUE28772_CONSTANT, ISSUE28772_CONSTANT2)
}

const ISSUE28772_CONSTANT = c::issue28772_constant

function offset(i: integer) -> uintptr {
    let pi: c::InnerPacked = any::zero()
    let po: c::OuterPacked = any::zero()
    let ui: c::InnerUnpacked = any::zero()
    let uo: c::OuterUnpacked = any::zero()
    when i is {
        0 => {
            return unsafe::offsetof(pi.f2)
        }
        1 => {
            return unsafe::offsetof(po.g2)
        }
        2 => {
            return unsafe::offsetof(ui.f2)
        }
        3 => {
            return unsafe::offsetof(uo.g2)
        }
        _ => {
            panic("can't happen")
        }
    }
}

function test28896(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 4 {
            let c = c::offset(c::int(i)) as uintptr
            let g = offset(i)
            if c != g {
                t.common.errorf("%d: C: %d != Go %d", i, c, g)
            }
            i += 1
        }
    }
}

export function issue29383(n: uint, size: uint) -> integer {
    if ~c::size_t(0) / c::size_t(n) < c::size_t(size) {
        return 0
    }
    return 0
}

export let vissue29748 = c::f29748(&c::S29748 { nil })

export function fissue299748() {
    c::f29748(&c::S29748 { nil })
}

let mutable issue29781_x = struct { export x: integer } {}

function issue29781_f(_: [integer]...) -> integer {
    return 0
}

function issue29781_g() {
    let mutable p: &c::Char = any::zero()
    c::issue29781_f(&p, c::issue29781_c + 1)
    c::issue29781_f(nil, c::int(0))
    c::issue29781_f(&p, c::int(0))
    c::issue29781_f(&p, c::int(0))
    c::issue29781_f(&p, c::int(issue29781_x.x))
}

function test30065(mutable t: &testing::T) {
    let mutable a: [byte; 256] = ([byte; 256])::zero()
    let mutable b = "a" as [byte]
    c::memcpy((&a) as unsafe::Pointer, (&b[0]) as unsafe::Pointer, 1)
    if a[0] != 'a' {
        t.common.errorf("&a failed: got %c, want %c", a[0], 'a')
    }
    b = "b" as [byte]
    c::memcpy((&a[0]) as unsafe::Pointer, (&b[0]) as unsafe::Pointer, 1)
    if a[0] != 'b' {
        t.common.errorf("&a[0] failed: got %c, want %c", a[0], 'b')
    }
    let mutable d = ([byte])::with_length(256)
    b = "c" as [byte]
    c::memcpy((&d[0]) as unsafe::Pointer, (&b[0]) as unsafe::Pointer, 1)
    if d[0] != 'c' {
        t.common.errorf("&d[0] failed: got %c, want %c", d[0], 'c')
    }
}

export function issue31093() {
    c::issue31093_f(c::ushort(0))
}

function test32579(mutable t: &testing::T) {
    let mutable s: [c::Struct_S32579; 1] = ([any; 1])::zero()
    c::memset((&s[0].data[0]) as unsafe::Pointer, 1, 1)
    if s[0].data[0] != 1 {
        t.common.errorf("&s[0].data[0] failed: got %d, want %d", s[0].data[0], 1)
    }
}

function test_handle(mutable t: &testing::T) {
    let ch = Channel<integer>::new()
    {
        let mutable i = 0
        while i < 42 {
            let h = cgo::new_handle(ch)
            concurrently { function() {
                c::c_func37033(c::uintptr_t(h))
            }() }
            {
                let v = ch.receive()
                if issue37033 != v {
                    t.common.fatalf("unexpected receiving value: got %d, want %d", v, issue37033)
                }
            }
            h.delete()
            i += 1
        }
    }
}

let issue38649: c::Netbsd_gid = 42

let issue39877: &c::Void = nil

export function issue40494() {
    c::issue40494(c::enum_enum40494(c::x_40494), (*c::union_union40494)(nil))
}

// Issue 45451.
function test45451(mutable t: &testing::T) {
    let u: &c::Issue45451 = any::zero()
    let typ = reflect::value_of(u).type().elem()
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.common.error("expected panic")
            }
        }
    }()
    _ = reflect::new(typ)
    t.common.errorf("reflect.New(%v) should have panicked", typ)
}

function func52542<T: [c::Int]>() {
}

struct Type52542<T: &c::FloatValue> {}

// issue67517 is just a compilation test, there is no runtime test.
function issue67517() {
    c::issue67517(&c::Issue67517struct { 0, nil })
    c::issue67517(&c::Issue67517struct { 0, nil })
    c::issue67517(&c::Issue67517struct { 0 + 1, nil })
}

// Issue 69086.
function test69086(mutable t: &testing::T) {
    let mutable s: c::Issue69086struct = any::zero()
    let typ = reflect::type_of(s)
    {
        let mutable i = 0
        while i < typ.num_field() {
            let f = typ.field(i)
            t.common.logf("field %d: name %s size %d align %d offset %d", i, f.name, f.type.size(), f.type.align(), f.offset)
            i += 1
        }
    }
    s.c = 1
    let mutable got = c::issue690861(&s)
    if got != 1 {
        t.common.errorf("field: got %d, want 1", got)
    }
    got = c::issue690862(1, 2, 3, s)
    if got != 1234 {
        t.common.errorf("call: got %d, want 1234", got)
    }
}

// Issue 75751: no runtime test, just make sure it compiles.
function test75751() -> integer {
    return ((*c::issue75751m) as integer) + ((*c::issue75751m2) as integer)
}

// Issue 76340.
function test76340(mutable t: &testing::T) {
    let empty_interface: c::GoInterface = any::zero()
    let r1 = c::issue76340test_from_c(empty_interface)
    if r1 != 0 {
        t.common.errorf("issue76340testFromC with nil interface: got %d, want 0", r1)
    }
    let r2 = c::issue76340return_from_c(42)
    if r2.t == nil and r2.v == nil {
        t.common.error("issue76340returnFromC(42) returned nil interface")
    }
    let r3 = c::issue76340return_from_c(0)
    if r3.t != nil or r3.v != nil {
        t.common.errorf("issue76340returnFromC(0) returned non-nil interface: got %v, want nil", r3)
    }
}

function test_dit_cgo(mutable t: &testing::T) {
    if not sys::dit_supported {
        t.common.skip("CPU does not support DIT")
    }
    let dit_already_enabled = sys::dit_enabled()
    c::enable_dit()
    if dit_already_enabled != sys::dit_enabled() {
        t.common.fatalf("DIT state not preserved across cgo call: before %t, after %t", dit_already_enabled, sys::dit_enabled())
    }
    subtle::with_data_independent_timing(function() {
        c::disable_dit()
        if not sys::dit_enabled() {
            t.common.fatal("DIT disabled after disabling in cgo call")
        }
    })
}

function test_dit_cgo_callback(mutable t: &testing::T) {
    if not sys::dit_supported {
        t.common.skip("CPU does not support DIT")
    }
    let dit_already_enabled = sys::dit_enabled()
    subtle::with_data_independent_timing(function() {
        if c::dit_callback_test() != 1 {
            t.common.fatal("DIT not enabled in cgo callback within WithDataIndependentTiming")
        }
    })
    if dit_already_enabled != sys::dit_enabled() {
        t.common.fatalf("DIT state not preserved across cgo callback: before %t, after %t", dit_already_enabled, sys::dit_enabled())
    }
}

function test_dit_cgo_callback_enable_dit(mutable t: &testing::T) {
    if not sys::dit_supported {
        t.common.skip("CPU does not support DIT")
    }
    let dit_already_enabled = sys::dit_enabled()
    c::dit_callback_enable_dit()
    if dit_already_enabled != sys::dit_enabled() {
        t.common.fatalf("DIT state not preserved across cgo callback: before %t, after %t", dit_already_enabled, sys::dit_enabled())
    }
}

function test_dit_cgo_callback_disable_dit(mutable t: &testing::T) {
    if not sys::dit_supported {
        t.common.skip("CPU does not support DIT")
    }
    let dit_already_enabled = sys::dit_enabled()
    subtle::with_data_independent_timing(function() {
        c::dit_callback_disable_dit()
        if not sys::dit_enabled() {
            t.common.fatal("DIT disabled after disabling in cgo call")
        }
    })
    if dit_already_enabled != sys::dit_enabled() {
        t.common.fatalf("DIT state not preserved across cgo callback: before %t, after %t", dit_already_enabled, sys::dit_enabled())
    }
}
