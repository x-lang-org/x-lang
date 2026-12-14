// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements multi-precision rational numbers.

// Translated from go1.27.5 src/math/big/rat.go
module big

import fmt
import math
import unsafe as _

// A Rat represents a quotient a/b of arbitrary precision.
// The zero value for a Rat represents the value 0.
// Operations always take pointer arguments (*Rat) rather
// than Rat values, and each unique Rat value requires
// its own unique *Rat pointer. To "copy" a Rat value,
// an existing (or newly allocated) Rat must be set to
// a new value using the `Rat.set` method; shallow copies
// of Rats are not supported and may lead to errors.
export struct Rat {
    a: Int,
    b: Int,
}

//go:linkname new_rat math/big.NewRat
// new_rat creates a new `Rat` with numerator a and denominator b.
export function new_rat(a: int64, b: int64) -> &Rat {
    return (&Rat {}).set_frac64(a, b)
}

// Rat.set_float64 sets z to exactly f and returns z.
// If f is not finite, SetFloat returns nil.
export function (mutable z: &Rat).set_float64(f: float) -> &Rat {
    const EXP_MASK = (1 << 11) - 1
    let bits = math::float64bits(f)
    let mutable mantissa = bits & ((1 << 52) - 1)
    let mutable exp = ((bits >> 52) & EXP_MASK) as integer
    when exp is {
        EXP_MASK => {
            return nil
        }
        0 => {
            exp -= 1022
        }
        _ => {
            mantissa |= 1 << 52
            exp -= 1023
        }
    }
    let mutable shift = 52 - exp
    while mantissa & 1 == 0 and shift > 0 {
        mantissa >>= 1
        shift -= 1
    }
    z.a.set_uint64(mantissa)
    z.a.neg_field = f < 0
    z.b.set(int_one)
    if shift > 0 {
        z.b.lsh(&z.b, shift as uint)
    } else {
        z.a.lsh(&z.a, (-shift) as uint)
    }
    return z.norm()
}

//go:linkname quot_to_float32 math/big.quotToFloat32
// quot_to_float32 returns the non-negative float32 value
// nearest to the quotient a/b, using round-to-even in
// halfway cases. It does not mutate its arguments.
// Preconditions: b is non-zero; a and b have no common factors.
function quot_to_float32(stk: &Stack, a: Nat, b: Nat) -> (float32, boolean) {
    let mutable f: float32 = 0.0
    let mutable exact: boolean = false
    // float size in bits
    const FSIZE = 32
    // mantissa
    const MSIZE = 23
    const MSIZE1 = MSIZE + 1
    const MSIZE2 = MSIZE1 + 1
    // exponent
    const ESIZE = FSIZE - MSIZE1
    const EBIAS = (1 << (ESIZE - 1)) - 1
    const EMIN = 1 - EBIAS
    const EMAX = EBIAS
    let alen = a.bit_len()
    if alen == 0 {
        return (0, true)
    }
    let blen = b.bit_len()
    if blen == 0 {
        panic("division by zero")
    }
    let mutable exp = alen - blen
    let mutable a2: Nat = nil
    let mutable b2: Nat = nil
    a2 = a2.set(a)
    b2 = b2.set(b)
    {
        let shift = MSIZE2 - exp
        if shift > 0 {
            a2 = a2.lsh(a2, shift as uint)
        } else if shift < 0 {
            b2 = b2.lsh(b2, (-shift) as uint)
        }
    }
    let mutable q: Nat = nil
    let mutable r: Nat = nil
    (q, r) = q.div(stk, a2, a2, b2)
    let mutable mantissa = low32(q)
    let mutable have_rem = r.length() > 0
    if mantissa >> MSIZE2 == 1 {
        if mantissa & 1 == 1 {
            have_rem = true
        }
        mantissa >>= 1
        exp += 1
    }
    if mantissa >> MSIZE1 != 1 {
        panic(fmt::sprintf("expected exactly %d bits of result", MSIZE2))
    }
    if EMIN - MSIZE <= exp and exp <= EMIN {
        let shift = (EMIN - (exp - 1)) as uint
        let lostbits = mantissa & ((1 << shift) - 1)
        have_rem = have_rem or lostbits != 0
        mantissa >>= shift
        exp = 2 - EBIAS
    }
    exact = not have_rem
    if mantissa & 1 != 0 {
        exact = false
        if have_rem or mantissa & 2 != 0 {
            {
                mantissa += 1
                if mantissa >= 1 << MSIZE2 {
                    mantissa >>= 1
                    exp += 1
                }
            }
        }
    }
    mantissa >>= 1
    f = math::ldexp(mantissa as float, exp - MSIZE1) as float32
    if math::is_inf(f as float, 0) {
        exact = false
    }
    return (f, exact)
}

//go:linkname quot_to_float64 math/big.quotToFloat64
// quot_to_float64 returns the non-negative float64 value
// nearest to the quotient a/b, using round-to-even in
// halfway cases. It does not mutate its arguments.
// Preconditions: b is non-zero; a and b have no common factors.
function quot_to_float64(stk: &Stack, a: Nat, b: Nat) -> (float, boolean) {
    let mutable f: float = 0.0
    let mutable exact: boolean = false
    // float size in bits
    const FSIZE = 64
    // mantissa
    const MSIZE = 52
    const MSIZE1 = MSIZE + 1
    const MSIZE2 = MSIZE1 + 1
    // exponent
    const ESIZE = FSIZE - MSIZE1
    const EBIAS = (1 << (ESIZE - 1)) - 1
    const EMIN = 1 - EBIAS
    const EMAX = EBIAS
    let alen = a.bit_len()
    if alen == 0 {
        return (0, true)
    }
    let blen = b.bit_len()
    if blen == 0 {
        panic("division by zero")
    }
    let mutable exp = alen - blen
    let mutable a2: Nat = nil
    let mutable b2: Nat = nil
    a2 = a2.set(a)
    b2 = b2.set(b)
    {
        let shift = MSIZE2 - exp
        if shift > 0 {
            a2 = a2.lsh(a2, shift as uint)
        } else if shift < 0 {
            b2 = b2.lsh(b2, (-shift) as uint)
        }
    }
    let mutable q: Nat = nil
    let mutable r: Nat = nil
    (q, r) = q.div(stk, a2, a2, b2)
    let mutable mantissa = low64(q)
    let mutable have_rem = r.length() > 0
    if mantissa >> MSIZE2 == 1 {
        if mantissa & 1 == 1 {
            have_rem = true
        }
        mantissa >>= 1
        exp += 1
    }
    if mantissa >> MSIZE1 != 1 {
        panic(fmt::sprintf("expected exactly %d bits of result", MSIZE2))
    }
    if EMIN - MSIZE <= exp and exp <= EMIN {
        let shift = (EMIN - (exp - 1)) as uint
        let lostbits = mantissa & ((1 << shift) - 1)
        have_rem = have_rem or lostbits != 0
        mantissa >>= shift
        exp = 2 - EBIAS
    }
    exact = not have_rem
    if mantissa & 1 != 0 {
        exact = false
        if have_rem or mantissa & 2 != 0 {
            {
                mantissa += 1
                if mantissa >= 1 << MSIZE2 {
                    mantissa >>= 1
                    exp += 1
                }
            }
        }
    }
    mantissa >>= 1
    f = math::ldexp(mantissa as float, exp - MSIZE1)
    if math::is_inf(f, 0) {
        exact = false
    }
    return (f, exact)
}

// Rat.float32 returns the nearest float32 value for x and a bool indicating
// whether f represents x exactly. If the magnitude of x is too large to
// be represented by a float32, f is an infinity and exact is false.
// The sign of f always matches the sign of x, even if f == 0.
export function (x: &Rat).float32() -> (float32, boolean) {
    let mutable f: float32 = 0.0
    let mutable exact: boolean = false
    let mutable b = x.b.abs_field
    if b.length() == 0 {
        b = nat_one
    }
    let mutable stk = get_stack()
    defer stk.free()
    (f, exact) = quot_to_float32(stk, x.a.abs_field, b)
    if x.a.neg_field {
        f = -f
    }
    return (f, exact)
}

// Rat.float64 returns the nearest float64 value for x and a bool indicating
// whether f represents x exactly. If the magnitude of x is too large to
// be represented by a float64, f is an infinity and exact is false.
// The sign of f always matches the sign of x, even if f == 0.
export function (x: &Rat).float64() -> (float, boolean) {
    let mutable f: float = 0.0
    let mutable exact: boolean = false
    let mutable b = x.b.abs_field
    if b.length() == 0 {
        b = nat_one
    }
    let mutable stk = get_stack()
    defer stk.free()
    (f, exact) = quot_to_float64(stk, x.a.abs_field, b)
    if x.a.neg_field {
        f = -f
    }
    return (f, exact)
}

// Rat.set_frac sets z to a/b and returns z.
// If b == 0, SetFrac panics.
export function (mutable z: &Rat).set_frac(a: &Int, b: &Int) -> &Rat {
    z.a.neg_field = a.neg_field != b.neg_field
    let mutable babs = b.abs_field
    if babs.length() == 0 {
        panic("division by zero")
    }
    if &z.a == b or alias(z.a.abs_field, babs) {
        babs = (nil as Nat).set(babs)
    }
    z.a.abs_field = z.a.abs_field.set(a.abs_field)
    z.b.abs_field = z.b.abs_field.set(babs)
    return z.norm()
}

// Rat.set_frac64 sets z to a/b and returns z.
// If b == 0, SetFrac64 panics.
export function (mutable z: &Rat).set_frac64(a: int64, mutable b: int64) -> &Rat {
    if b == 0 {
        panic("division by zero")
    }
    z.a.set_int64(a)
    if b < 0 {
        b = -b
        z.a.neg_field = not z.a.neg_field
    }
    z.b.abs_field = z.b.abs_field.set_uint64(b as uint64)
    return z.norm()
}

// Rat.set_int sets z to x (by making a copy of x) and returns z.
export function (mutable z: &Rat).set_int(x: &Int) -> &Rat {
    z.a.set(x)
    z.b.abs_field = z.b.abs_field.set_word(1)
    return z
}

// Rat.set_int64 sets z to x and returns z.
export function (mutable z: &Rat).set_int64(x: int64) -> &Rat {
    z.a.set_int64(x)
    z.b.abs_field = z.b.abs_field.set_word(1)
    return z
}

// Rat.set_uint64 sets z to x and returns z.
export function (mutable z: &Rat).set_uint64(x: uint64) -> &Rat {
    z.a.set_uint64(x)
    z.b.abs_field = z.b.abs_field.set_word(1)
    return z
}

// Rat.set sets z to x (by making a copy of x) and returns z.
export function (mutable z: &Rat).set(mutable x: &Rat) -> &Rat {
    if z != x {
        z.a.set(&x.a)
        z.b.set(&x.b)
    }
    if z.b.abs_field.length() == 0 {
        z.b.abs_field = z.b.abs_field.set_word(1)
    }
    return z
}

// Rat.abs sets z to |x| (the absolute value of x) and returns z.
export function (mutable z: &Rat).abs(x: &Rat) -> &Rat {
    z.set(x)
    z.a.neg_field = false
    return z
}

// Rat.neg sets z to -x and returns z.
export function (mutable z: &Rat).neg(x: &Rat) -> &Rat {
    z.set(x)
    z.a.neg_field = z.a.abs_field.length() > 0 and not z.a.neg_field
    return z
}

// Rat.inv sets z to 1/x and returns z.
// If x == 0, Inv panics.
export function (mutable z: &Rat).inv(x: &Rat) -> &Rat {
    if x.a.abs_field.length() == 0 {
        panic("division by zero")
    }
    z.set(x)
    (z.a.abs_field, z.b.abs_field) = (z.b.abs_field, z.a.abs_field)
    return z
}

// Rat.sign returns:
// - -1 if x < 0;
// - 0 if x == 0;
// - +1 if x > 0.
export function (mutable x: &Rat).sign() -> integer {
    return x.a.sign()
}

// Rat.is_int reports whether the denominator of x is 1.
export function (x: &Rat).is_int() -> boolean {
    return x.b.abs_field.length() == 0 or x.b.abs_field.cmp(nat_one) == 0
}

// Rat.num returns the numerator of x; it may be <= 0.
// The result is a reference to x's numerator; it
// may change if a new value is assigned to x, and vice versa.
// The sign of the numerator corresponds to the sign of x.
export function (mutable x: &Rat).num() -> &Int {
    return &x.a
}

// Rat.denom returns the denominator of x; it is always > 0.
// The result is a reference to x's denominator, unless
// x is an uninitialized (zero value) `Rat`, in which case
// the result is a new `Int` of value 1. (To initialize x,
// any operation that sets x will do, including x.Set(x).)
// If the result is a reference to x's denominator it
// may change if a new value is assigned to x, and vice versa.
export function (mutable x: &Rat).denom() -> &Int {
    if x.b.abs_field.length() == 0 {
        return &Int { abs_field: [1] }
    }
    return &x.b
}

function (mutable z: &Rat).norm() -> &Rat {
    when {
        z.a.abs_field.length() == 0 => {
            z.a.neg_field = false
            {
                z.b.abs_field = z.b.abs_field.set_word(1)
            }
        }
        z.b.abs_field.length() == 0 => {
            z.b.abs_field = z.b.abs_field.set_word(1)
        }
        _ => {
            let mutable stk = get_stack()
            defer stk.free()
            let neg = z.a.neg_field
            z.a.neg_field = false
            z.b.neg_field = false
            {
                let mutable f = new_int(0).lehmer_gcd(nil, nil, &z.a, &z.b)
                if f.cmp(int_one) != 0 {
                    (z.a.abs_field, _) = z.a.abs_field.div(stk, nil, z.a.abs_field, f.abs_field)
                    (z.b.abs_field, _) = z.b.abs_field.div(stk, nil, z.b.abs_field, f.abs_field)
                }
            }
            z.a.neg_field = neg
        }
    }
    return z
}

//go:linkname mul_denom math/big.mulDenom
// mul_denom sets z to the denominator product x*y (by taking into
// account that 0 values for x or y must be interpreted as 1) and
// returns z.
function mul_denom(stk: &Stack, z: Nat, x: Nat, y: Nat) -> Nat {
    when {
        x.length() == 0 and y.length() == 0 => {
            return z.set_word(1)
        }
        x.length() == 0 => {
            return z.set(y)
        }
        y.length() == 0 => {
            return z.set(x)
        }
    }
    return z.mul(stk, x, y)
}

// Int.scale_denom sets z to the product x*f.
// If f == 0 (zero value of denominator), z is set to (a copy of) x.
function (mutable z: &Int).scale_denom(stk: &Stack, x: &Int, f: Nat) {
    if f.length() == 0 {
        z.set(x)
        return
    }
    z.abs_field = z.abs_field.mul(stk, x.abs_field, f)
    z.neg_field = x.neg_field
}

// Rat.cmp compares x and y and returns:
// - -1 if x < y;
// - 0 if x == y;
// - +1 if x > y.
export function (mutable x: &Rat).cmp(mutable y: &Rat) -> integer {
    let mutable a = Int {}
    let mutable b = Int {}
    let mutable stk = get_stack()
    defer stk.free()
    a.scale_denom(stk, &x.a, y.b.abs_field)
    b.scale_denom(stk, &y.a, x.b.abs_field)
    return a.cmp(&b)
}

// Rat.add sets z to the sum x+y and returns z.
export function (mutable z: &Rat).add(mutable x: &Rat, mutable y: &Rat) -> &Rat {
    let mutable stk = get_stack()
    defer stk.free()
    let mutable a1 = Int {}
    let mutable a2 = Int {}
    a1.scale_denom(stk, &x.a, y.b.abs_field)
    a2.scale_denom(stk, &y.a, x.b.abs_field)
    z.a.add(&a1, &a2)
    z.b.abs_field = mul_denom(stk, z.b.abs_field, x.b.abs_field, y.b.abs_field)
    return z.norm()
}

// Rat.sub sets z to the difference x-y and returns z.
export function (mutable z: &Rat).sub(mutable x: &Rat, mutable y: &Rat) -> &Rat {
    let mutable stk = get_stack()
    defer stk.free()
    let mutable a1 = Int {}
    let mutable a2 = Int {}
    a1.scale_denom(stk, &x.a, y.b.abs_field)
    a2.scale_denom(stk, &y.a, x.b.abs_field)
    z.a.sub(&a1, &a2)
    z.b.abs_field = mul_denom(stk, z.b.abs_field, x.b.abs_field, y.b.abs_field)
    return z.norm()
}

// Rat.mul sets z to the product x*y and returns z.
export function (mutable z: &Rat).mul(mutable x: &Rat, mutable y: &Rat) -> &Rat {
    let mutable stk = get_stack()
    defer stk.free()
    if x == y {
        z.a.neg_field = false
        z.a.abs_field = z.a.abs_field.sqr(stk, x.a.abs_field)
        if x.b.abs_field.length() == 0 {
            z.b.abs_field = z.b.abs_field.set_word(1)
        } else {
            z.b.abs_field = z.b.abs_field.sqr(stk, x.b.abs_field)
        }
        return z
    }
    z.a.mul_inner(stk, &x.a, &y.a)
    z.b.abs_field = mul_denom(stk, z.b.abs_field, x.b.abs_field, y.b.abs_field)
    return z.norm()
}

// Rat.quo sets z to the quotient x/y and returns z.
// If y == 0, Quo panics.
export function (mutable z: &Rat).quo(mutable x: &Rat, mutable y: &Rat) -> &Rat {
    let mutable stk = get_stack()
    defer stk.free()
    if y.a.abs_field.length() == 0 {
        panic("division by zero")
    }
    let mutable a = Int {}
    let mutable b = Int {}
    a.scale_denom(stk, &x.a, y.b.abs_field)
    b.scale_denom(stk, &y.a, x.b.abs_field)
    z.a.abs_field = a.abs_field
    z.b.abs_field = b.abs_field
    z.a.neg_field = a.neg_field != b.neg_field
    return z.norm()
}
