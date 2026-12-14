// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/sha3/shake.go
module sha3

import bytes
import crypto.internal.fips140
import crypto.internal.fips140deps.byteorder
import errors
import math.bits
import unsafe as _

export struct SHAKE {
    d: Digest,
    init_block: [byte],
}

//go:linkname bytepad_write crypto/internal/fips140/sha3.bytepadWrite
function bytepad_write(mutable c: &SHAKE, data: [byte], rate: integer) {
    let rate_enc = left_encode(rate as uint64)
    c.write(rate_enc)
    c.write(data)
    {
        let padlen = rate - (rate_enc.length() + data.length()) % rate
        if padlen < rate {
            const MAX_RATE = RATE_K256
            c.write(([byte])::with_length_and_capacity(padlen, MAX_RATE))
        }
    }
}

//go:linkname left_encode crypto/internal/fips140/sha3.leftEncode
function left_encode(x: uint64) -> [byte] {
    let mutable n = (bits::len64(x) + 7) / 8
    if n == 0 {
        n = 1
    }
    let mutable b = ([byte])::with_length(9)
    byteorder::be_put_uint64(b[1..], x)
    b = b[9 - n - 1..]
    b[0] = n as byte
    return b
}

//go:linkname new_c_shake crypto/internal/fips140/sha3.newCShake
function new_c_shake(mutable c: &SHAKE, n: [byte], s: [byte], rate: integer, output_len: integer, dsbyte: byte) -> &SHAKE {
    c.d = Digest { rate: rate, output_len: output_len, dsbyte: dsbyte }
    c.init_block = ([byte])::with_capacity(9 + n.length() + 9 + s.length())
    c.init_block = c.init_block.extend(left_encode((n.length() as uint64) * 8))
    c.init_block = c.init_block.extend(n)
    c.init_block = c.init_block.extend(left_encode((s.length() as uint64) * 8))
    c.init_block = c.init_block.extend(s)
    bytepad_write(c, c.init_block, c.d.rate)
    return c
}

export function (mutable s: &SHAKE).block_size() -> integer {
    return s.d.block_size()
}

export function (mutable s: &SHAKE).size() -> integer {
    return s.d.size()
}

// SHAKE.sum appends a portion of output to b and returns the resulting slice. The
// output length is selected to provide full-strength generic security: 32 bytes
// for SHAKE128 and 64 bytes for SHAKE256. It does not change the underlying
// state. It panics if any output has already been read.
export function (mutable s: &SHAKE).sum(in: [byte]) -> [byte] {
    return s.d.sum(in)
}

// SHAKE.write absorbs more data into the hash's state.
// It panics if any output has already been read.
export function (mutable s: &SHAKE).write(p: [byte]) -> (integer, Error) {
    return s.d.write(p)
}

export function (mutable s: &SHAKE).read(out: [byte]) -> (integer, Error) {
    fips140::record_approved()
    return s.d.read(out)
}

// SHAKE.reset resets the hash to initial state.
export function (mutable s: &SHAKE).reset() {
    s.d.reset()
    if s.init_block.length() != 0 {
        bytepad_write(s, s.init_block, s.d.rate)
    }
}

// SHAKE.clone returns a copy of the SHAKE context in its current state.
export function (s: &SHAKE).clone() -> &SHAKE {
    let mutable ret = *s
    return &ret
}

export function (mutable s: &SHAKE).marshal_binary() -> ([byte], Error) {
    return s.append_binary(([byte])::with_capacity(MARSHALED_SIZE + s.init_block.length()))
}

export function (mutable s: &SHAKE).append_binary(mutable b: [byte]) -> ([byte], Error) {
    let mutable err: Error = nil
    (b, err) = s.d.append_binary(b)
    if err != nil {
        return (nil, err)
    }
    b = b.extend(s.init_block)
    return (b, nil)
}

export function (mutable s: &SHAKE).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < MARSHALED_SIZE {
        return errors::new("sha3: invalid hash state")
    }
    {
        let err = s.d.unmarshal_binary(b[..<MARSHALED_SIZE])
        if err != nil {
            return err
        }
    }
    s.init_block = bytes::clone(b[MARSHALED_SIZE..])
    return nil
}

//go:linkname new_shake128 crypto/internal/fips140/sha3.NewShake128
// new_shake128 creates a new SHAKE128 XOF.
export function new_shake128() -> &SHAKE {
    return &SHAKE { d: Digest { rate: RATE_K256, output_len: 32, dsbyte: DSBYTE_SHAKE } }
}

//go:linkname new_shake256 crypto/internal/fips140/sha3.NewShake256
// new_shake256 creates a new SHAKE256 XOF.
export function new_shake256() -> &SHAKE {
    return &SHAKE { d: Digest { rate: RATE_K512, output_len: 64, dsbyte: DSBYTE_SHAKE } }
}

//go:linkname new_c_shake128 crypto/internal/fips140/sha3.NewCShake128
// new_c_shake128 creates a new cSHAKE128 XOF.
// N is used to define functions based on cSHAKE, it can be empty when plain
// cSHAKE is desired. S is a customization byte string used for domain
// separation. When N and S are both empty, this is equivalent to NewShake128.
export function new_c_shake128(n: [byte], s: [byte]) -> &SHAKE {
    let c = &SHAKE {}
    return new_c_shake128_inner(c, n, s)
}

//go:linkname new_c_shake128_inner crypto/internal/fips140/sha3.newCShake128
function new_c_shake128_inner(mutable c: &SHAKE, n: [byte], s: [byte]) -> &SHAKE {
    if n.length() == 0 and s.length() == 0 {
        *c = *new_shake128()
        return c
    }
    return new_c_shake(c, n, s, RATE_K256, 32, DSBYTE_C_SHAKE)
}

//go:linkname new_c_shake256 crypto/internal/fips140/sha3.NewCShake256
// new_c_shake256 creates a new cSHAKE256 XOF.
// N is used to define functions based on cSHAKE, it can be empty when plain
// cSHAKE is desired. S is a customization byte string used for domain
// separation. When N and S are both empty, this is equivalent to NewShake256.
export function new_c_shake256(n: [byte], s: [byte]) -> &SHAKE {
    let c = &SHAKE {}
    return new_c_shake256_inner(c, n, s)
}

//go:linkname new_c_shake256_inner crypto/internal/fips140/sha3.newCShake256
function new_c_shake256_inner(mutable c: &SHAKE, n: [byte], s: [byte]) -> &SHAKE {
    if n.length() == 0 and s.length() == 0 {
        *c = *new_shake256()
        return c
    }
    return new_c_shake(c, n, s, RATE_K512, 64, DSBYTE_C_SHAKE)
}
