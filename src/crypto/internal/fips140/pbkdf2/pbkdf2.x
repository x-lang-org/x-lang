// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/pbkdf2/pbkdf2.go
module pbkdf2

import crypto.internal.fips140
import crypto.internal.fips140.hmac
import errors
import hash

// div_round_up divides x+y-1 by y, rounding up if the result is not whole.
// This function casts x and y to int64 in order to avoid cases where
// x+y would overflow int on systems where int is an int32. The result
// is an int, which is safe as (x+y-1)/y should always fit, regardless
// of the integer size.
function div_round_up(x: integer, y: integer) -> integer {
    return (((x as int64) + (y as int64) - 1) / (y as int64)) as integer
}

export function key<Hash: hash::Hash>(h: () -> Hash, password: string, salt: [byte], iter: integer, key_length: integer) -> ([byte], Error) {
    set_service_indicator(salt, key_length)
    if key_length <= 0 {
        return (nil, errors::new("pbkdf2: keyLength must be larger than 0"))
    }
    let mutable prf = hmac::new(h, password as [byte])
    hmac::mark_as_used_in_kdf(prf)
    let hash_len = prf.size()
    let num_blocks = div_round_up(key_length, hash_len)
    const MAX_BLOCKS = ((1 << 32) - 1) as int64
    if key_length + hash_len < key_length or num_blocks as int64 > MAX_BLOCKS {
        return (nil, errors::new("pbkdf2: keyLength too long"))
    }
    let mutable buf: [byte; 4] = ([byte; 4])::zero()
    let mutable dk = ([byte])::with_capacity(num_blocks * hash_len)
    let mutable u = ([byte])::with_length(hash_len)
    {
        let mutable block = 1
        while block <= num_blocks {
            prf.reset()
            prf.write(salt)
            buf[0] = (block >> 24) as byte
            buf[1] = (block >> 16) as byte
            buf[2] = (block >> 8) as byte
            buf[3] = block as byte
            prf.write(buf[..<4])
            dk = prf.sum(dk)
            let mutable t = dk[dk.length() - hash_len..]
            u.copy_from(t)
            {
                let mutable n = 2
                while n <= iter {
                    prf.reset()
                    prf.write(u)
                    u = u[..<0]
                    u = prf.sum(u)
                    for x in 0..<u.length() {
                        t[x] ^= u[x]
                    }
                    n += 1
                }
            }
            block += 1
        }
    }
    return (dk[..<key_length], nil)
}

function set_service_indicator(salt: [byte], key_length: integer) {
    if salt.length() < 128 / 8 {
        fips140::record_non_approved()
    }
    if key_length < 112 / 8 {
        fips140::record_non_approved()
    }
    fips140::record_approved()
}
