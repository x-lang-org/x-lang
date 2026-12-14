// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/hkdf/hkdf.go
module hkdf

import crypto.internal.fips140
import crypto.internal.fips140.hmac
import hash

export function extract<H: hash::Hash>(h: () -> H, secret: [byte], mutable salt: [byte]) -> [byte] {
    if secret.length() < 112 / 8 {
        fips140::record_non_approved()
    }
    if salt == nil {
        salt = ([byte])::with_length(h().size())
    }
    let mutable extractor = hmac::new(h, salt)
    hmac::mark_as_used_in_kdf(extractor)
    extractor.write(secret)
    return extractor.sum(nil)
}

export function expand<H: hash::Hash>(h: () -> H, pseudorandom_key: [byte], info: string, key_len: integer) -> [byte] {
    let mutable out = ([byte])::with_capacity(key_len)
    let mutable expander = hmac::new(h, pseudorandom_key)
    let mutable counter: uint8 = 0
    let mutable buf: [byte] = nil
    while out.length() < key_len {
        counter += 1
        if counter == 0 {
            panic("hkdf: counter overflow")
        }
        if counter > 1 {
            expander.reset()
        }
        expander.write(buf)
        expander.write(info as [byte])
        expander.write([counter])
        buf = expander.sum(buf[..<0])
        let mutable remain = key_len - out.length()
        remain = min(remain, buf.length())
        out = out.extend(buf[..<remain])
    }
    return out
}

export function key<H: hash::Hash>(h: () -> H, secret: [byte], salt: [byte], info: string, key_len: integer) -> [byte] {
    let prk = extract(h, secret, salt)
    return expand(h, prk, info, key_len)
}
