// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/value_test.go
module slog

import fmt
import internal.asan
import reflect
import strings
import testing
import time as time_pkg
import unsafe

export function test_kind_string(mutable t: &testing::T) {
    {
        let got = KIND_GROUP.string()
        let want = "Group"
        if got != want {
            t.errorf("got %q, want %q", got, want)
        }
    }
}

export function test_value_equal(mutable t: &testing::T) {
    let mutable x: integer = 0
    let mutable y: integer = 0
    let vals: [Value] = [
        Value {}, int64_value(1), int64_value(2), float64_value(3.5), float64_value(3.7),
        bool_value(true), bool_value(false), time_value(test_time), time_value(time_pkg::Time {}),
        time_value(time_pkg::date(2001, 1, 2, 3, 4, 5, 0, time_pkg::utc)),
        time_value(time_pkg::date(2300, 1, 1, 0, 0, 0, 0, time_pkg::utc)),
        time_value(time_pkg::date(1715, 6, 13, 0, 25, 26, 290448384, time_pkg::utc)),
        any_value(&x), any_value(&y), group_value(bool_val("b", true), int_val("i", 3)),
        group_value(bool_val("b", true), int_val("i", 4)),
        group_value(bool_val("b", true), int_val("j", 4)), duration_value(3 * time_pkg::SECOND),
        duration_value(2 * time_pkg::SECOND), string_value("foo"), string_value("fuu")
    ]
    for (i, v1) in vals {
        for (j, v2) in vals {
            let got = v1.equal(v2)
            let want = i == j
            if got != want {
                t.errorf("%v.Equal(%v): got %t, want %t", v1, v2, got, want)
            }
        }
    }
}

function panics(f: () -> unit) -> boolean {
    let mutable b: boolean = false
    _ = b
    defer function() {
        {
            let x = recover()
            if x != nil {
                b = true
            }
        }
    }()
    f()
    return false
}

export function test_value_string(mutable t: &testing::T) {
    for test in [
        struct { v: Value, want: string } { v: int64_value(-3), want: "-3" },
        struct { v: Value, want: string } { v: uint64_value(1), want: "1" },
        struct { v: Value, want: string } { v: float64_value(.15), want: "0.15" },
        struct { v: Value, want: string } { v: bool_value(true), want: "true" },
        struct { v: Value, want: string } { v: string_value("foo"), want: "foo" },
        struct { v: Value, want: string } { v: time_value(test_time), want: "2000-01-02 03:04:05 +0000 UTC" },
        struct { v: Value, want: string } { v: any_value((3 * time_pkg::SECOND) as time_pkg::Duration), want: "3s" },
        struct { v: Value, want: string } { v: group_value(int_val("a", 1), bool_val("b", true)), want: "[a=1 b=true]" }
    ] {
        {
            let got = test.v.string()
            if got != test.want {
                t.errorf("%#v:\ngot  %q\nwant %q", test.v, got, test.want)
            }
        }
    }
}

export function test_value_no_alloc(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("test allocates more with -asan; see #70079")
    }
    let mutable i: int64 = 0
    let mutable u: uint64 = 0
    let mutable f: float = 0.0
    let mutable b: boolean = false
    let mutable s: string = ""
    let mutable x: any = nil
    let p = &i
    let mutable d: time_pkg::Duration = 0
    let mutable tm = time_pkg::Time {}
    let a = testing::allocs_per_run(5, function() {
        i = int64_value(1).int64()
        u = uint64_value(1).uint64()
        f = float64_value(1).float64()
        b = bool_value(true).bool()
        s = string_value("foo").string()
        d = duration_value(d).duration()
        tm = time_value(test_time).time()
        x = any_value(p).any()
    }) as integer
    if a != 0 {
        t.errorf("got %d allocs, want zero", a)
    }
    _ = u
    _ = f
    _ = b
    _ = s
    _ = x
    _ = tm
}

export function test_any_level_alloc(t: &testing::T) {
    let mutable a = Value {}
    let x = LEVEL_DEBUG + 100
    want_allocs(t, 0, function() {
        a = any_value(x)
    })
    _ = a
}

export function test_any_value(mutable t: &testing::T) {
    for test in [
        struct { in: any, want: Value } { in: 1, want: int_value(1) },
        struct { in: any, want: Value } { in: 1.5, want: float64_value(1.5) },
        struct { in: any, want: Value } { in: 2.5 as float32, want: float64_value(2.5) },
        struct { in: any, want: Value } { in: "s", want: string_value("s") },
        struct { in: any, want: Value } { in: true, want: bool_value(true) },
        struct { in: any, want: Value } { in: test_time, want: time_value(test_time) },
        struct { in: any, want: Value } { in: time_pkg::HOUR, want: duration_value(time_pkg::HOUR) },
        struct { in: any, want: Value } { in: ([Attr]) { int_val("i", 3) }, want: group_value(int_val("i", 3)) },
        struct { in: any, want: Value } { in: int_value(4), want: int_value(4) },
        struct { in: any, want: Value } { in: 2 as uint, want: uint64_value(2) },
        struct { in: any, want: Value } { in: 3 as uint8, want: uint64_value(3) },
        struct { in: any, want: Value } { in: 4 as uint16, want: uint64_value(4) },
        struct { in: any, want: Value } { in: 5 as uint32, want: uint64_value(5) },
        struct { in: any, want: Value } { in: 6 as uint64, want: uint64_value(6) },
        struct { in: any, want: Value } { in: 7 as uintptr, want: uint64_value(7) },
        struct { in: any, want: Value } { in: 8 as int8, want: int64_value(8) },
        struct { in: any, want: Value } { in: 9 as int16, want: int64_value(9) },
        struct { in: any, want: Value } { in: 10 as int32, want: int64_value(10) },
        struct { in: any, want: Value } { in: 11 as int64, want: int64_value(11) }
    ] {
        let got = any_value(test.in)
        if not got.equal(test.want) {
            t.errorf("%v (%[1]T): got %v (kind %s), want %v (kind %s)", test.in, got, got.kind(), test.want, test.want.kind())
        }
    }
}

export function test_value_any(mutable t: &testing::T) {
    for want in [
        nil, LEVEL_DEBUG + 100, time_pkg::utc, KIND_BOOL, ([Attr]) { int_val("a", 1) }, 2 as int64,
        3 as uint64, true, time_pkg::MINUTE, time_pkg::Time {}, 3.14, "foo"
    ] {
        let v = any_value(want)
        let got = v.any()
        if not reflect::deep_equal(got, want) {
            t.errorf("got %v, want %v", got, want)
        }
    }
}

export function test_log_value(mutable t: &testing::T) {
    let want = "replaced"
    let mutable r = &Replace { v: string_value(want) }
    let mutable v = any_value(r)
    {
        let g = v.kind()
        let w = KIND_LOG_VALUER
        if g != w {
            t.errorf("got %s, want %s", g, w)
        }
    }
    let mutable got = v.log_valuer().log_value().any()
    if got != want {
        t.errorf("got %#v, want %#v", got, want)
    }
    got = v.resolve().any()
    if got != want {
        t.errorf("got %#v, want %#v", got, want)
    }
    r.v = any_value(r)
    got = any_value(r).resolve().any()
    {
        let (_, ok) = try_as<Error>(got)
        if not ok {
            t.errorf("expected error, got %T", got)
        }
    }
    let c = any_val("c", &Replace { v: string_value("d") })
    v = any_value(&Replace { v: group_value(int_val("a", 1), group("b", c)) })
    let got2 = assert_as<[Attr]>(v.resolve().any())
    let want2: [Attr] = [int_val("a", 1), group("b", c)]
    if not attrs_equal(got2, want2) {
        t.errorf("got %v, want %v", got2, want2)
    }
    v = any_value(PanickingLogValue {})
    got = v.resolve().any()
    let (got_err, ok) = try_as<Error>(got)
    if not ok {
        t.errorf("expected error, got %T", got)
    }
    {
        let got = got_err.error()
        let want = "TestLogValue"
        if not strings::contains(got, want) {
            t.errorf("got %q, want substring %q", got, want)
        }
    }
}

export function test_value_time(mutable t: &testing::T) {
    for tm in [time_pkg::Time {}, time_pkg::unix(0, 1e15), time_pkg::date(2300, 1, 1, 0, 0, 0, 0, time_pkg::utc)] {
        let got = time_value(tm).time()
        if not got.equal(tm) {
            t.errorf("got %s (%#[1]v), want %s (%#[2]v)", got, tm)
        }
        {
            let g = got.location()
            let w = tm.location()
            if g != w {
                t.errorf("%s: location: got %v, want %v", tm, g, w)
            }
        }
    }
}

export function test_empty_group(mutable t: &testing::T) {
    let g = group_value(int_val("a", 1), group("g1", group("g2")), group("g3", group("g4", int_val("b", 2))))
    let got = g.group()
    let want: [Attr] = [int_val("a", 1), group("g3", group("g4", int_val("b", 2)))]
    if not attrs_equal(got, want) {
        t.errorf("\ngot  %v\nwant %v", got, want)
    }
}

struct Replace {
    v: Value,
}

export function (r: &Replace).log_value() -> Value {
    return r.v
}

struct PanickingLogValue {}

export function (PanickingLogValue).log_value() -> Value {
    panic("bad")
}

// Run this with and without -tags unsafe_kvs to compare.
export function benchmark_unsafe_strings(mutable b: &testing::B) {
    b.report_allocs()
    let dst = ([Value])::with_length(100)
    let mutable src = ([Value])::with_length(dst.length())
    b.logf("Value size = %d", unsafe::sizeof(Value {}))
    for i in 0..<src.length() {
        src[i] = string_value(fmt::sprintf("string#%d", i))
    }
    let mutable d: string = ""
    while b.loop() {
        dst.copy_from(src)
        for a in dst {
            d = a.string()
        }
    }
    _ = d
}
