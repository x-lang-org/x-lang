// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/hpke/aead.go
module hpke

import crypto.cipher
import errors
import fmt
import "golang.org/x/crypto/chacha20poly1305"

// The AEAD is one of the three components of an HPKE ciphersuite, implementing
// symmetric encryption.
export interface AEAD {
    function id() -> uint16
    private function key_size() -> integer
    private function nonce_size() -> integer
    private function aead(key: [byte]) -> (cipher::AEAD, Error)
}

// new_aead returns the AEAD implementation for the given AEAD ID.
// Applications are encouraged to use specific implementations like `aes128_gcm`
// or `cha_cha20_poly1305` instead, unless runtime agility is required.
export function new_aead(id: uint16) -> (AEAD, Error) {
    when id is {
        0x0001 => {
            return (aes128_gcm(), nil)
        }
        0x0002 => {
            return (aes256_gcm(), nil)
        }
        0x0003 => {
            return (cha_cha20_poly1305(), nil)
        }
        0xFFFF => {
            return (export_only(), nil)
        }
        _ => {
            return (nil, fmt::errorf("unsupported AEAD %04x", id))
        }
    }
}

// aes128_gcm returns an AES-128-GCM AEAD implementation.
export function aes128_gcm() -> AEAD {
    return aes128_gcm_inner
}

// aes256_gcm returns an AES-256-GCM AEAD implementation.
export function aes256_gcm() -> AEAD {
    return aes256_gcm_inner
}

// cha_cha20_poly1305 returns a ChaCha20Poly1305 AEAD implementation.
export function cha_cha20_poly1305() -> AEAD {
    return chacha20poly1305_aead
}

// export_only returns a placeholder AEAD implementation that cannot encrypt or
// decrypt, but only export secrets with `Sender.export` or `Recipient.export`.
// When this is used, `Sender.seal` and `Recipient.open` return errors.
export function export_only() -> AEAD {
    return ExportOnlyAEAD {}
}

struct Aead {
    n_k: integer,
    n_n: integer,
    new: ([byte]) -> (cipher::AEAD, Error),
    id_field: uint16,
}

let aes128_gcm_inner = &Aead { n_k: 128 / 8, n_n: 96 / 8, new: new_aesgcm, id_field: 0x0001 }

let aes256_gcm_inner = &Aead { n_k: 256 / 8, n_n: 96 / 8, new: new_aesgcm, id_field: 0x0002 }

let chacha20poly1305_aead = &Aead {
    n_k: chacha20poly1305::KEY_SIZE,
    n_n: chacha20poly1305::NONCE_SIZE,
    new: chacha20poly1305::new,
    id_field: 0x0003,
}

export function (a: &Aead).id() -> uint16 {
    return a.id_field
}

function (a: &Aead).aead(key: [byte]) -> (cipher::AEAD, Error) {
    if key.length() != a.n_k {
        return (nil, errors::new("invalid key size"))
    }
    return a.new(key)
}

function (a: &Aead).key_size() -> integer {
    return a.n_k
}

function (a: &Aead).nonce_size() -> integer {
    return a.n_n
}

struct ExportOnlyAEAD {}

export function (ExportOnlyAEAD).id() -> uint16 {
    return 0xFFFF
}

function (ExportOnlyAEAD).aead(key: [byte]) -> (cipher::AEAD, Error) {
    return (nil, nil)
}

function (ExportOnlyAEAD).key_size() -> integer {
    return 0
}

function (ExportOnlyAEAD).nonce_size() -> integer {
    return 0
}
