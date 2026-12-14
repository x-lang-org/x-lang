// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto && linux && (amd64 || arm64) && !android && !msan

// Translated from go1.27.5 src/crypto/internal/boring/ecdh.go
module boring

import "C" as c
import errors
import runtime
import unsafe

export struct PublicKeyECDH {
    curve: string,
    key: &c::GO_EC_POINT,
    bytes_field: [byte],
}

function (k: &PublicKeyECDH).finalize() {
    c::goboringcrypto_ec_point_free(k.key)
}

export struct PrivateKeyECDH {
    curve: string,
    key: &c::GO_EC_KEY,
}

function (k: &PrivateKeyECDH).finalize() {
    c::goboringcrypto_ec_key_free(k.key)
}

export function new_public_key_ecdh(curve: string, mutable bytes: [byte]) -> (&PublicKeyECDH, Error) {
    if bytes.length() != 1 + 2 * curve_size(curve) {
        return (nil, errors::new("NewPublicKeyECDH: wrong key length"))
    }
    let (nid, err) = curve_nid(curve)
    if err != nil {
        return (nil, err)
    }
    let group = c::goboringcrypto_ec_group_new_by_curve_name(nid)
    if group == nil {
        return (nil, fail("EC_GROUP_new_by_curve_name"))
    }
    defer c::goboringcrypto_ec_group_free(group)
    let key = c::goboringcrypto_ec_point_new(group)
    if key == nil {
        return (nil, fail("EC_POINT_new"))
    }
    let ok = c::goboringcrypto_ec_point_oct2point(group, key, (*c::uint8_t)((&bytes[0]) as unsafe::Pointer), c::size_t(bytes.length()), nil) != 0
    if not ok {
        c::goboringcrypto_ec_point_free(key)
        return (nil, errors::new("point not on curve"))
    }
    let k = &PublicKeyECDH { curve: curve, key: key, bytes_field: (nil as [byte]).extend(bytes) }
    runtime::set_finalizer(k, (&PublicKeyECDH)::finalize)
    return (k, nil)
}

export function (k: &PublicKeyECDH).bytes() -> [byte] {
    return k.bytes_field
}

export function new_private_key_ecdh(curve: string, bytes: [byte]) -> (&PrivateKeyECDH, Error) {
    if bytes.length() != curve_size(curve) {
        return (nil, errors::new("NewPrivateKeyECDH: wrong key length"))
    }
    let (nid, err) = curve_nid(curve)
    if err != nil {
        return (nil, err)
    }
    let key = c::goboringcrypto_ec_key_new_by_curve_name(nid)
    if key == nil {
        return (nil, fail("EC_KEY_new_by_curve_name"))
    }
    let b = bytes_to_bn(bytes)
    let ok = b != nil and c::goboringcrypto_ec_key_set_private_key(key, b) != 0
    if b != nil {
        c::goboringcrypto_bn_free(b)
    }
    if not ok {
        c::goboringcrypto_ec_key_free(key)
        return (nil, fail("EC_KEY_set_private_key"))
    }
    let k = &PrivateKeyECDH { curve: curve, key: key }
    runtime::set_finalizer(k, (&PrivateKeyECDH)::finalize)
    return (k, nil)
}

export function (k: &PrivateKeyECDH).public_key() -> (&PublicKeyECDH, Error) {
    defer runtime::keep_alive(k)
    let group = c::goboringcrypto_ec_key_get0_group(k.key)
    if group == nil {
        return (nil, fail("EC_KEY_get0_group"))
    }
    let kbig = c::goboringcrypto_ec_key_get0_private_key(k.key)
    if kbig == nil {
        return (nil, fail("EC_KEY_get0_private_key"))
    }
    let pt = c::goboringcrypto_ec_point_new(group)
    if pt == nil {
        return (nil, fail("EC_POINT_new"))
    }
    if c::goboringcrypto_ec_point_mul(group, pt, kbig, nil, nil, nil) == 0 {
        c::goboringcrypto_ec_point_free(pt)
        return (nil, fail("EC_POINT_mul"))
    }
    let (bytes, err) = point_bytes_ecdh(k.curve, group, pt)
    if err != nil {
        c::goboringcrypto_ec_point_free(pt)
        return (nil, err)
    }
    let pub = &PublicKeyECDH { curve: k.curve, key: pt, bytes_field: bytes }
    runtime::set_finalizer(pub, (&PublicKeyECDH)::finalize)
    return (pub, nil)
}

function point_bytes_ecdh(curve: string, group: &c::GO_EC_GROUP, pt: &c::GO_EC_POINT) -> ([byte], Error) {
    let mutable out = ([byte])::with_length(1 + 2 * curve_size(curve))
    let n = c::goboringcrypto_ec_point_point2oct(group, pt, c::go_point_conversion_uncompressed, (*c::uint8_t)((&out[0]) as unsafe::Pointer), c::size_t(out.length()), nil)
    if n as integer != out.length() {
        return (nil, fail("EC_POINT_point2oct"))
    }
    return (out, nil)
}

export function ecdh(priv: &PrivateKeyECDH, pub: &PublicKeyECDH) -> ([byte], Error) {
    defer runtime::keep_alive(priv)
    defer runtime::keep_alive(pub)
    let group = c::goboringcrypto_ec_key_get0_group(priv.key)
    if group == nil {
        return (nil, fail("EC_KEY_get0_group"))
    }
    let priv_big = c::goboringcrypto_ec_key_get0_private_key(priv.key)
    if priv_big == nil {
        return (nil, fail("EC_KEY_get0_private_key"))
    }
    let pt = c::goboringcrypto_ec_point_new(group)
    if pt == nil {
        return (nil, fail("EC_POINT_new"))
    }
    defer c::goboringcrypto_ec_point_free(pt)
    if c::goboringcrypto_ec_point_mul(group, pt, nil, pub.key, priv_big, nil) == 0 {
        return (nil, fail("EC_POINT_mul"))
    }
    let (out, err) = x_coord_bytes_ecdh(priv.curve, group, pt)
    if err != nil {
        return (nil, err)
    }
    return (out, nil)
}

function x_coord_bytes_ecdh(curve: string, group: &c::GO_EC_GROUP, pt: &c::GO_EC_POINT) -> ([byte], Error) {
    let big = c::goboringcrypto_bn_new()
    defer c::goboringcrypto_bn_free(big)
    if c::goboringcrypto_ec_point_get_affine_coordinates_g_fp(group, pt, big, nil, nil) == 0 {
        return (nil, fail("EC_POINT_get_affine_coordinates_GFp"))
    }
    return big_bytes_ecdh(curve, big)
}

function big_bytes_ecdh(curve: string, big: &c::GO_BIGNUM) -> ([byte], Error) {
    let mutable out = ([byte])::with_length(curve_size(curve))
    if c::goboringcrypto_bn_bn2bin_padded((*c::uint8_t)(&out[0]), c::size_t(out.length()), big) == 0 {
        return (nil, fail("BN_bn2bin_padded"))
    }
    return (out, nil)
}

function curve_size(curve: string) -> integer {
    when curve is {
        "P-256" => {
            return 256 / 8
        }
        "P-384" => {
            return 384 / 8
        }
        "P-521" => {
            return (521 + 7) / 8
        }
        _ => {
            panic("crypto/internal/boring: unknown curve " + curve)
        }
    }
}

export function generate_key_ecdh(curve: string) -> (&PrivateKeyECDH, [byte], Error) {
    let (nid, mutable err) = curve_nid(curve)
    if err != nil {
        return (nil, nil, err)
    }
    let key = c::goboringcrypto_ec_key_new_by_curve_name(nid)
    if key == nil {
        return (nil, nil, fail("EC_KEY_new_by_curve_name"))
    }
    if c::goboringcrypto_ec_key_generate_key_fips(key) == 0 {
        c::goboringcrypto_ec_key_free(key)
        return (nil, nil, fail("EC_KEY_generate_key_fips"))
    }
    let group = c::goboringcrypto_ec_key_get0_group(key)
    if group == nil {
        c::goboringcrypto_ec_key_free(key)
        return (nil, nil, fail("EC_KEY_get0_group"))
    }
    let b = c::goboringcrypto_ec_key_get0_private_key(key)
    if b == nil {
        c::goboringcrypto_ec_key_free(key)
        return (nil, nil, fail("EC_KEY_get0_private_key"))
    }
    let mutable bytes: [byte] = nil
    (bytes, err) = big_bytes_ecdh(curve, b)
    if err != nil {
        c::goboringcrypto_ec_key_free(key)
        return (nil, nil, err)
    }
    let k = &PrivateKeyECDH { curve: curve, key: key }
    runtime::set_finalizer(k, (&PrivateKeyECDH)::finalize)
    return (k, bytes, nil)
}
