// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/rand/v2/pcg_test.go
module rand_test

import math.rand.v2 as .
import testing

export function benchmark_pcg_dxsm(b: &testing::B) {
    let mutable p: PCG = rand_v2::PCG {}
    let mutable t: uint64 = 0
    {
        let mutable n = b.n
        while n > 0 {
            t += p.uint64()
            n -= 1
        }
    }
    sink = t
}

export function test_pcg_marshal(mutable t: &testing::T) {
    let mutable p: PCG = rand_v2::PCG {}
    const SEED1 = 0x123456789abcdef0
    const SEED2 = 0xfedcba9876543210
    const WANT = "pcg:\x12\x34\x56\x78\x9a\xbc\xde\xf0\xfe\xdc\xba\x98\x76\x54\x32\x10"
    const WANT_APPEND = "\x00\x00\x00\x00" + WANT
    p.seed(SEED1, SEED2)
    let (data, mutable err) = p.marshal_binary()
    if data as string != WANT or err != nil {
        t.common.errorf("MarshalBinary() = %q, %v, want %q, nil", data, err, WANT)
    }
    let mutable data_append = ([byte])::with_length_and_capacity(4, 32)
    (data_append, err) = p.append_binary(data_append)
    if data_append as string != WANT_APPEND or err != nil {
        t.common.errorf("AppendBinary() = %q, %v, want %q, nil", data_append, err, WANT_APPEND)
    }
    let mutable q = PCG {}
    {
        let err = q.unmarshal_binary(WANT as [byte])
        if err != nil {
            t.common.fatalf("UnmarshalBinary(): %v", err)
        }
    }
    if q != p {
        t.common.fatalf("after round trip, q = %#x, but p = %#x", q, p)
    }
    let qu = q.uint64()
    let pu = p.uint64()
    if qu != pu {
        t.common.errorf("after round trip, q.Uint64() = %#x, but p.Uint64() = %#x", qu, pu)
    }
}

export function test_pcg(mutable t: &testing::T) {
    let mutable p = new_pcg(1, 2)
    let want: [uint64] = [
        0xc4f5a58656eef510, 0x9dcec3ad077dec6c, 0xc8d04605312f8088, 0xcbedc0dcb63ac19a,
        0x3bf98798cae97950, 0xa8c6d7f8d485abc, 0x7ffa3780429cd279, 0x730ad2626b1c2f8e,
        0x21ff2330f4a0ad99, 0x2f0901a1947094b0, 0xa9735a3cfbe36cef, 0x71ddb0a01a12c84a,
        0xf0e53e77a78453bb, 0x1f173e9663be1e9d, 0x657651da3ac4115e, 0xc8987376b65a157b,
        0xbb17008f5fca28e7, 0x8232bd645f29ed22, 0x12be8f07ad14c539, 0x54908a48e8e4736e
    ]
    for (i, x) in want {
        {
            let u = p.uint64()
            if u != x {
                t.common.errorf("PCG #%d = %#x, want %#x", i, u, x)
            }
        }
    }
}
