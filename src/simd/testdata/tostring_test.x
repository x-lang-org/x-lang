// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build goexperiment.simd

module testdata_test

import fmt
import simd
import testing

function fill_uint8s(mutable f: (i: integer) -> uint8) -> simd::Uint8s {
    let mutable l = simd::Uint8s {}.len()
    let mutable x = ([uint8])::with_length_and_capacity(l, l)
    for i in 0..<l {
        x[i] = f(i)
    }
    return simd::load_uint8s(x)
}

function fill_float32s(mutable f: (i: integer) -> float32) -> simd::Float32s {
    let mutable l = simd::Float32s {}.len()
    let mutable x = ([float32])::with_length_and_capacity(l, l)
    for i in 0..<l {
        x[i] = f(i)
    }
    return simd::load_float32s(x)
}

function string_for(mutable l: integer, mutable f: (i: integer) -> integer) -> string {
    let mutable pfx = "{"
    let mutable want: string = ""
    for i in 0..<l {
        want += pfx
        pfx = ","
        want += fmt::sprintf("%d", f(i))
    }
    want += "}"
    return want
}

export function test_to_string(mutable t: &testing::T) {
    let mutable a = fill_uint8s(function(mutable i: integer) -> uint8 {
        return (i as uint8) & 1
    })
    let mutable b = fill_uint8s(function(mutable i_1: integer) -> uint8 {
        return ((i_1 >> 1) as uint8) & 1
    })
    let mutable m = a.equal(b)
    let mutable wantm = string_for(a.len(), function(mutable i_2: integer) -> integer {
        if (i_2 & 1) == ((i_2 >> 1) & 1) {
            return 1
        }
        return 0
    })
    {
        let mutable got = m.string()
        if wantm != got {
            t.errorf("wantM=%s, got=%s", wantm, got)
        }
    }
    let mutable wanta = string_for(a.len(), function(mutable i_3: integer) -> integer {
        return i_3 & 1
    })
    {
        let mutable got_1 = a.string()
        if wanta != got_1 {
            t.errorf("wantA=%s, got=%s", wanta, got_1)
        }
    }
    let mutable f = fill_float32s(function(mutable i_4: integer) -> float32 {
        return (i_4 as float32)
    })
    let mutable wantf = string_for(f.len(), function(mutable i_5: integer) -> integer {
        return i_5
    })
    {
        let mutable got_2 = f.string()
        if wantf != got_2 {
            t.errorf("wantF=%s, got=%s", wantf, got_2)
        }
    }
}
