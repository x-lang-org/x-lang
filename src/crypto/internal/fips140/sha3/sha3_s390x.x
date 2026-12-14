// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/internal/fips140/sha3/sha3_s390x.go
module sha3

import crypto.internal.fips140.subtle
import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//go:linkname use_sha3 crypto/internal/fips140/sha3.useSHA3
let mutable use_sha3 = cpu::s390_x_has_sha3

function init() {
    impl::register("sha3", "CPACF", &use_sha3)
}

//go:linkname keccak_f1600 crypto/internal/fips140/sha3.keccakF1600
function keccak_f1600(a: &[byte; 200]) {
    keccak_f1600_generic(a)
}

// codes represent 7-bit KIMD/KLMD function codes as defined in
// the Principles of Operation.
type Code = uint64

// Function codes for KIMD/KLMD, from Figure 7-207.
const SHA3_224: Code = 32

const SHA3_256: Code = 33

const SHA3_384: Code = 34

const SHA3_512: Code = 35

const SHAKE_128: Code = 36

const SHAKE_256: Code = 37

const NOPAD = 0x100

// kimd is a wrapper for the 'compute intermediate message digest' instruction.
// src is absorbed into the sponge state a.
// src.length() must be a multiple of the rate for the given function code.
//go:noescape
extern function kimd(func_val: Code, a: &[byte; 200], src: [byte])

// klmd is a wrapper for the 'compute last message digest' instruction.
// src is padded and absorbed into the sponge state a.
// If the function is a SHAKE XOF, the sponge is then optionally squeezed into
// dst by first applying the permutation and then copying the output until dst
// runs out. If dst.length() is a multiple of rate (including zero), the final
// permutation is not applied. If the nopad bit of function is set and src.length()
// is zero, only squeezing is performed.
//go:noescape
extern function klmd(func_val: Code, a: &[byte; 200], dst: [byte], src: [byte])

function (mutable d: &Digest).write_inner(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if d.state != SPONGE_ABSORBING {
        panic("sha3: Write after Read")
    }
    if not use_sha3 {
        return d.write_generic(p)
    }
    n = p.length()
    if d.n > 0 {
        let x = subtle::xor_bytes(d.a[d.n..<d.rate], d.a[d.n..<d.rate], p)
        d.n += x
        p = p[x..]
    }
    if d.n == d.rate {
        kimd(SHAKE_128, &d.a, ([byte])::with_length(RATE_K256))
        d.n = 0
    }
    if p.length() >= d.rate {
        let whole_blocks = p.length() / d.rate * d.rate
        kimd(d.function(), &d.a, p[..<whole_blocks])
        p = p[whole_blocks..]
    }
    if p.length() > 0 {
        d.n += subtle::xor_bytes(d.a[d.n..<d.rate], d.a[d.n..<d.rate], p)
    }
    return (n, err)
}

function (mutable d: &Digest).sum_inner(b: [byte]) -> [byte] {
    if d.state != SPONGE_ABSORBING {
        panic("sha3: Sum after Read")
    }
    if not use_sha3 or (d.dsbyte != DSBYTE_SHA3 and d.dsbyte != DSBYTE_SHAKE) {
        return d.sum_generic(b)
    }
    let mutable a = d.a
    let buf = ([byte])::with_length_and_capacity(d.n, RATE_K256)
    let func_val = d.function()
    when func_val is {
        SHA3_224 | SHA3_256 | SHA3_384 | SHA3_512 => {
            klmd(func_val, &a, nil, buf)
            return b.extend(a[..<d.output_len])
        }
        SHAKE_128 | SHAKE_256 => {
            let h = ([byte])::with_length_and_capacity(d.output_len, 64)
            klmd(func_val, &a, h, buf)
            return b.extend(h)
        }
        _ => {
            panic("sha3: unknown function")
        }
    }
}

function (mutable d: &Digest).read(mutable out: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if not use_sha3 or d.dsbyte != DSBYTE_SHAKE {
        return d.read_generic(out)
    }
    n = out.length()
    if d.state == SPONGE_ABSORBING {
        d.state = SPONGE_SQUEEZING
        let buf = ([byte])::with_length_and_capacity(d.n, RATE_K256)
        klmd(d.function(), &d.a, out, buf)
    } else {
        if d.n < d.rate {
            let x = out.copy_from(d.a[d.n..<d.rate])
            d.n += x
            out = out[x..]
        }
        if out.length() == 0 {
            return (n, err)
        }
        klmd(d.function() | NOPAD, &d.a, out, nil)
    }
    if out.length() % d.rate == 0 {
        d.n = d.rate
    } else {
        d.n = out.length() % d.rate
    }
    return (n, err)
}

function (d: &Digest).function() -> Code {
    when d.rate is {
        RATE_K256 => {
            return SHAKE_128
        }
        RATE_K448 => {
            return SHA3_224
        }
        RATE_K512 => {
            if d.dsbyte == DSBYTE_SHA3 {
                return SHA3_256
            } else {
                return SHAKE_256
            }
        }
        RATE_K768 => {
            return SHA3_384
        }
        RATE_K1024 => {
            return SHA3_512
        }
        _ => {
            panic("invalid rate")
        }
    }
}
