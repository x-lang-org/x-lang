// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140test/cmac_test.go
module fipstest

import bytes
import crypto.internal.fips140.aes
import crypto.internal.fips140.aes.gcm
import testing

export function test_cmac(mutable t: &testing::T) {
    let key = "2B7E1516 28AED2A6 ABF71588 09CF4F3C"
    let tests: [struct { in: string, out: string }] = [struct { in: string, out: string } { in: "", out: "BB1D6929 E9593728 7FA37D12 9B756746" }, struct { in: string, out: string } { in: "6BC1BEE2 2E409F96 E93D7E11 7393172A", out: "070A16B4 6B4D4144 F79BDD9D D04A287C" }, struct { in: string, out: string } { in: "6BC1BEE2 2E409F96 E93D7E11 7393172A AE2D8A57", out: "7D85449E A6EA19C8 23A7BF78 837DFADE" }]
    let (b, err) = aes::new(decode_hex(t, key))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c = gcm::new_cmac(b)
    for (i, test) in tests {
        let in = decode_hex(t, test.in)
        let out = decode_hex(t, test.out)
        let got = c.mac(in)
        if not bytes::equal(got[..], out) {
            t.common.errorf("test %d: got %x, want %x", i, got, out)
        }
    }
}
