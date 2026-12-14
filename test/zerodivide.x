// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that zero division causes a panic.

// X 0.0.1 — test/zerodivide.x
module main

import fmt
import math
import runtime
import strings

export struct ErrorTest {
    name: string,
    fn: () -> unit,
    err: string,
}

let i: integer = 0

let j: integer = 0

let k: integer = 1

let i8: int8 = 0

let j8: int8 = 0

let k8: int8 = 1

let i16: int16 = 0

let j16: int16 = 0

let k16: int16 = 1

let i32: int32 = 0

let j32: int32 = 0

let k32: int32 = 1

let i64: int64 = 0

let j64: int64 = 0

let k64: int64 = 1

let bb: [int16] = [2, 0]

let u: uint = 0

let v: uint = 0

let w: uint = 1

let u8: uint8 = 0

let v8: uint8 = 0

let w8: uint8 = 1

let u16: uint16 = 0

let v16: uint16 = 0

let w16: uint16 = 1

let u32: uint32 = 0

let v32: uint32 = 0

let w32: uint32 = 1

let u64: uint64 = 0

let v64: uint64 = 0

let w64: uint64 = 1

let up: uintptr = 0

let vp: uintptr = 0

let wp: uintptr = 1

let f: float = 0

let g: float = 0

let h: float = 1

let f32: float32 = 0

let g32: float32 = 0

let h32: float32 = 1

let f64: float = 0

let g64: float = 0

let h64: float = 1

let inf: float = math::inf(1)

let neg_inf: float = math::inf(-1)

let nan: float = math::nan()

let c: complex64 = 0 + 0i

let d: complex64 = 0 + 0i

let e: complex64 = 1 + 1i

let c64: complex32 = 0 + 0i

let d64: complex32 = 0 + 0i

let e64: complex32 = 1 + 1i

let c128: complex64 = 0 + 0i

let d128: complex64 = 0 + 0i

let e128: complex64 = 1 + 1i

// Fool gccgo into thinking that these variables can change.
export function not_called() {
    i += 1
    j += 1
    k += 1
    i8 += 1
    j8 += 1
    k8 += 1
    i16 += 1
    j16 += 1
    k16 += 1
    i32 += 1
    j32 += 1
    k32 += 1
    i64 += 1
    j64 += 1
    k64 += 1
    u += 1
    v += 1
    w += 1
    u8 += 1
    v8 += 1
    w8 += 1
    u16 += 1
    v16 += 1
    w16 += 1
    u32 += 1
    v32 += 1
    w32 += 1
    u64 += 1
    v64 += 1
    w64 += 1
    up += 1
    vp += 1
    wp += 1
    f += 1
    g += 1
    h += 1
    f32 += 1
    g32 += 1
    h32 += 1
    f64 += 1
    g64 += 1
    h64 += 1
    c += 1 + 1i
    d += 1 + 1i
    e += 1 + 1i
    c64 += 1 + 1i
    d64 += 1 + 1i
    e64 += 1 + 1i
    c128 += 1 + 1i
    d128 += 1 + 1i
    e128 += 1 + 1i
}

let mutable tmp: any

// We could assign to _ but the compiler optimizes it too easily.
function use(v: any) {
    tmp = v
}

// Verify error/no error for all types.
let error_tests: [ErrorTest] = [ErrorTest { name: "int 0/0", fn: function() {
    use(i / j)
}, err: "divide" }, ErrorTest { name: "int8 0/0", fn: function() {
    use(i8 / j8)
}, err: "divide" }, ErrorTest { name: "int16 0/0", fn: function() {
    use(i16 / j16)
}, err: "divide" }, ErrorTest { name: "int32 0/0", fn: function() {
    use(i32 / j32)
}, err: "divide" }, ErrorTest { name: "int64 0/0", fn: function() {
    use(i64 / j64)
}, err: "divide" }, ErrorTest { name: "int 1/0", fn: function() {
    use(k / j)
}, err: "divide" }, ErrorTest { name: "int8 1/0", fn: function() {
    use(k8 / j8)
}, err: "divide" }, ErrorTest { name: "int16 1/0", fn: function() {
    use(k16 / j16)
}, err: "divide" }, ErrorTest { name: "int32 1/0", fn: function() {
    use(k32 / j32)
}, err: "divide" }, ErrorTest { name: "int64 1/0", fn: function() {
    use(k64 / j64)
}, err: "divide" }, ErrorTest { name: "int16 _ = bb[0]/bb[1]", fn: function() {
    _ = bb[0] / bb[1]
}, err: "divide" }, ErrorTest { name: "uint 0/0", fn: function() {
    use(u / v)
}, err: "divide" }, ErrorTest { name: "uint8 0/0", fn: function() {
    use(u8 / v8)
}, err: "divide" }, ErrorTest { name: "uint16 0/0", fn: function() {
    use(u16 / v16)
}, err: "divide" }, ErrorTest { name: "uint32 0/0", fn: function() {
    use(u32 / v32)
}, err: "divide" }, ErrorTest { name: "uint64 0/0", fn: function() {
    use(u64 / v64)
}, err: "divide" }, ErrorTest { name: "uintptr 0/0", fn: function() {
    use(up / vp)
}, err: "divide" }, ErrorTest { name: "uint 1/0", fn: function() {
    use(w / v)
}, err: "divide" }, ErrorTest { name: "uint8 1/0", fn: function() {
    use(w8 / v8)
}, err: "divide" }, ErrorTest { name: "uint16 1/0", fn: function() {
    use(w16 / v16)
}, err: "divide" }, ErrorTest { name: "uint32 1/0", fn: function() {
    use(w32 / v32)
}, err: "divide" }, ErrorTest { name: "uint64 1/0", fn: function() {
    use(w64 / v64)
}, err: "divide" }, ErrorTest { name: "uintptr 1/0", fn: function() {
    use(wp / vp)
}, err: "divide" }, ErrorTest { name: "float64 0/0", fn: function() {
    use(f / g)
}, err: "" }, ErrorTest { name: "float32 0/0", fn: function() {
    use(f32 / g32)
}, err: "" }, ErrorTest { name: "float64 0/0", fn: function() {
    use(f64 / g64)
}, err: "" }, ErrorTest { name: "float64 1/0", fn: function() {
    use(h / g)
}, err: "" }, ErrorTest { name: "float32 1/0", fn: function() {
    use(h32 / g32)
}, err: "" }, ErrorTest { name: "float64 1/0", fn: function() {
    use(h64 / g64)
}, err: "" }, ErrorTest { name: "float64 inf/0", fn: function() {
    use(inf / g64)
}, err: "" }, ErrorTest { name: "float64 -inf/0", fn: function() {
    use(neg_inf / g64)
}, err: "" }, ErrorTest { name: "float64 nan/0", fn: function() {
    use(nan / g64)
}, err: "" }, ErrorTest { name: "complex 0/0", fn: function() {
    use(c / d)
}, err: "" }, ErrorTest { name: "complex64 0/0", fn: function() {
    use(c64 / d64)
}, err: "" }, ErrorTest { name: "complex128 0/0", fn: function() {
    use(c128 / d128)
}, err: "" }, ErrorTest { name: "complex 1/0", fn: function() {
    use(e / d)
}, err: "" }, ErrorTest { name: "complex64 1/0", fn: function() {
    use(e64 / d64)
}, err: "" }, ErrorTest { name: "complex128 1/0", fn: function() {
    use(e128 / d128)
}, err: "" }]

function error_(fn: () -> unit) -> string {
    let mutable error_val: string = ""
    _ = error_val
    defer function() {
        {
            let e = recover()
            if e != nil {
                error_val = (assert_as<runtime::ErrorValue>(e)).error()
            }
        }
    }()
    fn()
    return ""
}

export struct FloatTest {
    f: float,
    g: float,
    out: float,
}

let float64_tests: [FloatTest] = [FloatTest { f: 0, g: 0, out: nan }, FloatTest { f: nan, g: 0, out: nan }, FloatTest { f: inf, g: 0, out: inf }, FloatTest { f: neg_inf, g: 0, out: neg_inf }]

function alike(a: float, b: float) -> boolean {
    when {
        math::is_nan(a) and math::is_nan(b) => {
            return true
        }
        a == b => {
            return math::signbit(a) == math::signbit(b)
        }
    }
    return false
}

function main() {
    let mutable bad = false
    for t in error_tests {
        let err = error_(t.fn)
        when {
            t.err == "" and err == "" => {
            }
            t.err != "" and err == "" => {
                if not bad {
                    bad = true
                    fmt::printf("BUG\n")
                }
                fmt::printf("%s: expected %q; got no error\n", t.name, t.err)
            }
            t.err == "" and err != "" => {
                if not bad {
                    bad = true
                    fmt::printf("BUG\n")
                }
                fmt::printf("%s: expected no error; got %q\n", t.name, err)
            }
            t.err != "" and err != "" => {
                if not strings::contains(err, t.err) {
                    if not bad {
                        bad = true
                        fmt::printf("BUG\n")
                    }
                    fmt::printf("%s: expected %q; got %q\n", t.name, t.err, err)
                    continue
                }
            }
        }
    }
    for t in float64_tests {
        let x = t.f / t.g
        if not alike(x, t.out) {
            if not bad {
                bad = true
                fmt::printf("BUG\n")
            }
            fmt::printf("%v/%v: expected %g error; got %g\n", t.f, t.g, t.out, x)
        }
    }
    if bad {
        panic("zerodivide")
    }
}
