// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/hpke/kdf.go
module hpke

import crypto.hkdf
import crypto.sha256
import crypto.sha3
import crypto.sha512
import errors
import fmt
import hash
import internal.byteorder

// The KDF is one of the three components of an HPKE ciphersuite, implementing
// key derivation.
export interface KDF {
    function id() -> uint16
    private function one_stage() -> boolean
    private function size() -> integer
    private function labeled_derive(suite_id: [byte], input_key: [byte], label: string, context: [byte], length: uint16) -> ([byte], Error)
    private function labeled_extract(suite_id: [byte], salt: [byte], label: string, input_key: [byte]) -> ([byte], Error)
    private function labeled_expand(suite_id: [byte], random_key: [byte], label: string, info: [byte], length: uint16) -> ([byte], Error)
}

// new_kdf returns the KDF implementation for the given KDF ID.
// Applications are encouraged to use specific implementations like `hkdfsha256`
// instead, unless runtime agility is required.
export function new_kdf(id: uint16) -> (KDF, Error) {
    when id is {
        0x0001 => {
            return (hkdfsha256(), nil)
        }
        0x0002 => {
            return (hkdfsha384(), nil)
        }
        0x0003 => {
            return (hkdfsha512(), nil)
        }
        0x0010 => {
            return (shake128(), nil)
        }
        0x0011 => {
            return (shake256(), nil)
        }
        _ => {
            return (nil, fmt::errorf("unsupported KDF %04x", id))
        }
    }
}

// hkdfsha256 returns an HKDF-SHA256 KDF implementation.
export function hkdfsha256() -> KDF {
    return hkdf_sha256
}

// hkdfsha384 returns an HKDF-SHA384 KDF implementation.
export function hkdfsha384() -> KDF {
    return hkdf_sha384
}

// hkdfsha512 returns an HKDF-SHA512 KDF implementation.
export function hkdfsha512() -> KDF {
    return hkdf_sha512
}

struct HkdfKDF {
    hash: () -> hash::Hash,
    id_field: uint16,
    n_h: integer,
}

let hkdf_sha256 = &HkdfKDF { hash: sha256::new, id_field: 0x0001, n_h: sha256::SIZE }

let hkdf_sha384 = &HkdfKDF { hash: sha512::new384, id_field: 0x0002, n_h: sha512::SIZE384 }

let hkdf_sha512 = &HkdfKDF { hash: sha512::new, id_field: 0x0003, n_h: sha512::SIZE }

export function (kdf: &HkdfKDF).id() -> uint16 {
    return kdf.id_field
}

function (kdf: &HkdfKDF).size() -> integer {
    return kdf.n_h
}

function (kdf: &HkdfKDF).one_stage() -> boolean {
    return false
}

function (kdf: &HkdfKDF).labeled_derive(_: [byte], _: [byte], _: string, _: [byte], _: uint16) -> ([byte], Error) {
    return (nil, errors::new("hpke: internal error: labeledDerive called on two-stage KDF"))
}

function (kdf: &HkdfKDF).labeled_extract(suite_id: [byte], salt: [byte], label: string, input_key: [byte]) -> ([byte], Error) {
    let mutable labeled_ikm = ([byte])::with_capacity(7 + suite_id.length() + label.length() + input_key.length())
    labeled_ikm = labeled_ikm.extend("HPKE-v1" as [byte])
    labeled_ikm = labeled_ikm.extend(suite_id)
    labeled_ikm = labeled_ikm.extend(label)
    labeled_ikm = labeled_ikm.extend(input_key)
    return hkdf::extract(kdf.hash, labeled_ikm, salt)
}

function (kdf: &HkdfKDF).labeled_expand(suite_id: [byte], random_key: [byte], label: string, info: [byte], length: uint16) -> ([byte], Error) {
    let mutable labeled_info = ([byte])::with_capacity(2 + 7 + suite_id.length() + label.length() + info.length())
    labeled_info = byteorder::be_append_uint16(labeled_info, length)
    labeled_info = labeled_info.extend("HPKE-v1" as [byte])
    labeled_info = labeled_info.extend(suite_id)
    labeled_info = labeled_info.extend(label)
    labeled_info = labeled_info.extend(info)
    return hkdf::expand(kdf.hash, random_key, labeled_info as string, length as integer)
}

// shake128 returns a SHAKE128 KDF implementation.
export function shake128() -> KDF {
    return shake128_kdf
}

// shake256 returns a SHAKE256 KDF implementation.
export function shake256() -> KDF {
    return shake256_kdf
}

struct ShakeKDF {
    hash: () -> &sha3::SHAKE,
    id_field: uint16,
    n_h: integer,
}

let shake128_kdf = &ShakeKDF { hash: sha3::new_shake128, id_field: 0x0010, n_h: 32 }

let shake256_kdf = &ShakeKDF { hash: sha3::new_shake256, id_field: 0x0011, n_h: 64 }

export function (kdf: &ShakeKDF).id() -> uint16 {
    return kdf.id_field
}

function (kdf: &ShakeKDF).size() -> integer {
    return kdf.n_h
}

function (kdf: &ShakeKDF).one_stage() -> boolean {
    return true
}

function (kdf: &ShakeKDF).labeled_derive(suite_id: [byte], input_key: [byte], label: string, context: [byte], length: uint16) -> ([byte], Error) {
    let mutable h = kdf.hash()
    h.write(input_key)
    h.write("HPKE-v1" as [byte])
    h.write(suite_id)
    h.write([(label.length() >> 8) as byte, label.length() as byte])
    h.write(label as [byte])
    h.write([(length >> 8) as byte, length as byte])
    h.write(context)
    let out = ([byte])::with_length(length)
    h.read(out)
    return (out, nil)
}

function (kdf: &ShakeKDF).labeled_extract(_: [byte], _: [byte], _: string, _: [byte]) -> ([byte], Error) {
    return (nil, errors::new("hpke: internal error: labeledExtract called on one-stage KDF"))
}

function (kdf: &ShakeKDF).labeled_expand(_: [byte], _: [byte], _: string, _: [byte], _: uint16) -> ([byte], Error) {
    return (nil, errors::new("hpke: internal error: labeledExpand called on one-stage KDF"))
}
