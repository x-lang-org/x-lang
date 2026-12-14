// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/elliptic/params.go
module elliptic

import math.big

// CurveParams contains the parameters of an elliptic curve and also provides
// a generic, non-constant time implementation of `Curve`.
// The generic Curve implementation is deprecated, and using custom curves
// (those not returned by `p224`, `p256`, `p384`, and `p521`) is not guaranteed
// to provide any security property.
export struct CurveParams {
    export p: &big::Int,
    export n: &big::Int,
    export b: &big::Int,
    export gx: &big::Int,
    export gy: &big::Int,
    export bit_size: integer,
    export name: string,
}

export function (curve: &CurveParams).params() -> &CurveParams {
    return curve
}

// CurveParams.polynomial returns x³ - 3x + b.
function (curve: &CurveParams).polynomial(x: &big::Int) -> &big::Int {
    let mutable x3 = (&big::Int {}).mul(x, x)
    x3.mul(x3, x)
    let mutable three_x = (&big::Int {}).lsh(x, 1)
    three_x.add(three_x, x)
    x3.sub(x3, three_x)
    x3.add(x3, curve.b)
    x3.mod(x3, curve.p)
    return x3
}

// CurveParams.is_on_curve implements `Curve.is_on_curve`.
// Deprecated: the `CurveParams` methods are deprecated and are not guaranteed to
// provide any security property. For ECDH, use the [crypto/ecdh] package.
// For ECDSA, use the [crypto/ecdsa] package with a `Curve` value returned directly
// from `p224`, `p256`, `p384`, or `p521`.
export function (mutable curve: &CurveParams).is_on_curve(mutable x: &big::Int, mutable y: &big::Int) -> boolean {
    {
        let (specific, ok) = matches_specific_curve(curve)
        if ok {
            return specific.is_on_curve(x, y)
        }
    }
    if x.sign() < 0 or x.cmp(curve.p) >= 0 or y.sign() < 0 or y.cmp(curve.p) >= 0 {
        return false
    }
    let mutable y2 = (&big::Int {}).mul(y, y)
    y2.mod(y2, curve.p)
    return curve.polynomial(x).cmp(y2) == 0
}

// z_for_affine returns a Jacobian Z value for the affine point (x, y). If x and
// y are zero, it assumes that they represent the point at infinity because (0,
// 0) is not on the any of the curves handled here.
function z_for_affine(mutable x: &big::Int, mutable y: &big::Int) -> &big::Int {
    let mutable z = &big::Int {}
    if x.sign() != 0 or y.sign() != 0 {
        z.set_int64(1)
    }
    return z
}

// CurveParams.affine_from_jacobian reverses the Jacobian transform. See the comment at the
// top of the file. If the point is ∞ it returns 0, 0.
function (curve: &CurveParams).affine_from_jacobian(x: &big::Int, y: &big::Int, mutable z: &big::Int) -> (&big::Int, &big::Int) {
    let mutable x_out: &big::Int = nil
    let mutable y_out: &big::Int = nil
    if z.sign() == 0 {
        return (&big::Int {}, &big::Int {})
    }
    let zinv = (&big::Int {}).mod_inverse(z, curve.p)
    let mutable zinvsq = (&big::Int {}).mul(zinv, zinv)
    x_out = (&big::Int {}).mul(x, zinvsq)
    x_out.mod(x_out, curve.p)
    zinvsq.mul(zinvsq, zinv)
    y_out = (&big::Int {}).mul(y, zinvsq)
    y_out.mod(y_out, curve.p)
    return (x_out, y_out)
}

// CurveParams.add implements `Curve.add`.
// Deprecated: the `CurveParams` methods are deprecated and are not guaranteed to
// provide any security property. For ECDH, use the [crypto/ecdh] package.
// For ECDSA, use the [crypto/ecdsa] package with a `Curve` value returned directly
// from `p224`, `p256`, `p384`, or `p521`.
export function (mutable curve: &CurveParams).add(x1: &big::Int, y1: &big::Int, x2: &big::Int, y2: &big::Int) -> (&big::Int, &big::Int) {
    {
        let (specific, ok) = matches_specific_curve(curve)
        if ok {
            return specific.add(x1, y1, x2, y2)
        }
    }
    panic_if_not_on_curve(curve, x1, y1)
    panic_if_not_on_curve(curve, x2, y2)
    let z1 = z_for_affine(x1, y1)
    let z2 = z_for_affine(x2, y2)
    return curve.affine_from_jacobian(curve.add_jacobian(x1, y1, z1, x2, y2, z2))
}

// CurveParams.add_jacobian takes two points in Jacobian coordinates, (x1, y1, z1) and
// (x2, y2, z2) and returns their sum, also in Jacobian form.
function (mutable curve: &CurveParams).add_jacobian(x1: &big::Int, y1: &big::Int, mutable z1: &big::Int, x2: &big::Int, y2: &big::Int, mutable z2: &big::Int) -> (&big::Int, &big::Int, &big::Int) {
    let mutable x3 = &big::Int {}
    let mutable y3 = &big::Int {}
    let mutable z3 = &big::Int {}
    if z1.sign() == 0 {
        x3.set(x2)
        y3.set(y2)
        z3.set(z2)
        return (x3, y3, z3)
    }
    if z2.sign() == 0 {
        x3.set(x1)
        y3.set(y1)
        z3.set(z1)
        return (x3, y3, z3)
    }
    let mutable z1z1 = (&big::Int {}).mul(z1, z1)
    z1z1.mod(z1z1, curve.p)
    let mutable z2z2 = (&big::Int {}).mul(z2, z2)
    z2z2.mod(z2z2, curve.p)
    let mutable u1 = (&big::Int {}).mul(x1, z2z2)
    u1.mod(u1, curve.p)
    let mutable u2 = (&big::Int {}).mul(x2, z1z1)
    u2.mod(u2, curve.p)
    let mutable h = (&big::Int {}).sub(u2, u1)
    let x_equal = h.sign() == 0
    if h.sign() == -1 {
        h.add(h, curve.p)
    }
    let mutable i = (&big::Int {}).lsh(h, 1)
    i.mul(i, i)
    let j = (&big::Int {}).mul(h, i)
    let mutable s1 = (&big::Int {}).mul(y1, z2)
    s1.mul(s1, z2z2)
    s1.mod(s1, curve.p)
    let mutable s2 = (&big::Int {}).mul(y2, z1)
    s2.mul(s2, z1z1)
    s2.mod(s2, curve.p)
    let mutable r = (&big::Int {}).sub(s2, s1)
    if r.sign() == -1 {
        r.add(r, curve.p)
    }
    let y_equal = r.sign() == 0
    if x_equal and y_equal {
        return curve.double_jacobian(x1, y1, z1)
    }
    r.lsh(r, 1)
    let mutable v = (&big::Int {}).mul(u1, i)
    x3.set(r)
    x3.mul(x3, x3)
    x3.sub(x3, j)
    x3.sub(x3, v)
    x3.sub(x3, v)
    x3.mod(x3, curve.p)
    y3.set(r)
    v.sub(v, x3)
    y3.mul(y3, v)
    s1.mul(s1, j)
    s1.lsh(s1, 1)
    y3.sub(y3, s1)
    y3.mod(y3, curve.p)
    z3.add(z1, z2)
    z3.mul(z3, z3)
    z3.sub(z3, z1z1)
    z3.sub(z3, z2z2)
    z3.mul(z3, h)
    z3.mod(z3, curve.p)
    return (x3, y3, z3)
}

// CurveParams.double implements `Curve.double`.
// Deprecated: the `CurveParams` methods are deprecated and are not guaranteed to
// provide any security property. For ECDH, use the [crypto/ecdh] package.
// For ECDSA, use the [crypto/ecdsa] package with a `Curve` value returned directly
// from `p224`, `p256`, `p384`, or `p521`.
export function (mutable curve: &CurveParams).double(x1: &big::Int, y1: &big::Int) -> (&big::Int, &big::Int) {
    {
        let (specific, ok) = matches_specific_curve(curve)
        if ok {
            return specific.double(x1, y1)
        }
    }
    panic_if_not_on_curve(curve, x1, y1)
    let z1 = z_for_affine(x1, y1)
    return curve.affine_from_jacobian(curve.double_jacobian(x1, y1, z1))
}

// CurveParams.double_jacobian takes a point in Jacobian coordinates, (x, y, z), and
// returns its double, also in Jacobian form.
function (curve: &CurveParams).double_jacobian(x: &big::Int, y: &big::Int, z: &big::Int) -> (&big::Int, &big::Int, &big::Int) {
    let mutable delta = (&big::Int {}).mul(z, z)
    delta.mod(delta, curve.p)
    let mutable gamma = (&big::Int {}).mul(y, y)
    gamma.mod(gamma, curve.p)
    let mutable alpha = (&big::Int {}).sub(x, delta)
    if alpha.sign() == -1 {
        alpha.add(alpha, curve.p)
    }
    let mutable alpha2 = (&big::Int {}).add(x, delta)
    alpha.mul(alpha, alpha2)
    alpha2.set(alpha)
    alpha.lsh(alpha, 1)
    alpha.add(alpha, alpha2)
    let mutable beta = alpha2.mul(x, gamma)
    let mutable x3 = (&big::Int {}).mul(alpha, alpha)
    let mutable beta8 = (&big::Int {}).lsh(beta, 3)
    beta8.mod(beta8, curve.p)
    x3.sub(x3, beta8)
    if x3.sign() == -1 {
        x3.add(x3, curve.p)
    }
    x3.mod(x3, curve.p)
    let mutable z3 = (&big::Int {}).add(y, z)
    z3.mul(z3, z3)
    z3.sub(z3, gamma)
    if z3.sign() == -1 {
        z3.add(z3, curve.p)
    }
    z3.sub(z3, delta)
    if z3.sign() == -1 {
        z3.add(z3, curve.p)
    }
    z3.mod(z3, curve.p)
    beta.lsh(beta, 2)
    beta.sub(beta, x3)
    if beta.sign() == -1 {
        beta.add(beta, curve.p)
    }
    let mutable y3 = alpha.mul(alpha, beta)
    gamma.mul(gamma, gamma)
    gamma.lsh(gamma, 3)
    gamma.mod(gamma, curve.p)
    y3.sub(y3, gamma)
    if y3.sign() == -1 {
        y3.add(y3, curve.p)
    }
    y3.mod(y3, curve.p)
    return (x3, y3, z3)
}

// CurveParams.scalar_mult implements `Curve.scalar_mult`.
// Deprecated: the `CurveParams` methods are deprecated and are not guaranteed to
// provide any security property. For ECDH, use the [crypto/ecdh] package.
// For ECDSA, use the [crypto/ecdsa] package with a `Curve` value returned directly
// from `p224`, `p256`, `p384`, or `p521`.
export function (mutable curve: &CurveParams).scalar_mult(bx: &big::Int, by: &big::Int, k: [byte]) -> (&big::Int, &big::Int) {
    {
        let (specific, ok) = matches_specific_curve(curve)
        if ok {
            return specific.scalar_mult(bx, by, k)
        }
    }
    panic_if_not_on_curve(curve, bx, by)
    let bz = (&big::Int {}).set_int64(1)
    let mutable x = &big::Int {}
    let mutable y = &big::Int {}
    let mutable z = &big::Int {}
    for b in k {
        for _ in 0..<8 {
            (x, y, z) = curve.double_jacobian(x, y, z)
            if b & 0x80 == 0x80 {
                (x, y, z) = curve.add_jacobian(bx, by, bz, x, y, z)
            }
            b <<= 1
        }
    }
    return curve.affine_from_jacobian(x, y, z)
}

// CurveParams.scalar_base_mult implements `Curve.scalar_base_mult`.
// Deprecated: the `CurveParams` methods are deprecated and are not guaranteed to
// provide any security property. For ECDH, use the [crypto/ecdh] package.
// For ECDSA, use the [crypto/ecdsa] package with a `Curve` value returned directly
// from `p224`, `p256`, `p384`, or `p521`.
export function (mutable curve: &CurveParams).scalar_base_mult(k: [byte]) -> (&big::Int, &big::Int) {
    {
        let (specific, ok) = matches_specific_curve(curve)
        if ok {
            return specific.scalar_base_mult(k)
        }
    }
    return curve.scalar_mult(curve.gx, curve.gy, k)
}

function matches_specific_curve(params: &CurveParams) -> (Curve, boolean) {
    for c in [p224_inner, p256_inner, p384_inner, p521_inner] {
        if params == c.params() {
            return (c, true)
        }
    }
    return (nil, false)
}
