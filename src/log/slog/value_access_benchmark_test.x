// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Benchmark for accessing Value values.

// Translated from go1.27.5 src/log/slog/value_access_benchmark_test.go
module slog

import testing
import time as time_pkg

// The "As" form is the slowest.
// The switch-panic and visitor times are almost the same.
// BenchmarkDispatch/switch-checked-8         	 8669427	       137.7 ns/op
// BenchmarkDispatch/As-8                     	 8212087	       145.3 ns/op
// BenchmarkDispatch/Visit-8                  	 8926146	       135.3 ns/op
export function benchmark_dispatch(mutable b: &testing::B) {
    let vs: [Value] = [
        int64_value(32768), uint64_value(0xfacecafe), string_value("anything"), bool_value(true),
        float64_value(1.2345), duration_value(time_pkg::SECOND), any_value(b)
    ]
    let mutable ii: int64 = 0
    let mutable s: string = ""
    let mutable bb: boolean = false
    let mutable u: uint64 = 0
    let mutable d: time_pkg::Duration = 0
    let mutable f: float = 0.0
    let mutable a: any = nil
    b.run("switch-checked", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                for v in vs {
                    when v.kind() is {
                        KIND_STRING => {
                            s = v.string()
                        }
                        KIND_INT64 => {
                            ii = v.int64()
                        }
                        KIND_UINT64 => {
                            u = v.uint64()
                        }
                        KIND_FLOAT64 => {
                            f = v.float64()
                        }
                        KIND_BOOL => {
                            bb = v.bool()
                        }
                        KIND_DURATION => {
                            d = v.duration()
                        }
                        KIND_ANY => {
                            a = v.any()
                        }
                        _ => {
                            panic("bad kind")
                        }
                    }
                }
                i += 1
            }
        }
        _ = ii
        _ = s
        _ = bb
        _ = u
        _ = d
        _ = f
        _ = a
    })
    b.run("As", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                for kv in vs {
                    {
                        let (v, ok) = kv.as_string()
                        if ok {
                            s = v
                        } else {
                            {
                                let (v, ok) = kv.as_int64()
                                if ok {
                                    ii = v
                                } else {
                                    {
                                        let (v, ok) = kv.as_uint64()
                                        if ok {
                                            u = v
                                        } else {
                                            {
                                                let (v, ok) = kv.as_float64()
                                                if ok {
                                                    f = v
                                                } else {
                                                    {
                                                        let (v, ok) = kv.as_bool()
                                                        if ok {
                                                            bb = v
                                                        } else {
                                                            {
                                                                let (v, ok) = kv.as_duration()
                                                                if ok {
                                                                    d = v
                                                                } else {
                                                                    {
                                                                        let (v, ok) = kv.as_any()
                                                                        if ok {
                                                                            a = v
                                                                        } else {
                                                                            panic("bad kind")
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                i += 1
            }
        }
        _ = ii
        _ = s
        _ = bb
        _ = u
        _ = d
        _ = f
        _ = a
    })
    b.run("Visit", function(mutable b: &testing::B) {
        let v = &SetVisitor {}
        while b.loop() {
            for kv in vs {
                kv.visit(v)
            }
        }
    })
}

struct SetVisitor {
    i: int64,
    s: string,
    b: boolean,
    u: uint64,
    d: time_pkg::Duration,
    f: float,
    a: any,
}

export function (mutable v: &SetVisitor).string(s: string) {
    v.s = s
}

export function (mutable v: &SetVisitor).int64(i: int64) {
    v.i = i
}

export function (mutable v: &SetVisitor).uint64(x: uint64) {
    v.u = x
}

export function (mutable v: &SetVisitor).float64(x: float) {
    v.f = x
}

export function (mutable v: &SetVisitor).bool(x: boolean) {
    v.b = x
}

export function (mutable v: &SetVisitor).duration(x: time_pkg::Duration) {
    v.d = x
}

export function (mutable v: &SetVisitor).any(x: any) {
    v.a = x
}

export function (a: Value).as_string() -> (string, boolean) {
    if a.kind() == KIND_STRING {
        return (a.str(), true)
    }
    return ("", false)
}

export function (a: Value).as_int64() -> (int64, boolean) {
    if a.kind() == KIND_INT64 {
        return (a.num as int64, true)
    }
    return (0, false)
}

export function (a: Value).as_uint64() -> (uint64, boolean) {
    if a.kind() == KIND_UINT64 {
        return (a.num, true)
    }
    return (0, false)
}

export function (a: Value).as_float64() -> (float, boolean) {
    if a.kind() == KIND_FLOAT64 {
        return (a.float(), true)
    }
    return (0, false)
}

export function (a: Value).as_bool() -> (boolean, boolean) {
    if a.kind() == KIND_BOOL {
        return (a.bool_inner(), true)
    }
    return (false, false)
}

export function (a: Value).as_duration() -> (time_pkg::Duration, boolean) {
    if a.kind() == KIND_DURATION {
        return (a.duration_inner(), true)
    }
    return (0, false)
}

export function (a: Value).as_any() -> (any, boolean) {
    if a.kind() == KIND_ANY {
        return (a.any_field, true)
    }
    return (nil, false)
}

// Problem: adding a type means adding a method, which is a breaking change.
// Using an unexported method to force embedding will make programs compile,
// But they will panic at runtime when we call the new method.
export interface Visitor {
    function string(_: string)
    function int64(_: int64)
    function uint64(_: uint64)
    function float64(_: float)
    function bool(_: boolean)
    function duration(_: time_pkg::Duration)
    function any(_: any)
}

export function (a: Value).visit(v: Visitor) {
    when a.kind() is {
        KIND_STRING => {
            v.string(a.str())
        }
        KIND_INT64 => {
            v.int64(a.num as int64)
        }
        KIND_UINT64 => {
            v.uint64(a.num)
        }
        KIND_BOOL => {
            v.bool(a.bool_inner())
        }
        KIND_FLOAT64 => {
            v.float64(a.float())
        }
        KIND_DURATION => {
            v.duration(a.duration_inner())
        }
        KIND_ANY => {
            v.any(a.any_field)
        }
        _ => {
            panic("bad kind")
        }
    }
}
