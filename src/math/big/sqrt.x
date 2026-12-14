// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/sqrt.go
module big

import math
import sync
import unsafe as _

//go:linkname three_once math/big.threeOnce
let mutable three_once: struct { export once: sync::Once, v: &FloatValue }

function three() -> &FloatValue {
    three_once.once.do(function() {
        three_once.v = new_float(3.0)
    })
    return three_once.v
}

// FloatValue.sqrt sets z to the rounded square root of x, and returns it.
// If z's precision is 0, it is changed to x's precision before the
// operation. Rounding is performed according to z's precision and
// rounding mode, but z's accuracy is not computed. Specifically, the
// result of z.Acc() is undefined.
// The function panics if z < 0. The value of z is undefined in that
// case.
export function (mutable z: &FloatValue).sqrt(mutable x: &FloatValue) -> &FloatValue {
    if DEBUG_FLOAT {
        x.validate()
    }
    if z.prec_field == 0 {
        z.prec_field = x.prec_field
    }
    if x.sign() == -1 {
        panic(ErrNaN { msg: "square root of negative operand" })
    }
    if x.form != FINITE {
        z.acc_field = EXACT
        z.form = x.form
        z.neg_field = x.neg_field
        return z
    }
    let prec = z.prec_field
    let b = x.mant_exp(z)
    z.prec_field = prec
    when b % 2 is {
        0 => {
        }
        1 => {
            z.exp += 1
        }
        -1 => {
            z.exp -= 1
        }
    }
    z.sqrt_inverse(z)
    return z.set_mant_exp(z, b / 2)
}

// Compute √x (to z.prec precision) by solving
// 1/t² - x = 0
// for t (using Newton's method), and then inverting.
function (mutable z: &FloatValue).sqrt_inverse(mutable x: &FloatValue) {
    let mutable u = new_float_inner(z.prec_field)
    let mutable v = new_float_inner(z.prec_field)
    let three_1 = three()
    let ng = function(mutable t: &FloatValue) -> &FloatValue {
        u.prec_field = t.prec_field
        v.prec_field = t.prec_field
        u.mul(t, t)
        u.mul(x, u)
        v.sub(three_1, u)
        u.mul(t, v)
        u.exp -= 1
        return t.set(u)
    }
    let (xf, _) = x.float64()
    let mutable sqi = new_float_inner(z.prec_field)
    sqi.set_float64(1 / math::sqrt(xf))
    {
        let prec = z.prec_field + 32
        while sqi.prec_field < prec {
            sqi.prec_field *= 2
            sqi = ng(sqi)
        }
    }
    z.mul(x, sqi)
}

//go:linkname new_float_inner math/big.newFloat
// new_float_inner returns a new *Float with space for twice the given
// precision.
function new_float_inner(prec2: uint32) -> &FloatValue {
    let mutable z = &FloatValue {}
    z.mant = z.mant.make(((prec2 / W) as integer) * 2)
    return z
}
