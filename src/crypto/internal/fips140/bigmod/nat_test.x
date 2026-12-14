// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/bigmod/nat_test.go
module bigmod

import bufio
import bytes
import crypto.rand as cryptorand
import encoding.hex
import fmt
import math.big
import math.bits
import math.rand
import os
import reflect
import slices
import strings
import testing
import testing.quick
import unsafe as _

// Nat.set_big assigns x = n, optionally resizing n to the appropriate size.
// The announced length of x is set based on the actual bit size of the input,
// ignoring leading zeroes.
function (mutable x: &Nat).set_big(mutable n: &big::Int) -> &Nat {
    let limbs = n.bits()
    x.reset(limbs.length())
    for i in 0..<limbs.length() {
        x.limbs[i] = limbs[i] as uint
    }
    return x
}

function (n: &Nat).as_big() -> &big::Int {
    let mutable bits = ([big::Word])::with_length(n.limbs.length())
    for i in 0..<n.limbs.length() {
        bits[i] = n.limbs[i] as big::Word
    }
    return (&big::Int {}).set_bits(bits)
}

export function (n: &Nat).string() -> string {
    let mutable limbs: [string] = nil
    for i in 0..<n.limbs.length() {
        limbs = limbs.appending(fmt::sprintf("%016X", n.limbs[n.limbs.length() - 1 - i]))
    }
    return "{" + strings::join(limbs, " ") + "}"
}

// Nat.generate generates an even nat. It's used by testing/quick to produce random
// *nat values for quick.Check invocations.
export function (&Nat).generate(mutable r: &rand::Rand, size: integer) -> reflect::Value {
    let mutable limbs = ([uint])::with_length(size)
    {
        let mutable i = 0
        while i < size {
            limbs[i] = (r.uint64() as uint) & ((1 << W) - 2)
            i += 1
        }
    }
    return reflect::value_of(&Nat { limbs: limbs })
}

//go:linkname test_mod_add_commutative_inner crypto/internal/fips140/bigmod.testModAddCommutative
function test_mod_add_commutative_inner(a: &Nat, b: &Nat) -> boolean {
    let m = max_modulus(a.limbs.length() as uint)
    let mutable a_plus_b = (&Nat {}).set(a)
    a_plus_b.add(b, m)
    let mutable b_plus_a = (&Nat {}).set(b)
    b_plus_a.add(a, m)
    return a_plus_b.equal(b_plus_a) == 1
}

//go:linkname test_mod_add_commutative crypto/internal/fips140/bigmod.TestModAddCommutative
export function test_mod_add_commutative(mutable t: &testing::T) {
    let err = quick::check(test_mod_add_commutative_inner, &quick::Config {})
    if err != nil {
        t.error(err)
    }
}

//go:linkname test_mod_sub_then_add_identity_inner crypto/internal/fips140/bigmod.testModSubThenAddIdentity
function test_mod_sub_then_add_identity_inner(mutable a: &Nat, b: &Nat) -> boolean {
    let m = max_modulus(a.limbs.length() as uint)
    let original = (&Nat {}).set(a)
    a.sub(b, m)
    a.add(b, m)
    return a.equal(original) == 1
}

//go:linkname test_mod_sub_then_add_identity crypto/internal/fips140/bigmod.TestModSubThenAddIdentity
export function test_mod_sub_then_add_identity(mutable t: &testing::T) {
    let err = quick::check(test_mod_sub_then_add_identity_inner, &quick::Config {})
    if err != nil {
        t.error(err)
    }
}

//go:linkname test_montgomery_roundtrip crypto/internal/fips140/bigmod.TestMontgomeryRoundtrip
export function test_montgomery_roundtrip(mutable t: &testing::T) {
    let err = quick::check(function(mutable a: &Nat) -> boolean {
        let mutable one = &Nat { limbs: ([uint])::with_length(a.limbs.length()) }
        one.limbs[0] = 1
        let mutable a_plus_one = (&big::Int {}).set_bytes(nat_bytes(a))
        a_plus_one.add(a_plus_one, big::new_int(1))
        let (m, _) = new_modulus(a_plus_one.bytes())
        let mutable monty = (&Nat {}).set(a)
        monty.montgomery_representation(m)
        let mutable a_again = (&Nat {}).set(monty)
        a_again.montgomery_mul(monty, one, m)
        if a.equal(a_again) != 1 {
            t.errorf("%v != %v", a, a_again)
            return false
        }
        return true
    }, &quick::Config {})
    if err != nil {
        t.error(err)
    }
}

//go:linkname test_shift_in crypto/internal/fips140/bigmod.TestShiftIn
export function test_shift_in(mutable t: &testing::T) {
    if bits::UINT_SIZE != 64 {
        t.skip("examples are only valid in 64 bit")
    }
    let examples: [struct { m: [byte], x: [byte], expected: [byte], y: uint64 }] = [struct { m: [byte], x: [byte], expected: [byte], y: uint64 } {
        m: [13],
        x: [0],
        y: 0xFFFF_FFFF_FFFF_FFFF,
        expected: [2],
    }, struct { m: [byte], x: [byte], expected: [byte], y: uint64 } {
        m: [13],
        x: [7],
        y: 0xFFFF_FFFF_FFFF_FFFF,
        expected: [10],
    }, struct { m: [byte], x: [byte], expected: [byte], y: uint64 } {
        m: [0x06, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0d],
        x: ([byte])::with_length(9),
        y: 0xFFFF_FFFF_FFFF_FFFF,
        expected: [0x00, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff],
    }, struct { m: [byte], x: [byte], expected: [byte], y: uint64 } {
        m: [0x06, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0d],
        x: [0x00, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff],
        y: 0,
        expected: [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x06],
    }]
    for (i, tt) in examples {
        let m = modulus_from_bytes(tt.m)
        let mutable got = nat_from_bytes(tt.x).expand_for(m).shift_in(tt.y as uint, m)
        {
            let exp = nat_from_bytes(tt.expected).expand_for(m)
            if got.equal(exp) != 1 {
                t.errorf("%d: got %v, expected %v", i, got, exp)
            }
        }
    }
}

//go:linkname test_modulus_and_nat_sizes crypto/internal/fips140/bigmod.TestModulusAndNatSizes
export function test_modulus_and_nat_sizes(t: &testing::T) {
    let m = modulus_from_bytes([0x3f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff])
    let xb: [byte] = [0x3f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe]
    nat_from_bytes(xb).expand_for(m)
    new_nat().set_bytes(xb, m)
}

//go:linkname test_set_bytes crypto/internal/fips140/bigmod.TestSetBytes
export function test_set_bytes(mutable t: &testing::T) {
    let tests: [struct { m: [byte], b: [byte], fail: boolean }] = [
        struct { m: [byte], b: [byte], fail: boolean } { m: [0xff, 0xff], b: [0x00, 0x01] },
        struct { m: [byte], b: [byte], fail: boolean } { m: [0xff, 0xff], b: [0xff, 0xff], fail: true },
        struct { m: [byte], b: [byte], fail: boolean } { m: [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], b: [0x00, 0x01] },
        struct { m: [byte], b: [byte], fail: boolean } { m: [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], b: [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe] },
        struct { m: [byte], b: [byte], fail: boolean } { m: [0xff, 0xff], b: [0xff, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], fail: true },
        struct { m: [byte], b: [byte], fail: boolean } { m: [0xff, 0xff], b: [0xff, 0xff, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], fail: true },
        struct { m: [byte], b: [byte], fail: boolean } { m: [0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], b: [0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe] },
        struct { m: [byte], b: [byte], fail: boolean } { m: [0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], b: [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe], fail: true },
        struct { m: [byte], b: [byte], fail: boolean } { m: [0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], b: [0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], fail: true },
        struct { m: [byte], b: [byte], fail: boolean } { m: [0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], b: [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe], fail: true },
        struct { m: [byte], b: [byte], fail: boolean } { m: [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfd], b: [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], fail: true }
    ]
    for (i, tt) in tests {
        let m = modulus_from_bytes(tt.m)
        let (mutable got, err) = new_nat().set_bytes(tt.b, m)
        if err != nil {
            if not tt.fail {
                t.errorf("%d: unexpected error: %v", i, err)
            }
            continue
        }
        if tt.fail {
            t.errorf("%d: unexpected success", i)
            continue
        }
        {
            let expected = nat_from_bytes(tt.b).expand_for(m)
            if got.equal(expected) != YES {
                t.errorf("%d: got %v, expected %v", i, got, expected)
            }
        }
    }
    let f = function(x_bytes: [byte]) -> boolean {
        let m = max_modulus((x_bytes.length() * 8 / W + 1) as uint)
        let (mutable got, err) = new_nat().set_bytes(x_bytes, m)
        if err != nil {
            return false
        }
        return got.equal(nat_from_bytes(x_bytes).expand_for(m)) == YES
    }
    let err = quick::check(f, &quick::Config {})
    if err != nil {
        t.error(err)
    }
}

//go:linkname test_expand crypto/internal/fips140/bigmod.TestExpand
export function test_expand(mutable t: &testing::T) {
    let sliced: [uint] = [1, 2, 3, 4]
    let examples: [struct { in: [uint], n: integer, out: [uint] }] = [struct { in: [uint], n: integer, out: [uint] } { in: [1, 2], n: 4, out: [1, 2, 0, 0] }, struct { in: [uint], n: integer, out: [uint] } { in: sliced[..<2], n: 4, out: [1, 2, 0, 0] }, struct { in: [uint], n: integer, out: [uint] } { in: [1, 2], n: 2, out: [1, 2] }]
    for (i, tt) in examples {
        let mutable got = (&Nat { limbs: tt.in }).expand(tt.n)
        if got.limbs.length() != tt.out.length() or got.equal(&Nat { limbs: tt.out }) != 1 {
            t.errorf("%d: got %v, expected %v", i, got, tt.out)
        }
    }
}

//go:linkname test_mod crypto/internal/fips140/bigmod.TestMod
export function test_mod(mutable t: &testing::T) {
    let m = modulus_from_bytes([0x06, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0d])
    let x = nat_from_bytes([0x40, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01])
    let mutable out = &Nat {}
    out.mod(x, m)
    let expected = nat_from_bytes([0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x09])
    if out.equal(expected) != 1 {
        t.errorf("%+v != %+v", out, expected)
    }
}

//go:linkname test_mod_sub crypto/internal/fips140/bigmod.TestModSub
export function test_mod_sub(mutable t: &testing::T) {
    let m = modulus_from_bytes([13])
    let mutable x = &Nat { limbs: [6] }
    let y = &Nat { limbs: [7] }
    x.sub(y, m)
    let mutable expected = &Nat { limbs: [12] }
    if x.equal(expected) != 1 {
        t.errorf("%+v != %+v", x, expected)
    }
    x.sub(y, m)
    expected = &Nat { limbs: [5] }
    if x.equal(expected) != 1 {
        t.errorf("%+v != %+v", x, expected)
    }
}

//go:linkname test_mod_add crypto/internal/fips140/bigmod.TestModAdd
export function test_mod_add(mutable t: &testing::T) {
    let m = modulus_from_bytes([13])
    let mutable x = &Nat { limbs: [6] }
    let y = &Nat { limbs: [7] }
    x.add(y, m)
    let mutable expected = &Nat { limbs: [0] }
    if x.equal(expected) != 1 {
        t.errorf("%+v != %+v", x, expected)
    }
    x.add(y, m)
    expected = &Nat { limbs: [7] }
    if x.equal(expected) != 1 {
        t.errorf("%+v != %+v", x, expected)
    }
}

//go:linkname test_exp crypto/internal/fips140/bigmod.TestExp
export function test_exp(mutable t: &testing::T) {
    let m = modulus_from_bytes([13])
    let x = &Nat { limbs: [3] }
    let mutable out = &Nat { limbs: [0] }
    out.exp(x, [12], m)
    let expected = &Nat { limbs: [1] }
    if out.equal(expected) != 1 {
        t.errorf("%+v != %+v", out, expected)
    }
}

//go:linkname test_exp_short crypto/internal/fips140/bigmod.TestExpShort
export function test_exp_short(mutable t: &testing::T) {
    let m = modulus_from_bytes([13])
    let x = &Nat { limbs: [3] }
    let mutable out = &Nat { limbs: [0] }
    out.exp_short_var_time(x, 12, m)
    let expected = &Nat { limbs: [1] }
    if out.equal(expected) != 1 {
        t.errorf("%+v != %+v", out, expected)
    }
}

//go:linkname test_mul_reductions crypto/internal/fips140/bigmod.TestMulReductions
// test_mul_reductions tests that Mul reduces results equal or slightly greater
// than the modulus. Some Montgomery algorithms don't and need extra care to
// return correct results. See https://go.dev/issue/13907.
export function test_mul_reductions(mutable t: &testing::T) {
    let (a, _) = (&big::Int {}).set_string("773608962677651230850240281261679752031633236267106044359907", 10)
    let (mutable b, _) = (&big::Int {}).set_string("180692823610368451951102211649591374573781973061758082626801", 10)
    let mutable n = (&big::Int {}).mul(a, b)
    let (mutable n_1, _) = new_modulus(n.bytes())
    let mutable a_1 = new_nat().set_big(a).expand_for(n_1)
    let b_1 = new_nat().set_big(b).expand_for(n_1)
    if a_1.mul(b_1, n_1).is_zero() != 1 {
        t.error("a * b mod (a * b) != 0")
    }
    let i = (&big::Int {}).mod_inverse(a, b)
    (n_1, _) = new_modulus(b.bytes())
    a_1 = new_nat().set_big(a).expand_for(n_1)
    let i_1 = new_nat().set_big(i).expand_for(n_1)
    let one = new_nat().set_big(big::new_int(1)).expand_for(n_1)
    if a_1.mul(i_1, n_1).equal(one) != 1 {
        t.error("a * inv(a) mod b != 1")
    }
}

//go:linkname test_mul crypto/internal/fips140/bigmod.TestMul
export function test_mul(mutable t: &testing::T) {
    t.run("small", function(t: &testing::T) {
        test_mul_inner(t, 760 / 8)
    })
    t.run("1024", function(t: &testing::T) {
        test_mul_inner(t, 1024 / 8)
    })
    t.run("1536", function(t: &testing::T) {
        test_mul_inner(t, 1536 / 8)
    })
    t.run("2048", function(t: &testing::T) {
        test_mul_inner(t, 2048 / 8)
    })
}

//go:linkname test_mul_inner crypto/internal/fips140/bigmod.testMul
function test_mul_inner(mutable t: &testing::T, n: integer) {
    let mutable a = ([byte])::with_length(n)
    let mutable b = ([byte])::with_length(n)
    let mutable m = ([byte])::with_length(n)
    cryptorand::read(a)
    cryptorand::read(b)
    cryptorand::read(m)
    if bytes::compare(a, m) > 0 {
        (a, m) = (m, a)
    }
    if bytes::compare(b, m) > 0 {
        (b, m) = (m, b)
    }
    let (m_1, mutable err) = new_modulus(m)
    if err != nil {
        t.fatal(err)
    }
    let mutable a_1: &Nat = nil
    (a, err) = new_nat().set_bytes(a, m_1)
    if err != nil {
        t.fatal(err)
    }
    let mutable b_1: &Nat = nil
    (b, err) = new_nat().set_bytes(b, m_1)
    if err != nil {
        t.fatal(err)
    }
    a_1.mul(b_1, m_1)
    let a_bytes = a_1.bytes(m_1)
    let m_big = (&big::Int {}).set_bytes(m)
    let a_big = (&big::Int {}).set_bytes(a)
    let b_big = (&big::Int {}).set_bytes(b)
    let mutable n_big = (&big::Int {}).mul(a_big, b_big)
    n_big.mod(n_big, m_big)
    let n_big_bytes = ([byte])::with_length(a_bytes.length())
    n_big.fill_bytes(n_big_bytes)
    if not bytes::equal(a_bytes, n_big_bytes) {
        t.errorf("got %x, want %x", a_bytes, n_big_bytes)
    }
}

//go:linkname test_is crypto/internal/fips140/bigmod.TestIs
export function test_is(mutable t: &testing::T) {
    let check_yes = function(c: Choice, err: string) {
        t.helper()
        if c != YES {
            t.error(err)
        }
    }
    let check_not = function(c: Choice, err: string) {
        t.helper()
        if c != NO {
            t.error(err)
        }
    }
    let m_four = modulus_from_bytes([4])
    let (mutable n, mutable err) = new_nat().set_bytes([3], m_four)
    if err != nil {
        t.fatal(err)
    }
    check_yes(n.is_minus_one(m_four), "3 is not -1 mod 4")
    check_not(n.is_zero(), "3 is zero")
    check_not(n.is_one(), "3 is one")
    check_yes(n.is_odd(), "3 is not odd")
    n.sub_one(m_four)
    check_not(n.is_minus_one(m_four), "2 is -1 mod 4")
    check_not(n.is_zero(), "2 is zero")
    check_not(n.is_one(), "2 is one")
    check_not(n.is_odd(), "2 is odd")
    n.sub_one(m_four)
    check_not(n.is_minus_one(m_four), "1 is -1 mod 4")
    check_not(n.is_zero(), "1 is zero")
    check_yes(n.is_one(), "1 is not one")
    check_yes(n.is_odd(), "1 is not odd")
    n.sub_one(m_four)
    check_not(n.is_minus_one(m_four), "0 is -1 mod 4")
    check_yes(n.is_zero(), "0 is not zero")
    check_not(n.is_one(), "0 is one")
    check_not(n.is_odd(), "0 is odd")
    n.sub_one(m_four)
    check_yes(n.is_minus_one(m_four), "-1 is not -1 mod 4")
    check_not(n.is_zero(), "-1 is zero")
    check_not(n.is_one(), "-1 is one")
    check_yes(n.is_odd(), "-1 mod 4 is not odd")
    let m_two_limbs = max_modulus(2)
    (n, err) = new_nat().set_bytes([0x01], m_two_limbs)
    if err != nil {
        t.fatal(err)
    }
    if n.is_one() != 1 {
        t.errorf("1 is not one")
    }
}

//go:linkname test_trailing_zero_bits crypto/internal/fips140/bigmod.TestTrailingZeroBits
export function test_trailing_zero_bits(mutable t: &testing::T) {
    let mutable nb = (&big::Int {}).set_bytes([0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x7e])
    nb.lsh(nb, 128)
    let mutable expected = 129
    while expected >= 0 {
        let mutable n = new_nat().set_big(nb)
        if n.trailing_zero_bits_var_time() != expected as uint {
            t.errorf("%d != %d", n.trailing_zero_bits_var_time(), expected)
        }
        nb.rsh(nb, 1)
        expected -= 1
    }
}

//go:linkname test_right_shift crypto/internal/fips140/bigmod.TestRightShift
export function test_right_shift(mutable t: &testing::T) {
    let (nb, err) = cryptorand::int_val(cryptorand::reader, (&big::Int {}).lsh(big::new_int(1), 1024))
    if err != nil {
        t.fatal(err)
    }
    for shift in [1, 32, 64, 128, 1024 - 128, 1024 - 64, 1024 - 32, 1024 - 1] {
        let test_shift = function(mutable t: &testing::T, shift: uint) {
            let mutable n = new_nat().set_big(nb)
            let old_len = n.limbs.length()
            n.shift_right_var_time(shift)
            if n.limbs.length() != old_len {
                t.errorf("len(n.limbs) = %d, want %d", n.limbs.length(), old_len)
            }
            let exp = (&big::Int {}).rsh(nb, shift)
            if n.as_big().cmp(exp) != 0 {
                t.errorf("%v != %v", n.as_big(), exp)
            }
        }
        t.run(fmt::sprint(shift - 1), function(t: &testing::T) {
            test_shift(t, shift - 1)
        })
        t.run(fmt::sprint(shift), function(t: &testing::T) {
            test_shift(t, shift)
        })
        t.run(fmt::sprint(shift + 1), function(t: &testing::T) {
            test_shift(t, shift + 1)
        })
    }
}

//go:linkname nat_bytes crypto/internal/fips140/bigmod.natBytes
function nat_bytes(mutable n: &Nat) -> [byte] {
    return n.bytes(max_modulus(n.limbs.length() as uint))
}

//go:linkname nat_from_bytes crypto/internal/fips140/bigmod.natFromBytes
function nat_from_bytes(b: [byte]) -> &Nat {
    let bb = (&big::Int {}).set_bytes(b)
    return new_nat().set_big(bb)
}

//go:linkname modulus_from_bytes crypto/internal/fips140/bigmod.modulusFromBytes
function modulus_from_bytes(b: [byte]) -> &Modulus {
    let mutable bb = (&big::Int {}).set_bytes(b)
    let (m, _) = new_modulus(bb.bytes())
    return m
}

//go:linkname max_modulus crypto/internal/fips140/bigmod.maxModulus
// max_modulus returns the biggest modulus that can fit in n limbs.
function max_modulus(n: uint) -> &Modulus {
    let mutable b = big::new_int(1)
    b.lsh(b, n * W)
    b.sub(b, big::new_int(1))
    let (m, _) = new_modulus(b.bytes())
    return m
}

//go:linkname make_benchmark_modulus crypto/internal/fips140/bigmod.makeBenchmarkModulus
function make_benchmark_modulus() -> &Modulus {
    return max_modulus(32)
}

//go:linkname make_benchmark_value crypto/internal/fips140/bigmod.makeBenchmarkValue
function make_benchmark_value() -> &Nat {
    let mutable x = ([uint])::with_length(32)
    {
        let mutable i = 0
        while i < 32 {
            x[i] -= 1
            i += 1
        }
    }
    return &Nat { limbs: x }
}

//go:linkname make_benchmark_exponent crypto/internal/fips140/bigmod.makeBenchmarkExponent
function make_benchmark_exponent() -> [byte] {
    let mutable e = ([byte])::with_length(256)
    {
        let mutable i = 0
        while i < 32 {
            e[i] = 0xFF
            i += 1
        }
    }
    return e
}

//go:linkname benchmark_mod_add crypto/internal/fips140/bigmod.BenchmarkModAdd
export function benchmark_mod_add(mutable b: &testing::B) {
    let mutable x = make_benchmark_value()
    let y = make_benchmark_value()
    let m = make_benchmark_modulus()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            x.add(y, m)
            i += 1
        }
    }
}

//go:linkname benchmark_mod_sub crypto/internal/fips140/bigmod.BenchmarkModSub
export function benchmark_mod_sub(mutable b: &testing::B) {
    let mutable x = make_benchmark_value()
    let y = make_benchmark_value()
    let m = make_benchmark_modulus()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            x.sub(y, m)
            i += 1
        }
    }
}

//go:linkname benchmark_montgomery_repr crypto/internal/fips140/bigmod.BenchmarkMontgomeryRepr
export function benchmark_montgomery_repr(mutable b: &testing::B) {
    let mutable x = make_benchmark_value()
    let m = make_benchmark_modulus()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            x.montgomery_representation(m)
            i += 1
        }
    }
}

//go:linkname benchmark_montgomery_mul crypto/internal/fips140/bigmod.BenchmarkMontgomeryMul
export function benchmark_montgomery_mul(mutable b: &testing::B) {
    let x = make_benchmark_value()
    let y = make_benchmark_value()
    let mutable out = make_benchmark_value()
    let m = make_benchmark_modulus()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            out.montgomery_mul(x, y, m)
            i += 1
        }
    }
}

//go:linkname benchmark_mod_mul crypto/internal/fips140/bigmod.BenchmarkModMul
export function benchmark_mod_mul(mutable b: &testing::B) {
    let mutable x = make_benchmark_value()
    let y = make_benchmark_value()
    let m = make_benchmark_modulus()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            x.mul(y, m)
            i += 1
        }
    }
}

//go:linkname benchmark_exp_big crypto/internal/fips140/bigmod.BenchmarkExpBig
export function benchmark_exp_big(mutable b: &testing::B) {
    let mutable out = &big::Int {}
    let exponent_bytes = make_benchmark_exponent()
    let x = (&big::Int {}).set_bytes(exponent_bytes)
    let e = (&big::Int {}).set_bytes(exponent_bytes)
    let mutable n = (&big::Int {}).set_bytes(exponent_bytes)
    let one = (&big::Int {}).set_uint64(1)
    n.add(n, one)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            out.exp(x, e, n)
            i += 1
        }
    }
}

//go:linkname benchmark_exp crypto/internal/fips140/bigmod.BenchmarkExp
export function benchmark_exp(mutable b: &testing::B) {
    let x = make_benchmark_value()
    let e = make_benchmark_exponent()
    let mutable out = make_benchmark_value()
    let m = make_benchmark_modulus()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            out.exp(x, e, m)
            i += 1
        }
    }
}

//go:linkname test_new_modulus crypto/internal/fips140/bigmod.TestNewModulus
export function test_new_modulus(mutable t: &testing::T) {
    let expected = "modulus must be > 1"
    let (_, mutable err) = new_modulus([])
    if err == nil or err.error() != expected {
        t.errorf("NewModulus(0) got %q, want %q", err, expected)
    }
    (_, err) = new_modulus([0])
    if err == nil or err.error() != expected {
        t.errorf("NewModulus(0) got %q, want %q", err, expected)
    }
    (_, err) = new_modulus([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    if err == nil or err.error() != expected {
        t.errorf("NewModulus(0) got %q, want %q", err, expected)
    }
    (_, err) = new_modulus([1])
    if err == nil or err.error() != expected {
        t.errorf("NewModulus(1) got %q, want %q", err, expected)
    }
    (_, err) = new_modulus([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
    if err == nil or err.error() != expected {
        t.errorf("NewModulus(1) got %q, want %q", err, expected)
    }
}

//go:linkname make_test_value crypto/internal/fips140/bigmod.makeTestValue
function make_test_value(nbits: integer) -> [uint] {
    let n = nbits / W
    let mutable x = ([uint])::with_length(n)
    for i in 0..<n {
        x[i] -= 1
    }
    return x
}

//go:linkname test_add_mul_vvw_sized crypto/internal/fips140/bigmod.TestAddMulVVWSized
export function test_add_mul_vvw_sized(mutable t: &testing::T) {
    let tests: [struct { n: integer, f: (&uint, &uint, uint) -> uint }] = [struct { n: integer, f: (&uint, &uint, uint) -> uint } { n: 1024, f: add_mul_vvw1024 }, struct { n: integer, f: (&uint, &uint, uint) -> uint } { n: 1536, f: add_mul_vvw1536 }, struct { n: integer, f: (&uint, &uint, uint) -> uint } { n: 2048, f: add_mul_vvw2048 }]
    for test in tests {
        t.run(fmt::sprint(test.n), function(mutable t: &testing::T) {
            let mutable x = make_test_value(test.n)
            let z = make_test_value(test.n)
            let mutable z2 = slices::clone(z)
            let mutable y: uint = 0
            y -= 1
            let c = add_mul_vvw(z, x, y)
            let c2 = test.f(&z2[0], &x[0], y)
            if not slices::equal(z, z2) or c != c2 {
                t.errorf("%016X, %016X != %016X, %016X", z, c, z2, c2)
            }
        })
    }
}

//go:linkname test_inverse crypto/internal/fips140/bigmod.TestInverse
export function test_inverse(mutable t: &testing::T) {
    let (f, err) = os::open("testdata/mod_inv_tests.txt")
    if err != nil {
        t.fatal(err)
    }
    let mutable mod_inv: string = ""
    let mutable a_1: string = ""
    let mutable m_1: string = ""
    let mutable line_num: integer = 0
    let mutable scanner = bufio::new_scanner(f)
    while scanner.scan() {
        line_num += 1
        let line = scanner.text()
        if line.length() == 0 or line[0] == '#' {
            continue
        }
        let (k, v, _) = strings::cut(line, " = ")
        when k is {
            "ModInv" => {
                mod_inv = v
            }
            "A" => {
                a_1 = v
            }
            "M" => {
                m_1 = v
                t.run(fmt::sprintf("line %d", line_num), function(mutable t: &testing::T) {
                    let (m, mutable err) = new_modulus(decode_hex(t, m_1))
                    if err != nil {
                        t.skip("modulus <= 1")
                    }
                    let mutable a: &Nat = nil
                    (a, err) = new_nat().set_bytes(decode_hex(t, a_1), m)
                    if err != nil {
                        t.fatal(err)
                    }
                    let (mutable got, ok) = new_nat().inverse_var_time(a, m)
                    if not ok {
                        t.fatal("not invertible")
                    }
                    let mutable exp: &Nat = nil
                    (exp, err) = new_nat().set_bytes(decode_hex(t, mod_inv), m)
                    if err != nil {
                        t.fatal(err)
                    }
                    if got.equal(exp) != 1 {
                        t.errorf("%v != %v", got, exp)
                    }
                })
            }
            _ => {
                t.fatalf("unknown key %q on line %d", k, line_num)
            }
        }
    }
    {
        let err = scanner.err()
        if err != nil {
            t.fatal(err)
        }
    }
}

//go:linkname decode_hex crypto/internal/fips140/bigmod.decodeHex
function decode_hex(mutable t: &testing::T, mutable s: string) -> [byte] {
    t.helper()
    if s.length() % 2 != 0 {
        s = "0" + s
    }
    let (b, err) = hex::decode_string(s)
    if err != nil {
        t.fatalf("failed to decode hex %q: %v", s, err)
    }
    return b
}
