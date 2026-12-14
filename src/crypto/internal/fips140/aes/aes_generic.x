// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This Go implementation is derived in part from the reference
// ANSI C implementation, which carries the following notice:
//
//	rijndael-alg-fst.c
//
//	@version 3.0 (December 2000)
//
//	Optimised ANSI C code for the Rijndael cipher (now AES)
//
//	@author Vincent Rijmen <vincent.rijmen@esat.kuleuven.ac.be>
//	@author Antoon Bosselaers <antoon.bosselaers@esat.kuleuven.ac.be>
//	@author Paulo Barreto <paulo.barreto@terra.com.br>
//
//	This code is hereby placed in the public domain.
//
//	THIS SOFTWARE IS PROVIDED BY THE AUTHORS ''AS IS'' AND ANY EXPRESS
//	OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
//	WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
//	ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHORS OR CONTRIBUTORS BE
//	LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
//	CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
//	SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR
//	BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
//	WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE
//	OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE,
//	EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
// See FIPS 197 for specification, and see Daemen and Rijmen's Rijndael submission
// for implementation details.
//	https://csrc.nist.gov/csrc/media/publications/fips/197/final/documents/fips-197.pdf
//	https://csrc.nist.gov/archive/aes/rijndael/Rijndael-ammended.pdf

// Translated from go1.27.5 src/crypto/internal/fips140/aes/aes_generic.go
module aes

import crypto.internal.fips140deps.byteorder
import unsafe as _

//go:linkname encrypt_block_generic crypto/internal/fips140/aes.encryptBlockGeneric
// Encrypt one block from src into dst, using the expanded key xk.
function encrypt_block_generic(c: &BlockExpanded, dst: [byte], src: [byte]) {
    check_generic_is_expected()
    let xk = c.enc[..]
    _ = src[15]
    let mutable s0 = byteorder::be_uint32(src[0..<4])
    let mutable s1 = byteorder::be_uint32(src[4..<8])
    let mutable s2 = byteorder::be_uint32(src[8..<12])
    let mutable s3 = byteorder::be_uint32(src[12..<16])
    s0 ^= xk[0]
    s1 ^= xk[1]
    s2 ^= xk[2]
    s3 ^= xk[3]
    let mutable k = 4
    let mutable t0: uint32 = 0
    let mutable t1: uint32 = 0
    let mutable t2: uint32 = 0
    let mutable t3: uint32 = 0
    {
        let mutable r = 0
        while r < c.rounds - 1 {
            t0 = xk[k + 0] ^ te0[(s0 >> 24) as uint8] ^ te1[(s1 >> 16) as uint8] ^ te2[(s2 >> 8) as uint8] ^ te3[s3 as uint8]
            t1 = xk[k + 1] ^ te0[(s1 >> 24) as uint8] ^ te1[(s2 >> 16) as uint8] ^ te2[(s3 >> 8) as uint8] ^ te3[s0 as uint8]
            t2 = xk[k + 2] ^ te0[(s2 >> 24) as uint8] ^ te1[(s3 >> 16) as uint8] ^ te2[(s0 >> 8) as uint8] ^ te3[s1 as uint8]
            t3 = xk[k + 3] ^ te0[(s3 >> 24) as uint8] ^ te1[(s0 >> 16) as uint8] ^ te2[(s1 >> 8) as uint8] ^ te3[s2 as uint8]
            k += 4
            (s0, s1, s2, s3) = (t0, t1, t2, t3)
            r += 1
        }
    }
    s0 = ((sbox0[t0 >> 24] as uint32) << 24) | ((sbox0[(t1 >> 16) & 0xff] as uint32) << 16) | ((sbox0[(t2 >> 8) & 0xff] as uint32) << 8) | (sbox0[t3 & 0xff] as uint32)
    s1 = ((sbox0[t1 >> 24] as uint32) << 24) | ((sbox0[(t2 >> 16) & 0xff] as uint32) << 16) | ((sbox0[(t3 >> 8) & 0xff] as uint32) << 8) | (sbox0[t0 & 0xff] as uint32)
    s2 = ((sbox0[t2 >> 24] as uint32) << 24) | ((sbox0[(t3 >> 16) & 0xff] as uint32) << 16) | ((sbox0[(t0 >> 8) & 0xff] as uint32) << 8) | (sbox0[t1 & 0xff] as uint32)
    s3 = ((sbox0[t3 >> 24] as uint32) << 24) | ((sbox0[(t0 >> 16) & 0xff] as uint32) << 16) | ((sbox0[(t1 >> 8) & 0xff] as uint32) << 8) | (sbox0[t2 & 0xff] as uint32)
    s0 ^= xk[k + 0]
    s1 ^= xk[k + 1]
    s2 ^= xk[k + 2]
    s3 ^= xk[k + 3]
    _ = dst[15]
    byteorder::be_put_uint32(dst[0..<4], s0)
    byteorder::be_put_uint32(dst[4..<8], s1)
    byteorder::be_put_uint32(dst[8..<12], s2)
    byteorder::be_put_uint32(dst[12..<16], s3)
}

//go:linkname decrypt_block_generic crypto/internal/fips140/aes.decryptBlockGeneric
// Decrypt one block from src into dst, using the expanded key xk.
function decrypt_block_generic(c: &BlockExpanded, dst: [byte], src: [byte]) {
    check_generic_is_expected()
    let xk = c.dec[..]
    _ = src[15]
    let mutable s0 = byteorder::be_uint32(src[0..<4])
    let mutable s1 = byteorder::be_uint32(src[4..<8])
    let mutable s2 = byteorder::be_uint32(src[8..<12])
    let mutable s3 = byteorder::be_uint32(src[12..<16])
    s0 ^= xk[0]
    s1 ^= xk[1]
    s2 ^= xk[2]
    s3 ^= xk[3]
    let mutable k = 4
    let mutable t0: uint32 = 0
    let mutable t1: uint32 = 0
    let mutable t2: uint32 = 0
    let mutable t3: uint32 = 0
    {
        let mutable r = 0
        while r < c.rounds - 1 {
            t0 = xk[k + 0] ^ td0[(s0 >> 24) as uint8] ^ td1[(s3 >> 16) as uint8] ^ td2[(s2 >> 8) as uint8] ^ td3[s1 as uint8]
            t1 = xk[k + 1] ^ td0[(s1 >> 24) as uint8] ^ td1[(s0 >> 16) as uint8] ^ td2[(s3 >> 8) as uint8] ^ td3[s2 as uint8]
            t2 = xk[k + 2] ^ td0[(s2 >> 24) as uint8] ^ td1[(s1 >> 16) as uint8] ^ td2[(s0 >> 8) as uint8] ^ td3[s3 as uint8]
            t3 = xk[k + 3] ^ td0[(s3 >> 24) as uint8] ^ td1[(s2 >> 16) as uint8] ^ td2[(s1 >> 8) as uint8] ^ td3[s0 as uint8]
            k += 4
            (s0, s1, s2, s3) = (t0, t1, t2, t3)
            r += 1
        }
    }
    s0 = ((sbox1[t0 >> 24] as uint32) << 24) | ((sbox1[(t3 >> 16) & 0xff] as uint32) << 16) | ((sbox1[(t2 >> 8) & 0xff] as uint32) << 8) | (sbox1[t1 & 0xff] as uint32)
    s1 = ((sbox1[t1 >> 24] as uint32) << 24) | ((sbox1[(t0 >> 16) & 0xff] as uint32) << 16) | ((sbox1[(t3 >> 8) & 0xff] as uint32) << 8) | (sbox1[t2 & 0xff] as uint32)
    s2 = ((sbox1[t2 >> 24] as uint32) << 24) | ((sbox1[(t1 >> 16) & 0xff] as uint32) << 16) | ((sbox1[(t0 >> 8) & 0xff] as uint32) << 8) | (sbox1[t3 & 0xff] as uint32)
    s3 = ((sbox1[t3 >> 24] as uint32) << 24) | ((sbox1[(t2 >> 16) & 0xff] as uint32) << 16) | ((sbox1[(t1 >> 8) & 0xff] as uint32) << 8) | (sbox1[t0 & 0xff] as uint32)
    s0 ^= xk[k + 0]
    s1 ^= xk[k + 1]
    s2 ^= xk[k + 2]
    s3 ^= xk[k + 3]
    _ = dst[15]
    byteorder::be_put_uint32(dst[0..<4], s0)
    byteorder::be_put_uint32(dst[4..<8], s1)
    byteorder::be_put_uint32(dst[8..<12], s2)
    byteorder::be_put_uint32(dst[12..<16], s3)
}

// Apply sbox0 to each byte in w.
function subw(w: uint32) -> uint32 {
    return ((sbox0[w >> 24] as uint32) << 24) | ((sbox0[(w >> 16) & 0xff] as uint32) << 16) | ((sbox0[(w >> 8) & 0xff] as uint32) << 8) | (sbox0[w & 0xff] as uint32)
}

// Rotate
function rotw(w: uint32) -> uint32 {
    return (w << 8) | (w >> 24)
}

//go:linkname expand_key_generic crypto/internal/fips140/aes.expandKeyGeneric
// Key expansion algorithm. See FIPS-197, Figure 11.
// Their rcon[i] is our powx[i-1] << 24.
function expand_key_generic(mutable c: &BlockExpanded, key: [byte]) {
    check_generic_is_expected()
    let mutable i: integer = 0
    let nk = key.length() / 4
    {
        i = 0
        while i < nk {
            c.enc[i] = byteorder::be_uint32(key[4 * i..])
            i += 1
        }
    }
    while i < c.round_keys_size() {
        let mutable t = c.enc[i - 1]
        if i % nk == 0 {
            t = subw(rotw(t)) ^ ((powx[i / nk - 1] as uint32) << 24)
        } else if nk > 6 and i % nk == 4 {
            t = subw(t)
        }
        c.enc[i] = c.enc[i - nk] ^ t
        i += 1
    }
    let n = c.round_keys_size()
    {
        let mutable i = 0
        while i < n {
            let ei = n - i - 4
            {
                let mutable j = 0
                while j < 4 {
                    let mutable x = c.enc[ei + j]
                    if i > 0 and i + 4 < n {
                        x = td0[sbox0[x >> 24]] ^ td1[sbox0[(x >> 16) & 0xff]] ^ td2[sbox0[(x >> 8) & 0xff]] ^ td3[sbox0[x & 0xff]]
                    }
                    c.dec[i + j] = x
                    j += 1
                }
            }
            i += 4
        }
    }
}
