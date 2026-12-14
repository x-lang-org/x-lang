// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto && linux && (amd64 || arm64) && !android && !msan

// Translated from go1.27.5 src/crypto/internal/boring/hmac.go
module boring

import "C" as c
import bytes
import crypto
import hash
import runtime
import unsafe

// hash_to_md converts a hash.Hash implementation from this package
// to a BoringCrypto *C.GO_EVP_MD.
function hash_to_md(h: hash::Hash) -> &c::GO_EVP_MD {
    when h is {
        &Sha1Hash => {
            return c::goboringcrypto_evp_sha1()
        }
        &Sha224Hash => {
            return c::goboringcrypto_evp_sha224()
        }
        &Sha256Hash => {
            return c::goboringcrypto_evp_sha256()
        }
        &Sha384Hash => {
            return c::goboringcrypto_evp_sha384()
        }
        &Sha512Hash => {
            return c::goboringcrypto_evp_sha512()
        }
    }
    return nil
}

// crypto_hash_to_md converts a crypto.Hash
// to a BoringCrypto *C.GO_EVP_MD.
function crypto_hash_to_md(ch: crypto::Hash) -> &c::GO_EVP_MD {
    when ch is {
        crypto::MD5 => {
            return c::goboringcrypto_evp_md5()
        }
        crypto::MD5_SHA1 => {
            return c::goboringcrypto_evp_md5_sha1()
        }
        crypto::SHA1 => {
            return c::goboringcrypto_evp_sha1()
        }
        crypto::SHA224 => {
            return c::goboringcrypto_evp_sha224()
        }
        crypto::SHA256 => {
            return c::goboringcrypto_evp_sha256()
        }
        crypto::SHA384 => {
            return c::goboringcrypto_evp_sha384()
        }
        crypto::SHA512 => {
            return c::goboringcrypto_evp_sha512()
        }
    }
    return nil
}

// new_hmac returns a new HMAC using BoringCrypto.
// The function h must return a hash implemented by
// BoringCrypto (for example, h could be boring.NewSHA256).
// If h is not recognized, NewHMAC returns nil.
export function new_hmac(h: () -> hash::Hash, key: [byte]) -> hash::Hash {
    let ch = h()
    let md = hash_to_md(ch)
    if md == nil {
        return nil
    }
    let hkey = bytes::clone(key)
    let mutable hmac = &BoringHMAC { md: md, size_field: ch.size(), block_size_field: ch.block_size(), key: hkey }
    hmac.reset()
    return hmac
}

struct BoringHMAC {
    md: &c::GO_EVP_MD,
    ctx: c::GO_HMAC_CTX,
    ctx2: c::GO_HMAC_CTX,
    size_field: integer,
    block_size_field: integer,
    key: [byte],
    sum_field: [byte],
    need_cleanup: boolean,
}

export function (mutable h: &BoringHMAC).reset() {
    if h.need_cleanup {
        c::goboringcrypto_hmac_ctx_cleanup(&h.ctx)
    } else {
        h.need_cleanup = true
        runtime::set_finalizer(h, (&BoringHMAC)::finalize)
    }
    c::goboringcrypto_hmac_ctx_init(&h.ctx)
    if c::goboringcrypto_hmac_init(&h.ctx, base(h.key) as unsafe::Pointer, c::int_val(h.key.length()), h.md) == 0 {
        panic("boringcrypto: HMAC_Init failed")
    }
    if c::goboringcrypto_hmac_size(&h.ctx) as integer != h.size_field {
        println("boringcrypto: HMAC size:", c::goboringcrypto_hmac_size(&h.ctx), "!=", h.size_field)
        panic("boringcrypto: HMAC size mismatch")
    }
    runtime::keep_alive(h)
    h.sum_field = nil
}

function (mutable h: &BoringHMAC).finalize() {
    c::goboringcrypto_hmac_ctx_cleanup(&h.ctx)
}

export function (mutable h: &BoringHMAC).write(mutable p: [byte]) -> (integer, Error) {
    if p.length() > 0 {
        c::goboringcrypto_hmac_update(&h.ctx, (*c::uint8_t)((&p[0]) as unsafe::Pointer), c::size_t(p.length()))
    }
    runtime::keep_alive(h)
    return (p.length(), nil)
}

export function (h: &BoringHMAC).size() -> integer {
    return h.size_field
}

export function (h: &BoringHMAC).block_size() -> integer {
    return h.block_size_field
}

export function (mutable h: &BoringHMAC).sum(in: [byte]) -> [byte] {
    if h.sum_field == nil {
        let size = h.size()
        h.sum_field = ([byte])::with_length(size)
    }
    c::goboringcrypto_hmac_ctx_init(&h.ctx2)
    if c::goboringcrypto_hmac_ctx_copy_ex(&h.ctx2, &h.ctx) == 0 {
        panic("boringcrypto: HMAC_CTX_copy_ex failed")
    }
    c::goboringcrypto_hmac_final(&h.ctx2, (*c::uint8_t)((&h.sum_field[0]) as unsafe::Pointer), nil)
    c::goboringcrypto_hmac_ctx_cleanup(&h.ctx2)
    return in.extend(h.sum_field)
}
