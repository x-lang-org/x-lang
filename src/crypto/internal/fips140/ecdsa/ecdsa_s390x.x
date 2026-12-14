// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/internal/fips140/ecdsa/ecdsa_s390x.go
module ecdsa

import crypto.internal.fips140.bigmod
import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import errors
import unsafe as _

// kdsa invokes the "compute digital signature authentication"
// instruction with the given function code and 4096 byte
// parameter block.
// The return value corresponds to the condition code set by the
// instruction. Interrupted invocations are handled by the
// function.
//go:noescape
extern function kdsa(fc: uint64, params: &[byte; 4096]) -> uint64

//go:linkname supports_kdsa crypto/internal/fips140/ecdsa.supportsKDSA
let mutable supports_kdsa = cpu::s390_x_has_ecdsa

function init() {
    impl::register("ecdsa", "CPACF", &supports_kdsa)
}

//go:linkname can_use_kdsa crypto/internal/fips140/ecdsa.canUseKDSA
// can_use_kdsa checks if KDSA instruction is available, and if it is, it checks
// the name of the curve to see if it matches the curves supported(P-256, P-384, P-521).
// Then, based on the curve name, a function code and a block size will be assigned.
// If KDSA instruction is not available or if the curve is not supported, canUseKDSA
// will set ok to false.
function can_use_kdsa(c: CurveID) -> (uint64, integer, boolean) {
    if not supports_kdsa {
        return (0, 0, false)
    }
    when c is {
        P256 => {
            return (1, 32, true)
        }
        P384 => {
            return (2, 48, true)
        }
        P521 => {
            return (3, 80, true)
        }
    }
    return (0, 0, false)
}

function hash_to_bytes<P: Point<P>>(c: &Curve<P>, hash: [byte]) -> [byte] {
    let mutable e = bigmod::new_nat()
    hash_to_nat(c, e, hash)
    return e.bytes(c.n)
}

// random_scalar is a copy of `random_point` that doesn't call ScalarBaseMult.
function random_scalar<P: Point<P>>(mutable c: &Curve<P>, generate: ([byte]) -> Error) -> (&bigmod::Nat, Error) {
    loop {
        let mutable b = ([byte])::with_length(c.n.size())
        {
            let err = generate(b)
            if err != nil {
                return (nil, err)
            }
        }
        {
            let excess = b.length() * 8 - c.n.bit_len()
            if excess > 0 {
                if c.curve != P521 {
                    panic("ecdsa: internal error: unexpectedly masking off bits")
                }
                b = right_shift(b, excess)
            }
        }
        {
            let (mutable k, err) = bigmod::new_nat().set_bytes(b, c.n)
            if err == nil and k.is_zero() == 0 {
                return (k, nil)
            }
        }
    }
}

//go:linkname append_block crypto/internal/fips140/ecdsa.appendBlock
function append_block(mutable p: [byte], blocksize: integer, b: [byte]) -> [byte] {
    if b.length() > blocksize {
        panic("ecdsa: internal error: appendBlock input larger than block")
    }
    let padding = blocksize - b.length()
    p = p.extend(([byte])::with_length(padding))
    return p.extend(b)
}

//go:linkname trim_block crypto/internal/fips140/ecdsa.trimBlock
function trim_block(p: [byte], size: integer) -> ([byte], Error) {
    for b in p[..<p.length() - size] {
        if b != 0 {
            return (nil, errors::new("ecdsa: internal error: KDSA produced invalid signature"))
        }
    }
    return (p[p.length() - size..], nil)
}

function sign_inner<P: Point<P>>(mutable c: &Curve<P>, priv: &PrivateKey, mutable drbg: &HmacDRBG, hash: [byte]) -> (&Signature, Error) {
    let (function_code, block_size, ok) = can_use_kdsa(c.curve)
    if not ok {
        return sign_generic(c, priv, drbg, hash)
    }
    loop {
        let (mutable k, err) = random_scalar(c, function(b: [byte]) -> Error {
            drbg.generate(b)
            return nil
        })
        if err != nil {
            return (nil, err)
        }
        let mutable params: [byte; 4096] = ([byte; 4096])::zero()
        let mutable p = params[..<2 * block_size]
        p = append_block(p, block_size, hash_to_bytes(c, hash))
        p = append_block(p, block_size, priv.d)
        p = append_block(p, block_size, k.bytes(c.n))
        when kdsa(function_code + 136, &params) is {
            0 => {
                let element_size = (c.n.bit_len() + 7) / 8
                let (r, mutable err) = trim_block(params[..<block_size], element_size)
                if err != nil {
                    return (nil, err)
                }
                let mutable s: [byte] = nil
                (s, err) = trim_block(params[block_size..<2 * block_size], element_size)
                if err != nil {
                    return (nil, err)
                }
                return (&Signature { r: r, s: s }, nil)
            }
            1 => {
                return (nil, errors::new("zero parameter"))
            }
            2 => {
                continue
            }
        }
    }
}

function verify_inner<P: Point<P>>(c: &Curve<P>, pub: &PublicKey, hash: [byte], sig: &Signature) -> Error {
    let (function_code, block_size, ok) = can_use_kdsa(c.curve)
    if not ok {
        return verify_generic(c, pub, hash, sig)
    }
    let r = sig.r
    let s = sig.s
    if r.length() > block_size or s.length() > block_size {
        return errors::new("invalid signature")
    }
    let mutable params: [byte; 4096] = ([byte; 4096])::zero()
    let mutable p = params[..<0]
    p = append_block(p, block_size, r)
    p = append_block(p, block_size, s)
    p = append_block(p, block_size, hash_to_bytes(c, hash))
    p = append_block(p, block_size, pub.q[1..<1 + pub.q.length() / 2])
    p = append_block(p, block_size, pub.q[1 + pub.q.length() / 2..])
    if kdsa(function_code, &params) != 0 {
        return errors::new("invalid signature")
    }
    return nil
}
