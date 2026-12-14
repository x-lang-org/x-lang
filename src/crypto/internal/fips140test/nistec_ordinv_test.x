// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140test/nistec_ordinv_test.go
module fipstest

import bytes
import crypto.elliptic
import internal.byteorder
import math.big
import testing

function bytes_to_limbs(b: [byte]) -> [uint64; 4] {
    let mutable l: [uint64; 4] = ([uint64; 4])::zero()
    l[0] = byteorder::be_uint64(b[24..])
    l[1] = byteorder::be_uint64(b[16..])
    l[2] = byteorder::be_uint64(b[8..])
    l[3] = byteorder::be_uint64(b[..])
    return l
}

function limbs_to_bytes(l: [uint64; 4]) -> [byte] {
    let b = ([byte])::with_length(32)
    byteorder::be_put_uint64(b[24..], l[0])
    byteorder::be_put_uint64(b[16..], l[1])
    byteorder::be_put_uint64(b[8..], l[2])
    byteorder::be_put_uint64(b[..], l[3])
    return b
}

export function test_p256_ord_inverse(mutable t: &testing::T) {
    let mutable n = elliptic::p256().params().n
    let zero = ([byte])::with_length(32)
    let mutable k = bytes_to_limbs(zero)
    p256_ord_inverse(t, &k)
    if not bytes::equal(limbs_to_bytes(k), zero) {
        t.common.error("unexpected output for inv(0)")
    }
    let input = ([byte])::with_length(32)
    n.fill_bytes(input)
    k = bytes_to_limbs(input)
    p256_ord_inverse(t, &k)
    if not bytes::equal(limbs_to_bytes(k), zero) {
        t.common.error("unexpected output for inv(N)")
    }
    let mutable exp = (&big::Int {}).mod_inverse(big::new_int(1), n).fill_bytes(([byte])::with_length(32))
    big::new_int(1).fill_bytes(input)
    k = bytes_to_limbs(input)
    p256_ord_inverse(t, &k)
    if not bytes::equal(limbs_to_bytes(k), exp) {
        t.common.error("unexpected output for inv(1)")
    }
    (&big::Int {}).add(n, big::new_int(1)).fill_bytes(input)
    k = bytes_to_limbs(input)
    p256_ord_inverse(t, &k)
    if not bytes::equal(limbs_to_bytes(k), exp) {
        t.common.error("unexpected output for inv(N+1)")
    }
    exp = (&big::Int {}).mod_inverse(big::new_int(20), n).fill_bytes(([byte])::with_length(32))
    big::new_int(20).fill_bytes(input)
    k = bytes_to_limbs(input)
    p256_ord_inverse(t, &k)
    if not bytes::equal(limbs_to_bytes(k), exp) {
        t.common.error("unexpected output for inv(20)")
    }
    (&big::Int {}).add(n, big::new_int(20)).fill_bytes(input)
    k = bytes_to_limbs(input)
    p256_ord_inverse(t, &k)
    if not bytes::equal(limbs_to_bytes(k), exp) {
        t.common.error("unexpected output for inv(N+20)")
    }
    let mutable big_input = (&big::Int {}).lsh(big::new_int(1), 256)
    big_input.sub(big_input, big::new_int(1))
    exp = (&big::Int {}).mod_inverse(big_input, n).fill_bytes(([byte])::with_length(32))
    big_input.fill_bytes(input)
    k = bytes_to_limbs(input)
    p256_ord_inverse(t, &k)
    if not bytes::equal(limbs_to_bytes(k), exp) {
        t.common.error("unexpected output for inv(2^256-1)")
    }
}
