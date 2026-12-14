// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/aes_test.go
module aes

import testing
import unsafe as _

//go:linkname test_powx crypto/internal/fips140/aes.TestPowx
// Test that powx is initialized correctly.
// (Can adapt this code to generate it too.)
export function test_powx(mutable t: &testing::T) {
    let mutable p = 1
    {
        let mutable i = 0
        while i < powx.length() {
            if powx[i] != p as byte {
                t.errorf("powx[%d] = %#x, want %#x", i, powx[i], p)
            }
            p <<= 1
            if p & 0x100 != 0 {
                p ^= POLY
            }
            i += 1
        }
    }
}

// Multiply b and c as GF(2) polynomials modulo poly
function mul(b: uint32, c: uint32) -> uint32 {
    let mutable i = b
    let mutable j = c
    let mutable s = 0 as uint32
    {
        let mutable k = 1 as uint32
        while k < 0x100 and j != 0 {
            if j & k != 0 {
                s ^= i
                j ^= k
            }
            i <<= 1
            if i & 0x100 != 0 {
                i ^= POLY
            }
            k <<= 1
        }
    }
    return s
}

//go:linkname test_mul crypto/internal/fips140/aes.TestMul
// Test all mul inputs against bit-by-bit n² algorithm.
export function test_mul(mutable t: &testing::T) {
    {
        let mutable i = 0 as uint32
        while i < 256 {
            {
                let mutable j = 0 as uint32
                while j < 256 {
                    let mutable s = 0 as uint8
                    {
                        let mutable k = 0 as uint
                        while k < 8 {
                            {
                                let mutable l = 0 as uint
                                while l < 8 {
                                    if i & (1 << k) != 0 and j & (1 << l) != 0 {
                                        s ^= powx[k + l]
                                    }
                                    l += 1
                                }
                            }
                            k += 1
                        }
                    }
                    {
                        let x = mul(i, j)
                        if x != s as uint32 {
                            t.fatalf("mul(%#x, %#x) = %#x, want %#x", i, j, x, s)
                        }
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname test_sboxes crypto/internal/fips140/aes.TestSboxes
// Check that S-boxes are inverses of each other.
// They have more structure that we could test,
// but if this sanity check passes, we'll assume
// the cut and paste from the FIPS PDF worked.
export function test_sboxes(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 256 {
            {
                let j = sbox0[sbox1[i]]
                if j != i as byte {
                    t.errorf("sbox0[sbox1[%#x]] = %#x", i, j)
                }
            }
            {
                let j = sbox1[sbox0[i]]
                if j != i as byte {
                    t.errorf("sbox1[sbox0[%#x]] = %#x", i, j)
                }
            }
            i += 1
        }
    }
}

//go:linkname test_te crypto/internal/fips140/aes.TestTe
// Test that encryption tables are correct.
// (Can adapt this code to generate them too.)
export function test_te(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 256 {
            let s = sbox0[i] as uint32
            let s2 = mul(s, 2)
            let s3 = mul(s, 3)
            let mutable w = (s2 << 24) | (s << 16) | (s << 8) | s3
            let te: [[uint32; 256]] = [te0, te1, te2, te3]
            {
                let mutable j = 0
                while j < 4 {
                    {
                        let x = te[j][i]
                        if x != w {
                            t.fatalf("te[%d][%d] = %#x, want %#x", j, i, x, w)
                        }
                    }
                    w = (w << 24) | (w >> 8)
                    j += 1
                }
            }
            i += 1
        }
    }
}

//go:linkname test_td crypto/internal/fips140/aes.TestTd
// Test that decryption tables are correct.
// (Can adapt this code to generate them too.)
export function test_td(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 256 {
            let s = sbox1[i] as uint32
            let s9 = mul(s, 0x9)
            let sb = mul(s, 0xb)
            let sd = mul(s, 0xd)
            let se = mul(s, 0xe)
            let mutable w = (se << 24) | (s9 << 16) | (sd << 8) | sb
            let td: [[uint32; 256]] = [td0, td1, td2, td3]
            {
                let mutable j = 0
                while j < 4 {
                    {
                        let x = td[j][i]
                        if x != w {
                            t.fatalf("td[%d][%d] = %#x, want %#x", j, i, x, w)
                        }
                    }
                    w = (w << 24) | (w >> 8)
                    j += 1
                }
            }
            i += 1
        }
    }
}
