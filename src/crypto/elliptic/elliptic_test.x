// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/elliptic/elliptic_test.go
module elliptic

import bytes
import crypto.rand
import encoding.hex
import math.big
import testing

// generic_params_for_curve returns the dereferenced CurveParams for
// the specified curve. This is used to avoid the logic for
// upgrading a curve to its specific implementation, forcing
// usage of the generic implementation.
function generic_params_for_curve(c: Curve) -> &CurveParams {
    let mutable d = *c.params()
    return &d
}

function test_all_curves(mutable t: &testing::T, f: (&testing::T, Curve) -> unit) {
    let mutable tests: [struct { name: string, curve: Curve }] = [
        struct { name: string, curve: Curve } { name: "P256", curve: p256() },
        struct { name: string, curve: Curve } { name: "P256/Params", curve: generic_params_for_curve(p256()) },
        struct { name: string, curve: Curve } { name: "P224", curve: p224() },
        struct { name: string, curve: Curve } { name: "P224/Params", curve: generic_params_for_curve(p224()) },
        struct { name: string, curve: Curve } { name: "P384", curve: p384() },
        struct { name: string, curve: Curve } { name: "P384/Params", curve: generic_params_for_curve(p384()) },
        struct { name: string, curve: Curve } { name: "P521", curve: p521() },
        struct { name: string, curve: Curve } { name: "P521/Params", curve: generic_params_for_curve(p521()) }
    ]
    if testing::short() {
        tests = tests[..<1]
    }
    for test in tests {
        let curve = test.curve
        t.run(test.name, function(mutable t: &testing::T) {
            t.parallel()
            f(t, curve)
        })
    }
}

export function test_on_curve(mutable t: &testing::T) {
    t.parallel()
    test_all_curves(t, function(mutable t: &testing::T, curve: Curve) {
        if not curve.is_on_curve(curve.params().gx, curve.params().gy) {
            t.common.error("basepoint is not on the curve")
        }
    })
}

export function test_off_curve(mutable t: &testing::T) {
    t.parallel()
    test_all_curves(t, function(mutable t: &testing::T, curve: Curve) {
        let mutable x = (&big::Int {}).set_int64(1)
        let mutable y = (&big::Int {}).set_int64(1)
        if curve.is_on_curve(x, y) {
            t.common.errorf("point off curve is claimed to be on the curve")
        }
        let byte_len = (curve.params().bit_size + 7) / 8
        let mutable b = ([byte])::with_length(1 + 2 * byte_len)
        b[0] = 4
        x.fill_bytes(b[1..<1 + byte_len])
        y.fill_bytes(b[1 + byte_len..<1 + 2 * byte_len])
        let (x1, y1) = unmarshal(curve, b)
        if x1 != nil or y1 != nil {
            t.common.errorf("unmarshaling a point not on the curve succeeded")
        }
    })
}

export function test_infinity(mutable t: &testing::T) {
    t.parallel()
    test_all_curves(t, test_infinity_inner)
}

function is_infinity(mutable x: &big::Int, mutable y: &big::Int) -> boolean {
    return x.sign() == 0 and y.sign() == 0
}

function test_infinity_inner(mutable t: &testing::T, curve: Curve) {
    let x0 = &big::Int {}
    let y0 = &big::Int {}
    let x_g = curve.params().gx
    let y_g = curve.params().gy
    if not is_infinity(curve.scalar_mult(x_g, y_g, curve.params().n.bytes())) {
        t.common.errorf("x^q != ∞")
    }
    if not is_infinity(curve.scalar_mult(x_g, y_g, [0])) {
        t.common.errorf("x^0 != ∞")
    }
    if not is_infinity(curve.scalar_mult(x0, y0, [1, 2, 3])) {
        t.common.errorf("∞^k != ∞")
    }
    if not is_infinity(curve.scalar_mult(x0, y0, [0])) {
        t.common.errorf("∞^0 != ∞")
    }
    if not is_infinity(curve.scalar_base_mult(curve.params().n.bytes())) {
        t.common.errorf("b^q != ∞")
    }
    if not is_infinity(curve.scalar_base_mult([0])) {
        t.common.errorf("b^0 != ∞")
    }
    if not is_infinity(curve.double(x0, y0)) {
        t.common.errorf("2∞ != ∞")
    }
    let mutable n_minus_one = (&big::Int {}).sub(curve.params().n, big::new_int(1))
    let (mutable x, mutable y) = curve.scalar_mult(x_g, y_g, n_minus_one.bytes())
    (x, y) = curve.add(x, y, x_g, y_g)
    if not is_infinity(x, y) {
        t.common.errorf("x^(q-1) + x != ∞")
    }
    (x, y) = curve.add(x_g, y_g, x0, y0)
    if x.cmp(x_g) != 0 or y.cmp(y_g) != 0 {
        t.common.errorf("x+∞ != x")
    }
    (x, y) = curve.add(x0, y0, x_g, y_g)
    if x.cmp(x_g) != 0 or y.cmp(y_g) != 0 {
        t.common.errorf("∞+x != x")
    }
    if curve.is_on_curve(x0, y0) {
        t.common.errorf("IsOnCurve(∞) == true")
    }
    {
        let (xx, yy) = unmarshal(curve, marshal(curve, x0, y0))
        if xx != nil or yy != nil {
            t.common.errorf("Unmarshal(Marshal(∞)) did not return an error")
        }
    }
    {
        let (xx, yy) = unmarshal(curve, [0x00])
        if xx != nil or yy != nil {
            t.common.errorf("Unmarshal(∞) did not return an error")
        }
    }
    let byte_len = (curve.params().bit_size + 7) / 8
    let mutable buf = ([byte])::with_length(byte_len * 2 + 1)
    buf[0] = 4
    {
        let (xx, yy) = unmarshal(curve, buf)
        if xx != nil or yy != nil {
            t.common.errorf("Unmarshal((0,0)) did not return an error")
        }
    }
}

export function test_marshal(mutable t: &testing::T) {
    t.parallel()
    test_all_curves(t, function(mutable t: &testing::T, curve: Curve) {
        let (_, x, y, err) = generate_key(curve, rand::reader)
        if err != nil {
            t.common.fatal(err)
        }
        let serialized = marshal(curve, x, y)
        let (mutable xx, mutable yy) = unmarshal(curve, serialized)
        if xx == nil {
            t.common.fatal("failed to unmarshal")
        }
        if xx.cmp(x) != 0 or yy.cmp(y) != 0 {
            t.common.fatal("unmarshal returned different values")
        }
    })
}

export function test_unmarshal_to_large_coordinates(mutable t: &testing::T) {
    t.parallel()
    test_all_curves(t, test_unmarshal_to_large_coordinates_inner)
}

function test_unmarshal_to_large_coordinates_inner(mutable t: &testing::T, curve: Curve) {
    let mutable p = curve.params().p
    let byte_len = (p.bit_len() + 7) / 8
    let mutable x = (&big::Int {}).add(p, big::new_int(5))
    let mutable y = curve.params().polynomial(x)
    y.mod_sqrt(y, p)
    let mutable invalid = ([byte])::with_length(byte_len * 2 + 1)
    invalid[0] = 4
    x.fill_bytes(invalid[1..<1 + byte_len])
    y.fill_bytes(invalid[1 + byte_len..])
    {
        let (x_1, y_1) = unmarshal(curve, invalid)
        if x_1 != nil or y_1 != nil {
            t.common.errorf("Unmarshal accepts invalid X coordinate")
        }
    }
    if curve == p256_inner {
        (x, _) = (&big::Int {}).set_string("31931927535157963707678568152204072984517581467226068221761862915403492091210", 10)
        (y, _) = (&big::Int {}).set_string("5208467867388784005506817585327037698770365050895731383201516607147", 10)
        y.add(y, p)
        if p.cmp(y) > 0 or y.bit_len() != 256 {
            t.common.fatal("y not within expected range")
        }
        x.fill_bytes(invalid[1..<1 + byte_len])
        y.fill_bytes(invalid[1 + byte_len..])
        {
            let (x_1, y_1) = unmarshal(curve, invalid)
            if x_1 != nil or y_1 != nil {
                t.common.errorf("Unmarshal accepts invalid Y coordinate")
            }
        }
    }
}

// test_invalid_coordinates tests big.Int values that are not valid field elements
// (negative or bigger than P). They are expected to return false from
// IsOnCurve, all other behavior is undefined.
export function test_invalid_coordinates(mutable t: &testing::T) {
    t.parallel()
    test_all_curves(t, test_invalid_coordinates_inner)
}

function test_invalid_coordinates_inner(mutable t: &testing::T, curve: Curve) {
    let check_is_on_curve_false = function(name: string, x: &big::Int, y: &big::Int) {
        if curve.is_on_curve(x, y) {
            t.common.errorf("IsOnCurve(%s) unexpectedly returned true", name)
        }
    }
    let p = curve.params().p
    let (_, x, y, _) = generate_key(curve, rand::reader)
    let mutable xx = &big::Int {}
    let mutable yy = &big::Int {}
    xx.neg(x)
    check_is_on_curve_false("-x, y", xx, y)
    yy.neg(y)
    check_is_on_curve_false("x, -y", x, yy)
    xx.sub(x, p)
    check_is_on_curve_false("x-P, y", xx, y)
    yy.sub(y, p)
    check_is_on_curve_false("x, y-P", x, yy)
    xx.add(x, p)
    check_is_on_curve_false("x+P, y", xx, y)
    yy.add(y, p)
    check_is_on_curve_false("x, y+P", x, yy)
    xx.add(x, (&big::Int {}).lsh(big::new_int(1), 535))
    check_is_on_curve_false("x+2⁵³⁵, y", xx, y)
    yy.add(y, (&big::Int {}).lsh(big::new_int(1), 535))
    check_is_on_curve_false("x, y+2⁵³⁵", x, yy)
    {
        let yy = (&big::Int {}).mod_sqrt(curve.params().b, p)
        if yy != nil {
            if not curve.is_on_curve(big::new_int(0), yy) {
                t.common.fatal("(0, mod_sqrt(B)) is not on the curve?")
            }
            check_is_on_curve_false("P, y", p, yy)
        }
    }
}

export function test_marshal_compressed(mutable t: &testing::T) {
    t.parallel()
    t.run("P-256/03", function(t: &testing::T) {
        let (data, _) = hex::decode_string("031e3987d9f9ea9d7dd7155a56a86b2009e1e0ab332f962d10d8beb6406ab1ad79")
        let (x, _) = (&big::Int {}).set_string("13671033352574878777044637384712060483119675368076128232297328793087057702265", 10)
        let (y, _) = (&big::Int {}).set_string("66200849279091436748794323380043701364391950689352563629885086590854940586447", 10)
        test_marshal_compressed_inner(t, p256(), x, y, data)
    })
    t.run("P-256/02", function(t: &testing::T) {
        let (data, _) = hex::decode_string("021e3987d9f9ea9d7dd7155a56a86b2009e1e0ab332f962d10d8beb6406ab1ad79")
        let (x, _) = (&big::Int {}).set_string("13671033352574878777044637384712060483119675368076128232297328793087057702265", 10)
        let (y, _) = (&big::Int {}).set_string("49591239931264812013903123569363872165694192725937750565648544718012157267504", 10)
        test_marshal_compressed_inner(t, p256(), x, y, data)
    })
    t.run("Invalid", function(mutable t: &testing::T) {
        let (data, _) = hex::decode_string("02fd4bf61763b46581fd9174d623516cf3c81edd40e29ffa2777fb6cb0ae3ce535")
        let (x_1, y_1) = unmarshal_compressed(p256(), data)
        if x_1 != nil or y_1 != nil {
            t.common.error("expected an error for invalid encoding")
        }
    })
    if testing::short() {
        t.common.skip("skipping other curves on short test")
    }
    test_all_curves(t, function(mutable t: &testing::T, curve: Curve) {
        let (_, x, y, err) = generate_key(curve, rand::reader)
        if err != nil {
            t.common.fatal(err)
        }
        test_marshal_compressed_inner(t, curve, x, y, nil)
    })
}

function test_marshal_compressed_inner(mutable t: &testing::T, curve: Curve, x: &big::Int, y: &big::Int, want: [byte]) {
    if not curve.is_on_curve(x, y) {
        t.common.fatal("invalid test point")
    }
    let got = marshal_compressed(curve, x, y)
    if want != nil and not bytes::equal(got, want) {
        t.common.errorf("got unexpected MarshalCompressed result: got %x, want %x", got, want)
    }
    let (mutable x_1, mutable y_1) = unmarshal_compressed(curve, got)
    if x_1 == nil or y_1 == nil {
        t.common.fatalf("UnmarshalCompressed failed unexpectedly")
    }
    if not curve.is_on_curve(x_1, y_1) {
        t.common.error("UnmarshalCompressed returned a point not on the curve")
    }
    if x_1.cmp(x) != 0 or y_1.cmp(y) != 0 {
        t.common.errorf("point did not round-trip correctly: got (%v, %v), want (%v, %v)", x_1, y_1, x, y)
    }
}

export function test_large_is_on_curve(mutable t: &testing::T) {
    t.parallel()
    test_all_curves(t, function(mutable t: &testing::T, curve: Curve) {
        let mutable large = big::new_int(1)
        large.lsh(large, 1000)
        if curve.is_on_curve(large, large) {
            t.common.errorf("(2^1000, 2^1000) is reported on the curve")
        }
    })
}

function benchmark_all_curves(mutable b: &testing::B, f: (&testing::B, Curve) -> unit) {
    let tests: [struct { name: string, curve: Curve }] = [struct { name: string, curve: Curve } { name: "P256", curve: p256() }, struct { name: string, curve: Curve } { name: "P224", curve: p224() }, struct { name: string, curve: Curve } { name: "P384", curve: p384() }, struct { name: string, curve: Curve } { name: "P521", curve: p521() }]
    for test in tests {
        let curve = test.curve
        b.run(test.name, function(b: &testing::B) {
            f(b, curve)
        })
    }
}

export function benchmark_scalar_base_mult(b: &testing::B) {
    benchmark_all_curves(b, function(mutable b: &testing::B, curve: Curve) {
        let (mutable priv, _, _, _) = generate_key(curve, rand::reader)
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                let (mutable x, _) = curve.scalar_base_mult(priv)
                priv[0] ^= x.bits()[0] as byte
                i += 1
            }
        }
    })
}

export function benchmark_scalar_mult(b: &testing::B) {
    benchmark_all_curves(b, function(mutable b: &testing::B, curve: Curve) {
        let (_, mutable x, mutable y, _) = generate_key(curve, rand::reader)
        let (priv, _, _, _) = generate_key(curve, rand::reader)
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                (x, y) = curve.scalar_mult(x, y, priv)
                i += 1
            }
        }
    })
}

export function benchmark_marshal_unmarshal(b: &testing::B) {
    benchmark_all_curves(b, function(mutable b: &testing::B, curve: Curve) {
        let (_, x, y, _) = generate_key(curve, rand::reader)
        b.run("Uncompressed", function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    let buf = marshal(curve, x, y)
                    let (mutable xx, mutable yy) = unmarshal(curve, buf)
                    if xx.cmp(x) != 0 or yy.cmp(y) != 0 {
                        b.common.error("Unmarshal output different from Marshal input")
                    }
                    i += 1
                }
            }
        })
        b.run("Compressed", function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    let buf = marshal_compressed(curve, x, y)
                    let (mutable xx, mutable yy) = unmarshal_compressed(curve, buf)
                    if xx.cmp(x) != 0 or yy.cmp(y) != 0 {
                        b.common.error("Unmarshal output different from Marshal input")
                    }
                    i += 1
                }
            }
        })
    })
}
