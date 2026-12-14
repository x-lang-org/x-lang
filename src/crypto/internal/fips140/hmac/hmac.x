// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package hmac implements HMAC according to [FIPS 198-1].
//
// [FIPS 198-1]: https://doi.org/10.6028/NIST.FIPS.198-1

// Translated from go1.27.5 src/crypto/internal/fips140/hmac/hmac.go
module hmac

import crypto.internal.fips140
import crypto.internal.fips140.sha256
import crypto.internal.fips140.sha3
import crypto.internal.fips140.sha512
import errors
import hash

// Marshalable is the combination of encoding.BinaryMarshaler and
// encoding.BinaryUnmarshaler. Their method definitions are repeated here to
// avoid a dependency on the encoding package.
interface Marshalable {
    function marshal_binary() -> ([byte], Error)
    function unmarshal_binary(_: [byte]) -> Error
}

export struct HMAC {
    opad: [byte],
    ipad: [byte],
    outer: hash::Hash,
    inner: hash::Hash,
    marshaled: boolean,
    for_hkdf: boolean,
    key_len: integer,
}

export function (h: &HMAC).sum(mutable in: [byte]) -> [byte] {
    if h.key_len < 112 / 8 and not h.for_hkdf {
        fips140::record_non_approved()
    }
    when h.inner is {
        &sha256::Digest | &sha512::Digest | &sha3::Digest => {
        }
        _ => {
            fips140::record_non_approved()
        }
    }
    let orig_len = in.length()
    in = h.inner.sum(in)
    if h.marshaled {
        {
            let err = (assert_as<Marshalable>(h.outer)).unmarshal_binary(h.opad)
            if err != nil {
                panic(err)
            }
        }
    } else {
        h.outer.reset()
        h.outer.write(h.opad)
    }
    h.outer.write(in[orig_len..])
    return h.outer.sum(in[..<orig_len])
}

export function (h: &HMAC).write(p: [byte]) -> (integer, Error) {
    return h.inner.write(p)
}

export function (h: &HMAC).size() -> integer {
    return h.outer.size()
}

export function (h: &HMAC).block_size() -> integer {
    return h.inner.block_size()
}

export function (mutable h: &HMAC).reset() {
    if h.marshaled {
        {
            let err = (assert_as<Marshalable>(h.inner)).unmarshal_binary(h.ipad)
            if err != nil {
                panic(err)
            }
        }
        return
    }
    h.inner.reset()
    h.inner.write(h.ipad)
    let (marshalable_inner, inner_ok) = try_as<Marshalable>(h.inner)
    if not inner_ok {
        return
    }
    let (marshalable_outer, outer_ok) = try_as<Marshalable>(h.outer)
    if not outer_ok {
        return
    }
    let (imarshal, mutable err) = marshalable_inner.marshal_binary()
    if err != nil {
        return
    }
    h.outer.reset()
    h.outer.write(h.opad)
    let mutable omarshal: [byte] = nil
    (omarshal, err) = marshalable_outer.marshal_binary()
    if err != nil {
        return
    }
    h.ipad = imarshal
    h.opad = omarshal
    h.marshaled = true
}

struct ErrCloneUnsupported {}

export function (e: ErrCloneUnsupported).error() -> string {
    return "crypto/hmac: hash does not support hash.Cloner"
}

export function (e: ErrCloneUnsupported).unwrap() -> Error {
    return errors::err_unsupported
}

// HMAC.clone implements `hash::Cloner` if the underlying hash does.
// Otherwise, it returns an error wrapping `errors::err_unsupported`.
export function (h: &HMAC).clone() -> (hash::Cloner, Error) {
    let mutable r = *h
    let (ic, mutable ok) = try_as<hash::Cloner>(h.inner)
    if not ok {
        return (nil, ErrCloneUnsupported {})
    }
    let mutable oc: hash::Cloner = nil
    (oc, ok) = try_as<hash::Cloner>(h.outer)
    if not ok {
        return (nil, ErrCloneUnsupported {})
    }
    let mutable err: Error = nil
    (r.inner, err) = ic.clone()
    if err != nil {
        return (nil, ErrCloneUnsupported {})
    }
    (r.outer, err) = oc.clone()
    if err != nil {
        return (nil, ErrCloneUnsupported {})
    }
    return (&r, nil)
}

// new returns a new HMAC hash using the given `hash::Hash` type and key.
export function new<H: hash::Hash>(h: () -> H, mutable key: [byte]) -> &HMAC {
    let mutable hm = &HMAC { key_len: key.length() }
    hm.outer = h()
    hm.inner = h()
    let mutable unique = true
    function() {
        defer function() {
            _ = recover()
        }()
        if hm.outer == hm.inner {
            unique = false
        }
    }()
    if not unique {
        panic("crypto/hmac: hash generation function does not produce unique values")
    }
    let blocksize = hm.inner.block_size()
    hm.ipad = ([byte])::with_length(blocksize)
    hm.opad = ([byte])::with_length(blocksize)
    if key.length() > blocksize {
        hm.outer.write(key)
        key = hm.outer.sum(nil)
    }
    hm.ipad.copy_from(key)
    hm.opad.copy_from(key)
    for i in 0..<hm.ipad.length() {
        hm.ipad[i] ^= 0x36
    }
    for i in 0..<hm.opad.length() {
        hm.opad[i] ^= 0x5c
    }
    hm.inner.write(hm.ipad)
    return hm
}

// mark_as_used_in_kdf records that this HMAC instance is used as part of a KDF.
export function mark_as_used_in_kdf(mutable h: &HMAC) {
    h.for_hkdf = true
}
