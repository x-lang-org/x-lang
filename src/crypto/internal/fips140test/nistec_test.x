// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/crypto/internal/fips140test/nistec_test.x
module fipstest

import bytes
import crypto.elliptic
import crypto.internal.cryptotest
import crypto.internal.fips140.nistec
import fmt
import math.big
import math.rand
import testing

export function test_nistec_allocations(mutable t: &testing::T) {
    cryptotest::skip_test_allocations(t)
    t.run("P224", function(mutable t: &testing::T) {
        {
            let allocs = testing::allocs_per_run(100, function() {
                let mutable p = nistec::new_p224_point().set_generator()
                let scalar = ([byte])::with_length(28)
                rand::read(scalar)
                p.scalar_base_mult(scalar)
                p.scalar_mult(p, scalar)
                let mutable out = p.bytes()
                {
                    let (_, err) = nistec::new_p224_point().set_bytes(out)
                    if err != nil {
                        t.fatal(err)
                    }
                }
                out = p.bytes_compressed()
                {
                    let (_, err) = p.set_bytes(out)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            })
            if allocs > 0 {
                t.errorf("expected zero allocations, got %0.1f", allocs)
            }
        }
    })
    t.run("P256", function(mutable t: &testing::T) {
        {
            let allocs = testing::allocs_per_run(100, function() {
                let mutable p = nistec::new_p256_point().set_generator()
                let scalar = ([byte])::with_length(32)
                rand::read(scalar)
                p.scalar_base_mult(scalar)
                p.scalar_mult(p, scalar)
                let mutable out = p.bytes()
                {
                    let (_, err) = nistec::new_p256_point().set_bytes(out)
                    if err != nil {
                        t.fatal(err)
                    }
                }
                out = p.bytes_compressed()
                {
                    let (_, err) = p.set_bytes(out)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            })
            if allocs > 0 {
                t.errorf("expected zero allocations, got %0.1f", allocs)
            }
        }
    })
    t.run("P384", function(mutable t: &testing::T) {
        {
            let allocs = testing::allocs_per_run(100, function() {
                let mutable p = nistec::new_p384_point().set_generator()
                let scalar = ([byte])::with_length(48)
                rand::read(scalar)
                p.scalar_base_mult(scalar)
                p.scalar_mult(p, scalar)
                let mutable out = p.bytes()
                {
                    let (_, err) = nistec::new_p384_point().set_bytes(out)
                    if err != nil {
                        t.fatal(err)
                    }
                }
                out = p.bytes_compressed()
                {
                    let (_, err) = p.set_bytes(out)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            })
            if allocs > 0 {
                t.errorf("expected zero allocations, got %0.1f", allocs)
            }
        }
    })
    t.run("P521", function(mutable t: &testing::T) {
        {
            let allocs = testing::allocs_per_run(100, function() {
                let mutable p = nistec::new_p521_point().set_generator()
                let scalar = ([byte])::with_length(66)
                rand::read(scalar)
                p.scalar_base_mult(scalar)
                p.scalar_mult(p, scalar)
                let mutable out = p.bytes()
                {
                    let (_, err) = nistec::new_p521_point().set_bytes(out)
                    if err != nil {
                        t.fatal(err)
                    }
                }
                out = p.bytes_compressed()
                {
                    let (_, err) = p.set_bytes(out)
                    if err != nil {
                        t.fatal(err)
                    }
                }
            })
            if allocs > 0 {
                t.errorf("expected zero allocations, got %0.1f", allocs)
            }
        }
    })
}

interface NistPoint<T> {
    function bytes() -> [byte]
    function set_generator() -> T
    function set_bytes(_: [byte]) -> (T, Error)
    function add(_: T, _: T) -> T
    function double(_: T) -> T
    function scalar_mult(_: T, _: [byte]) -> (T, Error)
    function scalar_base_mult(_: [byte]) -> (T, Error)
}

export function test_equivalents(mutable t: &testing::T) {
    t.run("P224", function(t: &testing::T) {
        test_equivalents_inner(t, nistec::new_p224_point, elliptic::p224())
    })
    t.run("P256", function(t: &testing::T) {
        test_equivalents_inner(t, nistec::new_p256_point, elliptic::p256())
    })
    t.run("P384", function(t: &testing::T) {
        test_equivalents_inner(t, nistec::new_p384_point, elliptic::p384())
    })
    t.run("P521", function(t: &testing::T) {
        test_equivalents_inner(t, nistec::new_p521_point, elliptic::p521())
    })
}

function test_equivalents_inner<P: NistPoint<P>>(mutable t: &testing::T, new_point: () -> P, c: elliptic::Curve) {
    let p = new_point().set_generator()
    let element_size = (c.params().bit_size + 7) / 8
    let mutable two = ([byte])::with_length(element_size)
    two[two.length() - 1] = 2
    let n_plus_two = ([byte])::with_length(element_size)
    (&big::Int {}).add(c.params().n, big::new_int(2)).fill_bytes(n_plus_two)
    let p1 = new_point().double(p)
    let p2 = new_point().add(p, p)
    let (p3, mutable err) = new_point().scalar_mult(p, two)
    fatal_if_err(t, err)
    let (p4, _re_0_1) = new_point().scalar_base_mult(two)
    err = _re_0_1
    fatal_if_err(t, err)
    let (p5, _re_1_1) = new_point().scalar_mult(p, n_plus_two)
    err = _re_1_1
    fatal_if_err(t, err)
    let (p6, _re_2_1) = new_point().scalar_base_mult(n_plus_two)
    err = _re_2_1
    fatal_if_err(t, err)
    if not bytes::equal(p1.bytes(), p2.bytes()) {
        t.error("P+P != 2*P")
    }
    if not bytes::equal(p1.bytes(), p3.bytes()) {
        t.error("P+P != [2]P")
    }
    if not bytes::equal(p1.bytes(), p4.bytes()) {
        t.error("G+G != [2]G")
    }
    if not bytes::equal(p1.bytes(), p5.bytes()) {
        t.error("P+P != [N+2]P")
    }
    if not bytes::equal(p1.bytes(), p6.bytes()) {
        t.error("G+G != [N+2]G")
    }
}

export function test_scalar_mult(mutable t: &testing::T) {
    t.run("P224", function(t: &testing::T) {
        test_scalar_mult_inner(t, nistec::new_p224_point, elliptic::p224())
    })
    t.run("P256", function(t: &testing::T) {
        test_scalar_mult_inner(t, nistec::new_p256_point, elliptic::p256())
    })
    t.run("P384", function(t: &testing::T) {
        test_scalar_mult_inner(t, nistec::new_p384_point, elliptic::p384())
    })
    t.run("P521", function(t: &testing::T) {
        test_scalar_mult_inner(t, nistec::new_p521_point, elliptic::p521())
    })
}

function test_scalar_mult_inner<P: NistPoint<P>>(mutable t: &testing::T, new_point: () -> P, c: elliptic::Curve) {
    let g = new_point().set_generator()
    let check_scalar = function(mutable t: &testing::T, scalar: [byte]) {
        let (p1, mutable err) = new_point().scalar_base_mult(scalar)
        fatal_if_err(t, err)
        let (p2, _re_3_1) = new_point().scalar_mult(g, scalar)
        err = _re_3_1
        fatal_if_err(t, err)
        if not bytes::equal(p1.bytes(), p2.bytes()) {
            t.error("[k]G != ScalarBaseMult(k)")
        }
        let expect_infinity = (&big::Int {}).mod((&big::Int {}).set_bytes(scalar), c.params().n).sign() == 0
        if expect_infinity {
            if not bytes::equal(p1.bytes(), new_point().bytes()) {
                t.error("ScalarBaseMult(k) != ∞")
            }
            if not bytes::equal(p2.bytes(), new_point().bytes()) {
                t.error("[k]G != ∞")
            }
        } else {
            if bytes::equal(p1.bytes(), new_point().bytes()) {
                t.error("ScalarBaseMult(k) == ∞")
            }
            if bytes::equal(p2.bytes(), new_point().bytes()) {
                t.error("[k]G == ∞")
            }
        }
        let mutable d = (&big::Int {}).set_bytes(scalar)
        d.sub(c.params().n, d)
        d.mod(d, c.params().n)
        let (g1, _re_4_1) = new_point().scalar_base_mult(d.fill_bytes(([byte])::with_length(scalar.length())))
        err = _re_4_1
        fatal_if_err(t, err)
        g1.add(g1, p1)
        if not bytes::equal(g1.bytes(), new_point().bytes()) {
            t.error("[N - k]G + [k]G != ∞")
        }
    }
    let byte_len = c.params().n.bytes().length()
    let bit_len = c.params().n.bit_len()
    t.run("0", function(t: &testing::T) {
        check_scalar(t, ([byte])::with_length(byte_len))
    })
    t.run("1", function(t: &testing::T) {
        check_scalar(t, big::new_int(1).fill_bytes(([byte])::with_length(byte_len)))
    })
    t.run("N-1", function(t: &testing::T) {
        check_scalar(t, (&big::Int {}).sub(c.params().n, big::new_int(1)).bytes())
    })
    t.run("N", function(t: &testing::T) {
        check_scalar(t, c.params().n.bytes())
    })
    t.run("N+1", function(t: &testing::T) {
        check_scalar(t, (&big::Int {}).add(c.params().n, big::new_int(1)).bytes())
    })
    t.run("all1s", function(t: &testing::T) {
        let mutable s = (&big::Int {}).lsh(big::new_int(1), bit_len as uint)
        s.sub(s, big::new_int(1))
        check_scalar(t, s.bytes())
    })
    if testing::short() {
        return
    }
    {
        let mutable i_iter_5 = 0
        while i_iter_5 < bit_len {
            let mutable i = i_iter_5
            t.run(fmt::sprintf("1<<%d", i), function(t: &testing::T) {
                let mutable s = (&big::Int {}).lsh(big::new_int(1), i as uint)
                check_scalar(t, s.fill_bytes(([byte])::with_length(byte_len)))
            })
            i_iter_5 += 1
        }
    }
    {
        let mutable i_iter_6 = 0
        while i_iter_6 <= 64 {
            let mutable i = i_iter_6
            t.run(fmt::sprintf("%d", i), function(t: &testing::T) {
                check_scalar(t, big::new_int(i as int64).fill_bytes(([byte])::with_length(byte_len)))
            })
            i_iter_6 += 1
        }
    }
    {
        let mutable i_iter_7 = (-64) as int64
        while i_iter_7 <= 64 {
            let mutable i = i_iter_7
            t.run(fmt::sprintf("N%+d", i), function(t: &testing::T) {
                check_scalar(t, (&big::Int {}).add(c.params().n, big::new_int(i)).bytes())
            })
            i_iter_7 += 1
        }
    }
}
