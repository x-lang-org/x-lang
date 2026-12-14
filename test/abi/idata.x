// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Excerpted from go/constant/value.go to capture a bug from there.

// X 0.0.1 — test/abi/idata.x
module main

import fmt
import math
import math.big

struct UnknownVal {}

struct IntVal {
    val: &big::Int,
}

struct RatVal {
    val: &big::Rat,
}

struct FloatVal {
    val: &big::FloatValue,
}

struct ComplexVal {
    re: Value,
    im: Value,
}

const PREC = 512

export function (UnknownVal).string() -> string {
    return "unknown"
}

export function (mutable x: IntVal).string() -> string {
    return x.val.string()
}

export function (x: RatVal).string() -> string {
    return rtof(x).string()
}

export function (x: FloatVal).string() -> string {
    let mutable f = x.val
    {
        let (x, _) = f.float64()
        if (f.sign() == 0) == (x == 0) and not math::is_inf(x, 0) {
            return fmt::sprintf("%.6g", x)
        }
    }
    return "OOPS"
}

export function (x: ComplexVal).string() -> string {
    return fmt::sprintf("(%s + %si)", x.re, x.im)
}

function new_float() -> &big::FloatValue {
    return (&big::FloatValue {}).set_prec(PREC)
}

//x:noinline
//x:registerparams
function itor(x: IntVal) -> RatVal {
    return RatVal { val: nil }
}

//x:noinline
//x:registerparams
function itof(x: IntVal) -> FloatVal {
    return FloatVal { val: nil }
}

function rtof(x: RatVal) -> FloatVal {
    return FloatVal { val: new_float().set_rat(x.val) }
}

export interface Value {
    function string() -> string
}

//x:noinline
//x:registerparams
export function to_float(x: Value) -> Value {
    when x is {
        IntVal as x => {
            if small_int(x.val) {
                return itor(x)
            }
            return itof(x)
        }
        RatVal | FloatVal as x => {
            return x
        }
        ComplexVal as x => {
            if sign(x.im) == 0 {
                return to_float(x.re)
            }
        }
    }
    return UnknownVal {}
}

//x:noinline
//x:registerparams
function small_int(x: &big::Int) -> boolean {
    return false
}

//x:noinline
//x:registerparams
export function sign(x: Value) -> integer {
    return 0
}

function main() {
    let v = RatVal { val: big::new_rat(22, 7) }
    let s = to_float(v).string()
    fmt::printf("s=%s\n", s)
}
