// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/edwards25519_test.go
module edwards25519

import crypto.internal.fips140.edwards25519.field
import encoding.hex
import reflect
import testing

export let mutable b = new_generator_point()

export let mutable i = new_identity_point()

function check_on_curve(mutable t: &testing::T, points: [&Point]...) {
    t.common.helper()
    for (i, p) in points {
        let mutable xx = field::Element {}
        let mutable yy = field::Element {}
        let mutable zz = field::Element {}
        let mutable zzzz = field::Element {}
        xx.square(&p.x)
        yy.square(&p.y)
        zz.square(&p.z)
        zzzz.square(&zz)
        let mutable lhs = field::Element {}
        let mutable rhs = field::Element {}
        lhs.subtract(&yy, &xx).multiply(&lhs, &zz)
        rhs.multiply(d, &xx).multiply(&rhs, &yy).add(&rhs, &zzzz)
        if lhs.equal(&rhs) != 1 {
            t.common.errorf("X, Y, and Z do not specify a point on the curve\nX = %v\nY = %v\nZ = %v", p.x, p.y, p.z)
        }
        lhs.multiply(&p.x, &p.y)
        rhs.multiply(&p.z, &p.t)
        if lhs.equal(&rhs) != 1 {
            t.common.errorf("point %d is not valid\nX = %v\nY = %v\nZ = %v", i, p.x, p.y, p.z)
        }
    }
}

export function test_generator(mutable t: &testing::T) {
    let x = "1ad5258f602d56c9b2a7259560c72c695cdcd6fd31e2a4c0fe536ecdd3366921"
    let y = "5866666666666666666666666666666666666666666666666666666666666666"
    {
        let got = hex::encode_to_string(b.x.bytes())
        if got != x {
            t.common.errorf("wrong B.x: got %s, expected %s", got, x)
        }
    }
    {
        let got = hex::encode_to_string(b.y.bytes())
        if got != y {
            t.common.errorf("wrong B.y: got %s, expected %s", got, y)
        }
    }
    if b.z.equal(fe_one) != 1 {
        t.common.errorf("wrong B.z: got %v, expected 1", b.z)
    }
    check_on_curve(t, b)
}

export function test_add_sub_neg_on_base_point(mutable t: &testing::T) {
    let mutable check_lhs = &Point {}
    let mutable check_rhs = &Point {}
    check_lhs.add(b, b)
    let tmp_p2 = (&ProjP2 {}).from_p3(b)
    let tmp_p1x_p1 = (&ProjP1xP1 {}).double(tmp_p2)
    check_rhs.from_p1x_p1(tmp_p1x_p1)
    if check_lhs.equal(check_rhs) != 1 {
        t.common.error("B + B != [2]B")
    }
    check_on_curve(t, check_lhs, check_rhs)
    check_lhs.subtract(b, b)
    let bneg = (&Point {}).negate(b)
    check_rhs.add(b, bneg)
    if check_lhs.equal(check_rhs) != 1 {
        t.common.error("B - B != B + (-B)")
    }
    if i.equal(check_lhs) != 1 {
        t.common.error("B - B != 0")
    }
    if i.equal(check_rhs) != 1 {
        t.common.error("B + (-B) != 0")
    }
    check_on_curve(t, check_lhs, check_rhs, bneg)
}

export function test_comparable(mutable t: &testing::T) {
    if reflect::type_of(Point {}).comparable() {
        t.common.error("Point is unexpectedly comparable")
    }
}

export function test_invalid_encodings(mutable t: &testing::T) {
    let invalid = "efffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f"
    let mutable p = new_generator_point()
    {
        let (out, err) = p.set_bytes(decode_hex(invalid))
        if err == nil {
            t.common.error("expected error for invalid point")
        } else if out != nil {
            t.common.error("SetBytes did not return nil on an invalid encoding")
        } else if p.equal(b) != 1 {
            t.common.error("the Point was modified while decoding an invalid encoding")
        }
    }
    check_on_curve(t, p)
}

export function test_non_canonical_points(mutable t: &testing::T) {
    struct Test {
        name: string,
        encoding: string,
        canonical: string,
    }
    let tests: [Test] = [
        Test { name: "y=1,sign-", encoding: "0100000000000000000000000000000000000000000000000000000000000080", canonical: "0100000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+1,sign-", encoding: "eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "0100000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p-1,sign-", encoding: "ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f" },
        Test { name: "y=p,sign+", encoding: "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "0000000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p,sign-", encoding: "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "0000000000000000000000000000000000000000000000000000000000000080" },
        Test { name: "y=p+1,sign+", encoding: "eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "0100000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+3,sign+", encoding: "f0ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "0300000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+3,sign-", encoding: "f0ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "0300000000000000000000000000000000000000000000000000000000000080" },
        Test { name: "y=p+4,sign+", encoding: "f1ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "0400000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+4,sign-", encoding: "f1ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "0400000000000000000000000000000000000000000000000000000000000080" },
        Test { name: "y=p+5,sign+", encoding: "f2ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "0500000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+5,sign-", encoding: "f2ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "0500000000000000000000000000000000000000000000000000000000000080" },
        Test { name: "y=p+6,sign+", encoding: "f3ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "0600000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+6,sign-", encoding: "f3ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "0600000000000000000000000000000000000000000000000000000000000080" },
        Test { name: "y=p+9,sign+", encoding: "f6ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "0900000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+9,sign-", encoding: "f6ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "0900000000000000000000000000000000000000000000000000000000000080" },
        Test { name: "y=p+10,sign+", encoding: "f7ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "0a00000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+10,sign-", encoding: "f7ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "0a00000000000000000000000000000000000000000000000000000000000080" },
        Test { name: "y=p+14,sign+", encoding: "fbffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "0e00000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+14,sign-", encoding: "fbffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "0e00000000000000000000000000000000000000000000000000000000000080" },
        Test { name: "y=p+15,sign+", encoding: "fcffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "0f00000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+15,sign-", encoding: "fcffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "0f00000000000000000000000000000000000000000000000000000000000080" },
        Test { name: "y=p+16,sign+", encoding: "fdffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "1000000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+16,sign-", encoding: "fdffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "1000000000000000000000000000000000000000000000000000000000000080" },
        Test { name: "y=p+18,sign+", encoding: "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", canonical: "1200000000000000000000000000000000000000000000000000000000000000" },
        Test { name: "y=p+18,sign-", encoding: "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", canonical: "1200000000000000000000000000000000000000000000000000000000000080" }
    ]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (mutable p1, mutable err) = (&Point {}).set_bytes(decode_hex(tt.encoding))
            if err != nil {
                t.common.fatalf("error decoding non-canonical point: %v", err)
            }
            let mutable p2: &Point = nil
            (p2, err) = (&Point {}).set_bytes(decode_hex(tt.canonical))
            if err != nil {
                t.common.fatalf("error decoding canonical point: %v", err)
            }
            if p1.equal(p2) != 1 {
                t.common.errorf("equivalent points are not equal: %v, %v", p1, p2)
            }
            {
                let encoding = hex::encode_to_string(p1.bytes())
                if encoding != tt.canonical {
                    t.common.errorf("re-encoding does not match canonical; got %q, expected %q", encoding, tt.canonical)
                }
            }
            check_on_curve(t, p1, p2)
        })
    }
}

function decode_hex(s: string) -> [byte] {
    let (b, err) = hex::decode_string(s)
    if err != nil {
        panic(err)
    }
    return b
}

export function benchmark_encoding_decoding(mutable b: &testing::B) {
    let mutable p = (&Point {}).set(dalek_scalar_basepoint)
    {
        let mutable i = 0
        while i < b.n {
            let buf = p.bytes()
            let (_, err) = p.set_bytes(buf)
            if err != nil {
                b.common.fatal(err)
            }
            i += 1
        }
    }
}
