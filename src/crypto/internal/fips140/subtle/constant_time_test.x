// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/subtle/constant_time_test.go
module subtle

import bytes
import crypto.internal.fips140deps.byteorder
import math.rand.v2 as rand
import testing
import time
import unsafe as _

//go:linkname test_constant_time_less_or_eq_bytes crypto/internal/fips140/subtle.TestConstantTimeLessOrEqBytes
export function test_constant_time_less_or_eq_bytes(mutable t: &testing::T) {
    let seed = ([byte])::with_length(32)
    byteorder::be_put_uint64(seed, time::now().unix_nano() as uint64)
    let mutable r = rand::new_cha_cha8(seed as [byte; 32])
    for l in 0..<20 {
        let a = ([byte])::with_length(l)
        let b = ([byte])::with_length(l)
        let empty = ([byte])::with_length(l)
        r.read(a)
        r.read(b)
        let mutable exp = 0
        if bytes::compare(a, b) <= 0 {
            exp = 1
        }
        {
            let got = constant_time_less_or_eq_bytes(a, b)
            if got != exp {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want %d", a, b, got, exp)
            }
        }
        exp = 0
        if bytes::compare(b, a) <= 0 {
            exp = 1
        }
        {
            let got = constant_time_less_or_eq_bytes(b, a)
            if got != exp {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want %d", b, a, got, exp)
            }
        }
        {
            let got = constant_time_less_or_eq_bytes(empty, a)
            if got != 1 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 1", empty, a, got)
            }
        }
        {
            let got = constant_time_less_or_eq_bytes(empty, b)
            if got != 1 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 1", empty, b, got)
            }
        }
        {
            let got = constant_time_less_or_eq_bytes(a, a)
            if got != 1 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 1", a, a, got)
            }
        }
        {
            let got = constant_time_less_or_eq_bytes(b, b)
            if got != 1 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 1", b, b, got)
            }
        }
        {
            let got = constant_time_less_or_eq_bytes(empty, empty)
            if got != 1 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 1", empty, empty, got)
            }
        }
        if l == 0 {
            continue
        }
        let mutable max = ([byte])::with_length(l)
        for i in 0..<max.length() {
            max[i] = 0xff
        }
        {
            let got = constant_time_less_or_eq_bytes(a, max)
            if got != 1 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 1", a, max, got)
            }
        }
        {
            let got = constant_time_less_or_eq_bytes(b, max)
            if got != 1 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 1", b, max, got)
            }
        }
        {
            let got = constant_time_less_or_eq_bytes(empty, max)
            if got != 1 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 1", empty, max, got)
            }
        }
        {
            let got = constant_time_less_or_eq_bytes(max, max)
            if got != 1 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 1", max, max, got)
            }
        }
        let mutable a_plus_one = ([byte])::with_length(l)
        a_plus_one.copy_from(a)
        {
            let mutable i = l - 1
            while i >= 0 {
                if a_plus_one[i] == 0xff {
                    a_plus_one[i] = 0
                    i -= 1
                    continue
                }
                a_plus_one[i] += 1
                {
                    let got = constant_time_less_or_eq_bytes(a, a_plus_one)
                    if got != 1 {
                        t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 1", a, a_plus_one, got)
                    }
                }
                {
                    let got = constant_time_less_or_eq_bytes(a_plus_one, a)
                    if got != 0 {
                        t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 0", a_plus_one, a, got)
                    }
                }
                break
                i -= 1
            }
        }
        let shorter = ([byte])::with_length(l - 1)
        shorter.copy_from(a)
        {
            let got = constant_time_less_or_eq_bytes(a, shorter)
            if got != 0 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 0", a, shorter, got)
            }
        }
        {
            let got = constant_time_less_or_eq_bytes(shorter, a)
            if got != 0 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 0", shorter, a, got)
            }
        }
        {
            let got = constant_time_less_or_eq_bytes(b, shorter)
            if got != 0 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 0", b, shorter, got)
            }
        }
        {
            let got = constant_time_less_or_eq_bytes(shorter, b)
            if got != 0 {
                t.errorf("ConstantTimeLessOrEqBytes(%x, %x) = %d, want 0", shorter, b, got)
            }
        }
    }
}
