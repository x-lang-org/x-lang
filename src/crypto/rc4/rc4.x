// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package rc4 implements RC4 encryption, as defined in Bruce Schneier's
// Applied Cryptography.
//
// RC4 is cryptographically broken and should not be used for secure
// applications.

// Translated from go1.27.5 src/crypto/rc4/rc4.go
module rc4

import crypto.internal.fips140.alias
import crypto.internal.fips140only
import errors
import strconv

// A Cipher is an instance of RC4 using a particular key.
export struct Cipher {
    s: [uint32; 256],
    i: uint8,
    j: uint8,
}

export type KeySizeError = integer

export function (k: KeySizeError).error() -> string {
    return "crypto/rc4: invalid key size " + strconv::itoa(k as integer)
}

// new_cipher creates and returns a new `Cipher`. The key argument should be the
// RC4 key, at least 1 byte and at most 256 bytes.
export function new_cipher(key: [byte]) -> (&Cipher, Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/rc4: use of RC4 is not allowed in FIPS 140-only mode"))
    }
    let k = key.length()
    if k < 1 or k > 256 {
        return (nil, k as KeySizeError)
    }
    let mutable c = Cipher {}
    {
        let mutable i = 0
        while i < 256 {
            c.s[i] = i as uint32
            i += 1
        }
    }
    let mutable j: uint8 = 0
    {
        let mutable i = 0
        while i < 256 {
            j += (c.s[i] as uint8) + key[i % k]
            (c.s[i], c.s[j]) = (c.s[j], c.s[i])
            i += 1
        }
    }
    return (&c, nil)
}

// Cipher.reset zeros the key data and makes the `Cipher` unusable.
// Deprecated: Reset can't guarantee that the key will be entirely removed from
// the process's memory.
export function (mutable c: &Cipher).reset() {
    c.s[..].clear()
    (c.i, c.j) = (0, 0)
}

// Cipher.xor_key_stream sets dst to the result of XORing src with the key stream.
// Dst and src must overlap entirely or not at all.
export function (mutable c: &Cipher).xor_key_stream(mutable dst: [byte], src: [byte]) {
    if src.length() == 0 {
        return
    }
    if alias::inexact_overlap(dst[..<src.length()], src) {
        panic("crypto/rc4: invalid buffer overlap")
    }
    let mutable i = c.i
    let mutable j = c.j
    _ = dst[src.length() - 1]
    dst = dst[..<src.length()]
    for (k, v) in src {
        i += 1
        let x = c.s[i]
        j += x as uint8
        let y = c.s[j]
        (c.s[i], c.s[j]) = (y, x)
        dst[k] = v ^ (c.s[(x + y) as uint8] as uint8)
    }
    (c.i, c.j) = (i, j)
}
