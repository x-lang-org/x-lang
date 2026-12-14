// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto && linux && (amd64 || arm64) && !android && !msan

// Translated from go1.27.5 src/crypto/internal/boring/ecdsa.go
module boring

import "C" as c
import errors
import runtime

struct EcdsaSignature {
    export r: BigInt,
    export s: BigInt,
}

export struct PrivateKeyECDSA {
    key: &c::GO_EC_KEY,
}

function (k: &PrivateKeyECDSA).finalize() {
    c::goboringcrypto_ec_key_free(k.key)
}

export struct PublicKeyECDSA {
    key: &c::GO_EC_KEY,
}

function (k: &PublicKeyECDSA).finalize() {
    c::goboringcrypto_ec_key_free(k.key)
}

let err_unknown_curve = errors::new("boringcrypto: unknown elliptic curve")

function curve_nid(curve: string) -> (c::Int, Error) {
    when curve is {
        "P-224" => {
            return (c::go_nid_secp224r1, nil)
        }
        "P-256" => {
            return (c::go_nid_x9_62_prime256v1, nil)
        }
        "P-384" => {
            return (c::go_nid_secp384r1, nil)
        }
        "P-521" => {
            return (c::go_nid_secp521r1, nil)
        }
    }
    return (0, err_unknown_curve)
}

export function new_public_key_ecdsa(curve: string, x: BigInt, y: BigInt) -> (&PublicKeyECDSA, Error) {
    let (key, err) = new_ec_key(curve, x, y)
    if err != nil {
        return (nil, err)
    }
    let k = &PublicKeyECDSA { key: key }
    runtime::set_finalizer(k, (&PublicKeyECDSA)::finalize)
    return (k, nil)
}

function new_ec_key(curve: string, x: BigInt, y: BigInt) -> (&c::GO_EC_KEY, Error) {
    let (nid, err) = curve_nid(curve)
    if err != nil {
        return (nil, err)
    }
    let key = c::goboringcrypto_ec_key_new_by_curve_name(nid)
    if key == nil {
        return (nil, fail("EC_KEY_new_by_curve_name"))
    }
    let group = c::goboringcrypto_ec_key_get0_group(key)
    let pt = c::goboringcrypto_ec_point_new(group)
    if pt == nil {
        c::goboringcrypto_ec_key_free(key)
        return (nil, fail("EC_POINT_new"))
    }
    let bx = big_to_bn(x)
    let by = big_to_bn(y)
    let ok = bx != nil and by != nil and c::goboringcrypto_ec_point_set_affine_coordinates_g_fp(group, pt, bx, by, nil) != 0 and c::goboringcrypto_ec_key_set_public_key(key, pt) != 0
    if bx != nil {
        c::goboringcrypto_bn_free(bx)
    }
    if by != nil {
        c::goboringcrypto_bn_free(by)
    }
    c::goboringcrypto_ec_point_free(pt)
    if not ok {
        c::goboringcrypto_ec_key_free(key)
        return (nil, fail("EC_POINT_set_affine_coordinates_GFp"))
    }
    return (key, nil)
}

export function new_private_key_ecdsa(curve: string, x: BigInt, y: BigInt, d: BigInt) -> (&PrivateKeyECDSA, Error) {
    let (key, err) = new_ec_key(curve, x, y)
    if err != nil {
        return (nil, err)
    }
    let bd = big_to_bn(d)
    let ok = bd != nil and c::goboringcrypto_ec_key_set_private_key(key, bd) != 0
    if bd != nil {
        c::goboringcrypto_bn_free(bd)
    }
    if not ok {
        c::goboringcrypto_ec_key_free(key)
        return (nil, fail("EC_KEY_set_private_key"))
    }
    let k = &PrivateKeyECDSA { key: key }
    runtime::set_finalizer(k, (&PrivateKeyECDSA)::finalize)
    return (k, nil)
}

export function sign_marshal_ecdsa(priv: &PrivateKeyECDSA, hash: [byte]) -> ([byte], Error) {
    let size = c::goboringcrypto_ecdsa_size(priv.key)
    let sig = ([byte])::with_length(size)
    let mutable sig_len: c::Uint = any::zero()
    if c::goboringcrypto_ecdsa_sign(0, base(hash), c::size_t(hash.length()), base(sig), &sig_len, priv.key) == 0 {
        return (nil, fail("ECDSA_sign"))
    }
    runtime::keep_alive(priv)
    return (sig[..<sig_len], nil)
}

export function verify_ecdsa(pub: &PublicKeyECDSA, hash: [byte], sig: [byte]) -> boolean {
    let ok = c::goboringcrypto_ecdsa_verify(0, base(hash), c::size_t(hash.length()), base(sig), c::size_t(sig.length()), pub.key) != 0
    runtime::keep_alive(pub)
    return ok
}

export function generate_key_ecdsa(curve: string) -> (BigInt, BigInt, BigInt, Error) {
    let mutable err: Error = nil
    let mutable nid: any = any::zero()
    (nid, err) = curve_nid(curve)
    if err != nil {
        return (nil, nil, nil, err)
    }
    let key = c::goboringcrypto_ec_key_new_by_curve_name(nid)
    if key == nil {
        return (nil, nil, nil, fail("EC_KEY_new_by_curve_name"))
    }
    defer c::goboringcrypto_ec_key_free(key)
    if c::goboringcrypto_ec_key_generate_key_fips(key) == 0 {
        return (nil, nil, nil, fail("EC_KEY_generate_key_fips"))
    }
    let group = c::goboringcrypto_ec_key_get0_group(key)
    let pt = c::goboringcrypto_ec_key_get0_public_key(key)
    let bd = c::goboringcrypto_ec_key_get0_private_key(key)
    if pt == nil or bd == nil {
        return (nil, nil, nil, fail("EC_KEY_get0_private_key"))
    }
    let bx = c::goboringcrypto_bn_new()
    if bx == nil {
        return (nil, nil, nil, fail("BN_new"))
    }
    defer c::goboringcrypto_bn_free(bx)
    let by = c::goboringcrypto_bn_new()
    if by == nil {
        return (nil, nil, nil, fail("BN_new"))
    }
    defer c::goboringcrypto_bn_free(by)
    if c::goboringcrypto_ec_point_get_affine_coordinates_g_fp(group, pt, bx, by, nil) == 0 {
        return (nil, nil, nil, fail("EC_POINT_get_affine_coordinates_GFp"))
    }
    return (bn_to_big(bx), bn_to_big(by), bn_to_big(bd), nil)
}
