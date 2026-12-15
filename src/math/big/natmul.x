// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Multiplication.

// X 0.0.1 — src/math/big/natmul.x
module big

import unsafe as _

//x:linkname karatsuba_threshold math/big.karatsubaThreshold
// Operands that are shorter than karatsubaThreshold are multiplied using
// "grade school" multiplication; for longer operands the Karatsuba algorithm
// is used.
let karatsuba_threshold = 40

// Nat.mul_inner sets z = x*y, using stk for temporary storage.
// The caller may pass stk == nil to request that mul obtain and release one itself.
function (mutable z: Nat).mul_inner(mutable stk: &Stack, x: Nat, y: Nat) -> Nat {
    let m = x.length()
    let n = y.length()
    when {
        m < n => {
            return z.mul_inner(stk, y, x)
        }
        m == 0 or n == 0 => {
            return z[..<0]
        }
        n == 1 => {
            return z.mul_add_ww(x, y[0], 0)
        }
    }
    if alias(z, x) or alias(z, y) {
        z = nil
    }
    z = z.make(m + n)
    if n < karatsuba_threshold {
        basic_mul(z, x, y)
        return z.norm()
    }
    if stk == nil {
        stk = get_stack()
        defer stk.free()
    }
    karatsuba(stk, z[..<2 * n], x[..<n], y)
    if n < m {
        z[2 * n..].clear()
        defer stk.restore(stk.save())
        let mutable t = stk.nat(2 * n)
        {
            let mutable i = n
            while i < m {
                t = t.mul_inner(stk, x[i..<min(i + n, x.length())], y)
                add_to(z[i..], t)
                i += n
            }
        }
    }
    return z.norm()
}

//x:linkname basic_sqr_threshold math/big.basicSqrThreshold
// Operands that are shorter than basicSqrThreshold are squared using
// "grade school" multiplication; for operands longer than karatsubaSqrThreshold
// we use the Karatsuba algorithm optimized for x == y.
let basic_sqr_threshold = 12

//x:linkname karatsuba_sqr_threshold math/big.karatsubaSqrThreshold
let karatsuba_sqr_threshold = 80

// Nat.sqr sets z = x*x, using stk for temporary storage.
// The caller may pass stk == nil to request that sqr obtain and release one itself.
function (mutable z: Nat).sqr(mutable stk: &Stack, x: Nat) -> Nat {
    let n = x.length()
    when {
        n == 0 => {
            return z[..<0]
        }
        n == 1 => {
            let d = x[0]
            z = z.make(2)
            (z[1], z[0]) = mul_ww(d, d)
            return z.norm()
        }
    }
    if alias(z, x) {
        z = nil
    }
    z = z.make(2 * n)
    if n < basic_sqr_threshold and n < karatsuba_sqr_threshold {
        basic_mul(z, x, x)
        return z.norm()
    }
    if stk == nil {
        stk = get_stack()
        defer stk.free()
    }
    if n < karatsuba_sqr_threshold {
        basic_sqr(stk, z, x)
        return z.norm()
    }
    karatsuba_sqr(stk, z, x)
    return z.norm()
}

//x:linkname basic_sqr math/big.basicSqr
// basic_sqr sets z = x*x and is asymptotically faster than basicMul
// by about a factor of 2, but slower for small arguments due to overhead.
// Requirements: x.length() > 0, z.length() == 2*x.length()
// The (non-normalized) result is placed in z.
function basic_sqr(mutable stk: &Stack, mutable z: Nat, x: Nat) {
    let n = x.length()
    if n < basic_sqr_threshold {
        basic_mul(z, x, x)
        return
    }
    defer stk.restore(stk.save())
    let mutable t = stk.nat(2 * n)
    t.clear()
    (z[1], z[0]) = mul_ww(x[0], x[0])
    {
        let mutable i = 1
        while i < n {
            let d = x[i]
            (z[2 * i + 1], z[2 * i]) = mul_ww(d, d)
            t[2 * i] = add_mul_vvww(t[i..<2 * i], t[i..<2 * i], x[0..<i], d, 0)
            i += 1
        }
    }
    t[2 * n - 1] = lsh_vu(t[1..<2 * n - 1], t[1..<2 * n - 1], 1)
    add_vv(z, z, t)
}

// Nat.mul_add_ww returns z = x*y + r.
function (mutable z: Nat).mul_add_ww(x: Nat, y: Word, r: Word) -> Nat {
    let m = x.length()
    if m == 0 or y == 0 {
        return z.set_word(r)
    }
    z = z.make(m + 1)
    z[m] = mul_add_vww(z[0..<m], x, y, r)
    return z.norm()
}

//x:linkname basic_mul math/big.basicMul
// basic_mul multiplies x and y and leaves the result in z.
// The (non-normalized) result is placed in z[0 : x.length() + y.length()].
function basic_mul(mutable z: Nat, x: Nat, y: Nat) {
    z[0..<x.length() + y.length()].clear()
    for (i, d) in y {
        if d != 0 {
            z[x.length() + i] = add_mul_vvww(z[i..<i + x.length()], z[i..<i + x.length()], x, d, 0)
        }
    }
}

// karatsuba multiplies x and y,
// writing the (non-normalized) result to z.
// x and y must have the same length n,
// and z must have length twice that.
function karatsuba(mutable stk: &Stack, z: Nat, x: Nat, y: Nat) {
    let n = y.length()
    if x.length() != n or z.length() != 2 * n {
        panic("bad karatsuba length")
    }
    if n < karatsuba_threshold or n < 2 {
        basic_mul(z, x, y)
        return
    }
    let n2 = (n + 1) / 2
    let x0 = &Int { abs_field: x[..<n2].norm() }
    let x1 = &Int { abs_field: x[n2..].norm() }
    let y0 = &Int { abs_field: y[..<n2].norm() }
    let y1 = &Int { abs_field: y[n2..].norm() }
    let mutable z0 = &Int { abs_field: z[0..<2 * n2] }
    let mutable z2 = &Int { abs_field: z[2 * n2..] }
    defer stk.restore(stk.save())
    let mutable z1 = &Int { abs_field: stk.nat(2 * n2 + 1) }
    let mutable tx = &Int { abs_field: z[0..<n2] }
    let mutable ty = &Int { abs_field: z[n2..<2 * n2] }
    tx.sub(x0, x1)
    ty.sub(y1, y0)
    z1.mul_inner(stk, tx, ty)
    z.clear()
    z0.mul_inner(stk, x0, y0)
    z2.mul_inner(stk, x1, y1)
    z1.add(z1, z0)
    z1.add(z1, z2)
    add_to(z[n2..], z1.abs_field)
    // Debug mode: double-check answer and print trace on failure.
    const DEBUG = false
    if DEBUG {
        let zz = Nat::with_length(z.length())
        basic_mul(zz, x, y)
        if z.cmp(zz) != 0 {
            z0 = &Int {}
            z0.mul_inner(stk, x0, y0)
            tx = (&Int {}).sub(x1, x0)
            ty = (&Int {}).sub(y0, y1)
            z2 = &Int {}
            z2.mul_inner(stk, x1, y1)
            print("karatsuba wrong\n")
            trace("x ", &Int { abs_field: x })
            trace("y ", &Int { abs_field: y })
            trace("z ", &Int { abs_field: z })
            trace("zz", &Int { abs_field: zz })
            trace("x0", x0)
            trace("x1", x1)
            trace("y0", y0)
            trace("y1", y1)
            trace("tx", tx)
            trace("ty", ty)
            trace("z0", z0)
            trace("z1", z1)
            trace("z2", z2)
            panic("karatsuba")
        }
    }
}

//x:linkname karatsuba_sqr math/big.karatsubaSqr
// karatsuba_sqr squares x,
// writing the (non-normalized) result to z.
// z must have length 2*x.length().
// It is analogous to `karatsuba` but can run faster
// knowing both multiplicands are the same value.
function karatsuba_sqr(mutable stk: &Stack, z: Nat, x: Nat) {
    let n = x.length()
    if z.length() != 2 * n {
        panic("bad karatsubaSqr length")
    }
    if n < karatsuba_sqr_threshold or n < 2 {
        basic_sqr(stk, z, x)
        return
    }
    let n2 = (n + 1) / 2
    let x0 = &Int { abs_field: x[..<n2].norm() }
    let x1 = &Int { abs_field: x[n2..].norm() }
    let mutable z0 = &Int { abs_field: z[0..<2 * n2] }
    let mutable z2 = &Int { abs_field: z[2 * n2..] }
    defer stk.restore(stk.save())
    let mutable z1 = &Int { abs_field: stk.nat(2 * n2 + 1) }
    let mutable tx = &Int { abs_field: z[0..<n2] }
    tx.sub(x0, x1)
    z1.abs_field = z1.abs_field.sqr(stk, tx.abs_field)
    z1.neg_field = true
    z.clear()
    z0.abs_field = z0.abs_field.sqr(stk, x0.abs_field)
    z2.abs_field = z2.abs_field.sqr(stk, x1.abs_field)
    z1.add(z1, z0)
    z1.add(z1, z2)
    add_to(z[n2..], z1.abs_field)
    // Debug mode: double-check answer and print trace on failure.
    const DEBUG = false
    if DEBUG {
        let zz = Nat::with_length(z.length())
        basic_sqr(stk, zz, x)
        if z.cmp(zz) != 0 {
            tx = (&Int {}).sub(x0, x1)
            z0 = (&Int {}).mul(x0, x0)
            z2 = (&Int {}).mul(x1, x1)
            z1 = (&Int {}).mul(tx, tx)
            z1.neg(z1)
            z1.add(z1, z0)
            z1.add(z1, z2)
            print("karatsubaSqr wrong\n")
            trace("x ", &Int { abs_field: x })
            trace("z ", &Int { abs_field: z })
            trace("zz", &Int { abs_field: zz })
            trace("x0", x0)
            trace("x1", x1)
            trace("z0", z0)
            trace("z1", z1)
            trace("z2", z2)
            panic("karatsubaSqr")
        }
    }
}

// ifmt returns the debug formatting of the Int x: 0xHEX.
function ifmt(mutable x: &Int) -> string {
    let mutable neg = ""
    let mutable s = x.text(16)
    let mutable t = ""
    if s == "" {
        s = "0x0"
    }
    if s[0] == '-' {
        (neg, s) = ("-", s[1..])
    }
    // Add _ between words.
    const D = W / 4
    while s.length() > D {
        (s, t) = (s[..<s.length() - D], s[s.length() - D..] + "_" + t)
    }
    return neg + s + t
}

// trace prints a single debug value.
function trace(name: string, x: &Int) {
    print(name, "=", ifmt(x), "\n")
}
