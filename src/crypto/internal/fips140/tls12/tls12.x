// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/tls12/tls12.go
module tls12

import crypto.internal.fips140
import crypto.internal.fips140.hmac
import crypto.internal.fips140.sha256
import crypto.internal.fips140.sha512
import hash

// prf implements the TLS 1.2 pseudo-random function, as defined in RFC 5246,
// Section 5 and allowed by SP 800-135, Revision 1, Section 4.2.2.
export function prf<H: hash::Hash>(hash: () -> H, secret: [byte], label: string, seed: [byte], key_len: integer) -> [byte] {
    let label_and_seed = ([byte])::with_length(label.length() + seed.length())
    label_and_seed.copy_from(label)
    label_and_seed[label.length()..].copy_from(seed)
    let result = ([byte])::with_length(key_len)
    p_hash(hash, result, secret, label_and_seed)
    return result
}

// p_hash implements the P_hash function, as defined in RFC 5246, Section 5.
function p_hash<H: hash::Hash>(hash: () -> H, mutable result: [byte], secret: [byte], seed: [byte]) {
    let mutable h = hmac::new(hash, secret)
    h.write(seed)
    let mutable a = h.sum(nil)
    while result.length() > 0 {
        h.reset()
        h.write(a)
        h.write(seed)
        let b = h.sum(nil)
        let n = result.copy_from(b)
        result = result[n..]
        h.reset()
        h.write(a)
        a = h.sum(nil)
    }
}

const MASTER_SECRET_LENGTH = 48

const EXTENDED_MASTER_SECRET_LABEL = "extended master secret"

// master_secret implements the TLS 1.2 extended master secret derivation, as
// defined in RFC 7627 and allowed by SP 800-135, Revision 1, Section 4.2.2.
export function master_secret<H: hash::Hash>(hash: () -> H, pre_master_secret: [byte], transcript: [byte]) -> [byte] {
    let h = hash()
    when h as any is {
        &sha256::Digest => {
            if h.size() != 32 {
                fips140::record_non_approved()
            }
        }
        &sha512::Digest => {
            if h.size() != 48 and h.size() != 64 {
                fips140::record_non_approved()
            }
        }
        _ => {
            fips140::record_non_approved()
        }
    }
    return prf(hash, pre_master_secret, EXTENDED_MASTER_SECRET_LABEL, transcript, MASTER_SECRET_LENGTH)
}
