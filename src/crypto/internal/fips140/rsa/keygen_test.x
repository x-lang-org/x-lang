// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/rsa/keygen_test.go
module rsa

import bufio
import crypto.internal.fips140.bigmod
import encoding.hex
import fmt
import math.big
import os
import strings
import testing

export function test_miller_rabin(mutable t: &testing::T) {
    let (f, err) = os::open("testdata/miller_rabin_tests.txt")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable expected: boolean = false
    let mutable w_1: string = ""
    let mutable b: string = ""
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
            "Result" => {
                when v is {
                    "Composite" => {
                        expected = MILLER_RABIN_COMPOSITE
                    }
                    "PossiblyPrime" => {
                        expected = MILLER_RABIN_POSSIBLYPRIME
                    }
                    _ => {
                        t.common.fatalf("unknown result %q on line %d", v, line_num)
                    }
                }
            }
            "W" => {
                w_1 = v
            }
            "B" => {
                b = v
                t.run(fmt::sprintf("line %d", line_num), function(mutable t: &testing::T) {
                    if w_1.length() % 2 != 0 {
                        w_1 = "0" + w_1
                    }
                    while b.length() < w_1.length() {
                        b = "0" + b
                    }
                    let w = decode_hex(t, w_1)
                    if w.length() == 0 or w[w.length() - 1] % 4 != 3 {
                        t.common.skip("skipping test with W not congruent to 3 mod 4")
                    }
                    let (mr, mutable err) = miller_rabin_setup(w)
                    if err != nil {
                        t.common.logf("W = %s", w_1)
                        t.common.logf("B = %s", b)
                        t.common.fatalf("failed to set up Miller-Rabin test: %v", err)
                    }
                    let mutable result: boolean = false
                    (result, err) = miller_rabin_iteration(mr, decode_hex(t, b))
                    if err != nil {
                        t.common.logf("W = %s", w_1)
                        t.common.logf("B = %s", b)
                        t.common.fatalf("failed to run Miller-Rabin test: %v", err)
                    }
                    if result != expected {
                        t.common.logf("W = %s", w_1)
                        t.common.logf("B = %s", b)
                        t.common.fatalf("unexpected result: got %v, want %v", result, expected)
                    }
                })
            }
            _ => {
                t.common.fatalf("unknown key %q on line %d", k, line_num)
            }
        }
    }
    {
        let err = scanner.err()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_totient(mutable t: &testing::T) {
    let (f, err) = os::open("testdata/gcd_lcm_tests.txt")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable gcd_1: string = ""
    let mutable a_1: string = ""
    let mutable b_1: string = ""
    let mutable lcm_1: string = ""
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
            "GCD" => {
                gcd_1 = v
            }
            "A" => {
                a_1 = v
            }
            "B" => {
                b_1 = v
            }
            "LCM" => {
                lcm_1 = v
                t.run(fmt::sprintf("line %d", line_num), function(mutable t: &testing::T) {
                    if a_1 == "0" or b_1 == "0" {
                        t.common.skip("skipping test with zero input")
                    }
                    if lcm_1 == "1" {
                        t.common.skip("skipping test with LCM=1")
                    }
                    let (p, _) = bigmod::new_modulus(add_one(decode_hex(t, a_1)))
                    let (mutable a, _) = bigmod::new_nat().set_bytes(decode_hex(t, a_1), p)
                    let (q, _) = bigmod::new_modulus(add_one(decode_hex(t, b_1)))
                    let (mutable b, _) = bigmod::new_nat().set_bytes(decode_hex(t, b_1), q)
                    let (mutable gcd, mutable err) = bigmod::new_nat().gcd_var_time(a, b)
                    if err == nil {
                        {
                            let got = strings::trim_left(hex::encode_to_string(gcd.bytes(p)), "0")
                            if got != gcd_1 {
                                t.common.fatalf("unexpected GCD: got %s, want %s", got, gcd_1)
                            }
                        }
                    }
                    if a.bits()[0] % 4 != 2 or b.bits()[0] % 4 != 2 {
                        t.common.skip("skipping test with invalid input for totient")
                    }
                    let mutable lcm: &bigmod::Modulus = nil
                    (lcm, err) = totient(p, q)
                    if (&big::Int {}).set_bytes(decode_hex(t, gcd_1)).bit_len() > 32 {
                        if err != err_divisor_too_large {
                            t.common.fatalf("expected divisor too large error, got %v", err)
                        }
                        t.common.skip("GCD too large")
                    }
                    if err != nil {
                        t.common.fatalf("failed to calculate totient: %v", err)
                    }
                    {
                        let got = strings::trim_left(hex::encode_to_string(lcm.nat().bytes(lcm)), "0")
                        if got != lcm_1 {
                            t.common.fatalf("unexpected LCM: got %s, want %s", got, lcm_1)
                        }
                    }
                })
            }
            _ => {
                t.common.fatalf("unknown key %q on line %d", k, line_num)
            }
        }
    }
    {
        let err = scanner.err()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

function add_one(b: [byte]) -> [byte] {
    let mutable x = (&big::Int {}).set_bytes(b)
    x.add(x, big::new_int(1))
    return x.bytes()
}

function decode_hex(mutable t: &testing::T, mutable s: string) -> [byte] {
    t.common.helper()
    if s.length() % 2 != 0 {
        s = "0" + s
    }
    let (b, err) = hex::decode_string(s)
    if err != nil {
        t.common.fatalf("failed to decode hex %q: %v", s, err)
    }
    return b
}
