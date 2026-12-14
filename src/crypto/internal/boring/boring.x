// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto && linux && (amd64 || arm64) && !android && !msan

// Translated from go1.27.5 src/crypto/internal/boring/boring.go
module boring

import "C" as c
import crypto.internal.boring.sig
import crypto.internal.boring.syso as _
import crypto.internal.fips140
import internal.stringslite
import math.bits
import unsafe

const AVAILABLE = true

function init() {
    c::goboringcrypto_boringssl_bcm_power_on_self_test()
    if c::goboringcrypto_fips_mode() != 1 {
        panic("boringcrypto: not in FIPS mode")
    }
    sig::boring_crypto()
}

function init() {
    if fips140::enabled {
        panic("boringcrypto: cannot use GODEBUG=fips140 with GOEXPERIMENT=boringcrypto")
    }
}

// unreachable marks code that should be unreachable
// when BoringCrypto is in use. It panics.
export function unreachable() {
    panic("boringcrypto: invalid code execution")
}

// provided by runtime to avoid os import.
extern function runtime_arg0() -> string

// unreachable_except_tests marks code that should be unreachable
// when BoringCrypto is in use. It panics.
export function unreachable_except_tests() {
    let name = runtime_arg0()
    if not stringslite::has_suffix(name, "_test") and not stringslite::has_suffix(name, ".test") {
        println("boringcrypto: unexpected code execution in", name)
        panic("boringcrypto: invalid code execution")
    }
}

type Fail = string

export function (e: Fail).error() -> string {
    return "boringcrypto: " + (e as string) + " failed"
}

function wbase(mutable b: BigInt) -> &c::Uint8_t {
    if b.length() == 0 {
        return nil
    }
    return (*c::uint8_t)((&b[0]) as unsafe::Pointer)
}

const WORD_BYTES = bits::UINT_SIZE / 8

function big_to_bn(x: BigInt) -> &c::GO_BIGNUM {
    return c::goboringcrypto_bn_le2bn(wbase(x), c::size_t(x.length() * WORD_BYTES), nil)
}

function bytes_to_bn(mutable x: [byte]) -> &c::GO_BIGNUM {
    return c::goboringcrypto_bn_bin2bn((*c::uint8_t)(&x[0]), c::size_t(x.length()), nil)
}

function bn_to_big(bn: &c::GO_BIGNUM) -> BigInt {
    let x = make(big_int, (c::goboringcrypto_bn_num_bytes(bn) + word_bytes - 1) / word_bytes)
    if c::goboringcrypto_bn_bn2le_padded(wbase(x), c::size_t(x.length() * WORD_BYTES), bn) == 0 {
        panic("boringcrypto: bignum conversion failed")
    }
    return x
}

function big_to_bn_inner(mutable bnp: &&c::GO_BIGNUM, b: BigInt) -> boolean {
    if *bnp != nil {
        c::goboringcrypto_bn_free(*bnp)
        *bnp = nil
    }
    if b == nil {
        return true
    }
    let bn = big_to_bn(b)
    if bn == nil {
        return false
    }
    *bnp = bn
    return true
}

// noescape hides a pointer from escape analysis.  noescape is
// the identity function but escape analysis doesn't think the
// output depends on the input.  noescape is inlined and currently
// compiles down to zero instructions.
// USE CAREFULLY!
//go:nosplit
function noescape(p: unsafe::Pointer) -> unsafe::Pointer {
    let x = p as uintptr
    return (x ^ 0) as unsafe::Pointer
}

let mutable zero: byte = 0

// addr converts p to its base addr, including a noescape along the way.
// If p is nil, addr returns a non-nil pointer, so that the result can always
// be dereferenced.
//go:nosplit
function addr(mutable p: [byte]) -> &byte {
    if p.length() == 0 {
        return &zero
    }
    return noescape((&p[0]) as unsafe::Pointer) as &byte
}
