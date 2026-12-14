// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/iface_test.go
module runtime_test

import runtime
import testing

export interface I1 {
    function method1()
}

export interface I2 {
    function method1()
    function method2()
}

export type TS = uint16

export type TM = uintptr

export type TL = [uintptr; 2]

export function (TS).method1() {
}

export function (TS).method2() {
}

export function (TM).method1() {
}

export function (TM).method2() {
}

export function (TL).method1() {
}

export function (TL).method2() {
}

export type T8 = uint8

export type T16 = uint16

export type T32 = uint32

export type T64 = uint64

export type Tstr = string

export type Tslice = [byte]

export function (T8).method1() {
}

export function (T16).method1() {
}

export function (T32).method1() {
}

export function (T64).method1() {
}

export function (Tstr).method1() {
}

export function (Tslice).method1() {
}

let mutable e: any = nil

let mutable e_: any = nil

let mutable i1: I1 = nil

let mutable i2: I2 = nil

let mutable ts: TS = 0

let mutable tm: TM = 0

let mutable tl: TL = TL::zero()

let mutable ok: boolean = false

// Issue 9370
export function test_cmp_iface_concrete_alloc(mutable t: &testing::T) {
    if runtime::COMPILER != "gc" {
        t.common.skip("skipping on non-gc compiler")
    }
    let n = testing::allocs_per_run(100, function() {
        _ = e == ts
        _ = i1 == ts
        _ = e == 1
    })
    if n > 0 {
        t.common.fatalf("iface cmp allocs=%v; want 0", n)
    }
}

export function benchmark_eq_eface_concrete(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            _ = e == ts
            i += 1
        }
    }
}

export function benchmark_eq_iface_concrete(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            _ = i1 == ts
            i += 1
        }
    }
}

export function benchmark_ne_eface_concrete(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            _ = e != ts
            i += 1
        }
    }
}

export function benchmark_ne_iface_concrete(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            _ = i1 != ts
            i += 1
        }
    }
}

export function benchmark_conv_t2_e_byte_sized(mutable b: &testing::B) {
    b.run("bool", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                e = yes
                i += 1
            }
        }
    })
    b.run("uint8", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                e = eight8
                i += 1
            }
        }
    })
}

export function benchmark_conv_t2_e_small(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            e = ts
            i += 1
        }
    }
}

export function benchmark_conv_t2_e_uintptr(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            e = tm
            i += 1
        }
    }
}

export function benchmark_conv_t2_e_large(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            e = tl
            i += 1
        }
    }
}

export function benchmark_conv_t2_i_small(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i1 = ts
            i += 1
        }
    }
}

export function benchmark_conv_t2_i_uintptr(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i1 = tm
            i += 1
        }
    }
}

export function benchmark_conv_t2_i_large(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i1 = tl
            i += 1
        }
    }
}

export function benchmark_conv_i2_e(b: &testing::B) {
    i2 = tm
    {
        let mutable i = 0
        while i < b.n {
            e = i2
            i += 1
        }
    }
}

export function benchmark_conv_i2_i(b: &testing::B) {
    i2 = tm
    {
        let mutable i = 0
        while i < b.n {
            i1 = i2
            i += 1
        }
    }
}

export function benchmark_assert_e2_t(b: &testing::B) {
    e = tm
    {
        let mutable i = 0
        while i < b.n {
            tm = assert_as<TM>(e)
            i += 1
        }
    }
}

export function benchmark_assert_e2_t_large(b: &testing::B) {
    e = tl
    {
        let mutable i = 0
        while i < b.n {
            tl = assert_as<TL>(e)
            i += 1
        }
    }
}

export function benchmark_assert_e2_i(b: &testing::B) {
    e = tm
    {
        let mutable i = 0
        while i < b.n {
            i1 = assert_as<I1>(e)
            i += 1
        }
    }
}

export function benchmark_assert_i2_t(b: &testing::B) {
    i1 = tm
    {
        let mutable i = 0
        while i < b.n {
            tm = assert_as<TM>(i1)
            i += 1
        }
    }
}

export function benchmark_assert_i2_i(b: &testing::B) {
    i1 = tm
    {
        let mutable i = 0
        while i < b.n {
            i2 = assert_as<I2>(i1)
            i += 1
        }
    }
}

export function benchmark_assert_i2_e(b: &testing::B) {
    i1 = tm
    {
        let mutable i = 0
        while i < b.n {
            e = assert_as<any>(i1)
            i += 1
        }
    }
}

export function benchmark_assert_e2_e(b: &testing::B) {
    e = tm
    {
        let mutable i = 0
        while i < b.n {
            e_ = e
            i += 1
        }
    }
}

export function benchmark_assert_e2_t2(b: &testing::B) {
    e = tm
    {
        let mutable i = 0
        while i < b.n {
            (tm, ok) = try_as<TM>(e)
            i += 1
        }
    }
}

export function benchmark_assert_e2_t2_blank(b: &testing::B) {
    e = tm
    {
        let mutable i = 0
        while i < b.n {
            (_, ok) = try_as<TM>(e)
            i += 1
        }
    }
}

export function benchmark_assert_i2_e2(b: &testing::B) {
    i1 = tm
    {
        let mutable i = 0
        while i < b.n {
            (e, ok) = try_as<any>(i1)
            i += 1
        }
    }
}

export function benchmark_assert_i2_e2_blank(b: &testing::B) {
    i1 = tm
    {
        let mutable i = 0
        while i < b.n {
            (_, ok) = try_as<any>(i1)
            i += 1
        }
    }
}

export function benchmark_assert_e2_e2(b: &testing::B) {
    e = tm
    {
        let mutable i = 0
        while i < b.n {
            (e_, ok) = try_as<any>(e)
            i += 1
        }
    }
}

export function benchmark_assert_e2_e2_blank(b: &testing::B) {
    e = tm
    {
        let mutable i = 0
        while i < b.n {
            (_, ok) = try_as<any>(e)
            i += 1
        }
    }
}

export function test_non_escaping_conv_t2_e(mutable t: &testing::T) {
    let mutable m = ({any: boolean})::new()
    m[42] = true
    if not m[42] {
        t.common.fatalf("42 is not present in the map")
    }
    if m[0] {
        t.common.fatalf("0 is present in the map")
    }
    let n = testing::allocs_per_run(1000, function() {
        if m[0] {
            t.common.fatalf("0 is present in the map")
        }
    })
    if n != 0 {
        t.common.fatalf("want 0 allocs, got %v", n)
    }
}

export function test_non_escaping_conv_t2_i(mutable t: &testing::T) {
    let mutable m = ({I1: boolean})::new()
    m[42 as TM] = true
    if not m[42 as TM] {
        t.common.fatalf("42 is not present in the map")
    }
    if m[0 as TM] {
        t.common.fatalf("0 is present in the map")
    }
    let n = testing::allocs_per_run(1000, function() {
        if m[0 as TM] {
            t.common.fatalf("0 is present in the map")
        }
    })
    if n != 0 {
        t.common.fatalf("want 0 allocs, got %v", n)
    }
}

export function test_zero_conv_t2x(mutable t: &testing::T) {
    let tests: [struct { name: string, fn: () -> unit }] = [struct { name: string, fn: () -> unit } { name: "E8", fn: function() {
        e = eight8
    } }, struct { name: string, fn: () -> unit } { name: "E16", fn: function() {
        e = zero16
    } }, struct { name: string, fn: () -> unit } { name: "E32", fn: function() {
        e = zero32
    } }, struct { name: string, fn: () -> unit } { name: "E64", fn: function() {
        e = zero64
    } }, struct { name: string, fn: () -> unit } { name: "Estr", fn: function() {
        e = zerostr
    } }, struct { name: string, fn: () -> unit } { name: "Eslice", fn: function() {
        e = zeroslice
    } }, struct { name: string, fn: () -> unit } { name: "Econstflt", fn: function() {
        e = 99.0
    } }, struct { name: string, fn: () -> unit } { name: "Econststr", fn: function() {
        e = "change"
    } }, struct { name: string, fn: () -> unit } { name: "I8", fn: function() {
        i1 = eight8_i
    } }, struct { name: string, fn: () -> unit } { name: "I16", fn: function() {
        i1 = zero16_i
    } }, struct { name: string, fn: () -> unit } { name: "I32", fn: function() {
        i1 = zero32_i
    } }, struct { name: string, fn: () -> unit } { name: "I64", fn: function() {
        i1 = zero64_i
    } }, struct { name: string, fn: () -> unit } { name: "Istr", fn: function() {
        i1 = zerostr_i
    } }, struct { name: string, fn: () -> unit } { name: "Islice", fn: function() {
        i1 = zeroslice_i
    } }]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let n = testing::allocs_per_run(1000, test.fn)
            if n != 0 {
                t.common.errorf("want zero allocs, got %v", n)
            }
        })
    }
}

let eight8: uint8 = 8

let eight8_i: T8 = 8

let yes: boolean = true

let zero16: uint16 = 0

let zero16_i: T16 = 0

let one16: uint16 = 1

let thousand16: uint16 = 1000

let zero32: uint32 = 0

let zero32_i: T32 = 0

let one32: uint32 = 1

let thousand32: uint32 = 1000

let zero64: uint64 = 0

let zero64_i: T64 = 0

let one64: uint64 = 1

let thousand64: uint64 = 1000

let zerostr: string = ""

let zerostr_i: Tstr = ""

let nzstr: string = "abc"

let zeroslice: [byte] = nil

let zeroslice_i: Tslice = nil

let nzslice: [byte] = "abc" as [byte]

let mutable zerobig: [byte; 512] = ([byte; 512])::zero()

let nzbig: [byte; 512] = [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 1
]

export function benchmark_conv_t2_ezero(mutable b: &testing::B) {
    b.run("zero", function(mutable b: &testing::B) {
        b.run("16", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = zero16
                    i += 1
                }
            }
        })
        b.run("32", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = zero32
                    i += 1
                }
            }
        })
        b.run("64", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = zero64
                    i += 1
                }
            }
        })
        b.run("str", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = zerostr
                    i += 1
                }
            }
        })
        b.run("slice", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = zeroslice
                    i += 1
                }
            }
        })
        b.run("big", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = zerobig
                    i += 1
                }
            }
        })
    })
    b.run("nonzero", function(mutable b: &testing::B) {
        b.run("str", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = nzstr
                    i += 1
                }
            }
        })
        b.run("slice", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = nzslice
                    i += 1
                }
            }
        })
        b.run("big", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = nzbig
                    i += 1
                }
            }
        })
    })
    b.run("smallint", function(mutable b: &testing::B) {
        b.run("16", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = one16
                    i += 1
                }
            }
        })
        b.run("32", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = one32
                    i += 1
                }
            }
        })
        b.run("64", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = one64
                    i += 1
                }
            }
        })
    })
    b.run("largeint", function(mutable b: &testing::B) {
        b.run("16", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = thousand16
                    i += 1
                }
            }
        })
        b.run("32", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = thousand32
                    i += 1
                }
            }
        })
        b.run("64", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    e = thousand64
                    i += 1
                }
            }
        })
    })
}
