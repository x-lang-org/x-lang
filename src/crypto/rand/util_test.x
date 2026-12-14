// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rand/util_test.go
module rand_test

import bytes
import crypto.rand
import fmt
import io
import math.big
import math.rand as mathrand
import testing
import time

// https://golang.org/issue/6849.
export function test_prime_small(mutable t: &testing::T) {
    {
        let mutable n = 2
        while n < 10 {
            let (mutable p, err) = rand::prime(rand::reader, n)
            if err != nil {
                t.common.fatalf("Can't generate %d-bit prime: %v", n, err)
            }
            if p.bit_len() != n {
                t.common.fatalf("%v is not %d-bit", p, n)
            }
            if not p.probably_prime(32) {
                t.common.fatalf("%v is not prime", p)
            }
            n += 1
        }
    }
}

// Test that passing bits < 2 causes Prime to return nil, error
export function test_prime_bits_lt2(mutable t: &testing::T) {
    {
        let (p, err) = rand::prime(rand::reader, 1)
        if p != nil or err == nil {
            t.common.errorf("Prime should return nil, error when called with bits < 2")
        }
    }
}

export function test_prime_nondeterministic(mutable t: &testing::T) {
    let mutable r = mathrand::new(mathrand::new_source(42))
    let (p0, err) = rand::prime(r, 32)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let mutable i = 0
        while i < 128 {
            r.seed(42)
            let (mutable p, err) = rand::prime(r, 32)
            if err != nil {
                t.common.fatal(err)
            }
            if p.cmp(p0) != 0 {
                return
            }
            i += 1
        }
    }
    t.common.error("Prime always generated the same prime given the same input")
}

export function test_int(mutable t: &testing::T) {
    {
        let mutable n = 128
        while n < 140 {
            let b = (&big::Int {}).set_int64(n as int64)
            {
                let (i, err) = rand::int(rand::reader, b)
                if err != nil {
                    t.common.fatalf("Can't generate random value: %v, %v", i, err)
                }
            }
            n += 1
        }
    }
}

struct CountingReader {
    r: io::Reader,
    n: integer,
}

export function (mutable r: &CountingReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = r.r.read(p)
    r.n += n
    return (n, err)
}

// Test that Int reads only the necessary number of bytes from the reader for
// max at each bit length
export function test_int_reads(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 32 {
            let max = (1 << (i as uint64)) as int64
            t.run(fmt::sprintf("max=%d", max), function(mutable t: &testing::T) {
                let reader = &CountingReader { r: rand::reader }
                let (_, err) = rand::int(reader, big::new_int(max))
                if err != nil {
                    t.common.fatalf("Can't generate random value: %d, %v", max, err)
                }
                let expected = (i + 7) / 8
                if reader.n != expected {
                    t.common.errorf("Int(reader, %d) should read %d bytes, but it read: %d", max, expected, reader.n)
                }
            })
            i += 1
        }
    }
}

// Test that Int does not mask out valid return values
export function test_int_mask(mutable t: &testing::T) {
    {
        let mutable max = 1
        while max <= 256 {
            t.run(fmt::sprintf("max=%d", max), function(mutable t: &testing::T) {
                {
                    let mutable i = 0
                    while i < max {
                        if testing::short() and i == 0 {
                            i = max - 1
                        }
                        let mutable b = bytes::Buffer {}
                        b.write_byte(i as byte)
                        let (mutable n, err) = rand::int(&b, big::new_int(max as int64))
                        if err != nil {
                            t.common.fatalf("Can't generate random value: %d, %v", max, err)
                        }
                        if n.int64() != i as int64 {
                            t.common.errorf("Int(reader, %d) should have returned value of %d, but it returned: %v", max, i, n)
                        }
                        i += 1
                    }
                }
            })
            max += 1
        }
    }
}

function test_int_panics(mutable t: &testing::T, b: &big::Int) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.common.errorf("Int should panic when called with max <= 0: %v", b)
            }
        }
    }()
    rand::int(rand::reader, b)
}

// Test that passing a new big.Int as max causes Int to panic
export function test_int_empty_max_panics(t: &testing::T) {
    let b = &big::Int {}
    test_int_panics(t, b)
}

// Test that passing a negative value as max causes Int to panic
export function test_int_negative_max_panics(t: &testing::T) {
    let b = (&big::Int {}).set_int64((-1) as int64)
    test_int_panics(t, b)
}

export function benchmark_prime(b: &testing::B) {
    let r = mathrand::new(mathrand::new_source(time::now().unix_nano()))
    {
        let mutable i = 0
        while i < b.n {
            rand::prime(r, 1024)
            i += 1
        }
    }
}
