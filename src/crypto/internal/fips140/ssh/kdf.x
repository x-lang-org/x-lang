// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package ssh implements the SSH KDF as specified in RFC 4253,
// Section 7.2 and allowed by SP 800-135 Revision 1.

// Translated from go1.27.5 src/crypto/internal/fips140/ssh/kdf.go
module ssh

import crypto.internal.fips140.check as _
import hash

export struct Direction {
    iv_tag: [byte],
    key_tag: [byte],
    mac_key_tag: [byte],
}

export let mutable server_keys = Direction {}

export let mutable client_keys = Direction {}

function init() {
    server_keys = Direction { iv_tag: ['B'], key_tag: ['D'], mac_key_tag: ['F'] }
    client_keys = Direction { iv_tag: ['A'], key_tag: ['C'], mac_key_tag: ['E'] }
}

export function keys<Hash: hash::Hash>(hash: () -> Hash, d: Direction, k: [byte], h_1: [byte], session_id: [byte], iv_key_len: integer, key_len: integer, mac_key_len: integer) -> ([byte], [byte], [byte]) {
    let mutable iv_key: [byte] = nil
    let mutable key: [byte] = nil
    let mutable mac_key: [byte] = nil
    let h = hash()
    let generate_key_material = function(tag: [byte], length: integer) -> [byte] {
        let mutable key: [byte] = nil
        while key.length() < length {
            h.reset()
            h.write(k)
            h.write(h_1)
            if key.length() == 0 {
                h.write(tag)
                h.write(session_id)
            } else {
                h.write(key)
            }
            key = h.sum(key)
        }
        return key[..<length]
    }
    iv_key = generate_key_material(d.iv_tag, iv_key_len)
    key = generate_key_material(d.key_tag, key_len)
    mac_key = generate_key_material(d.mac_key_tag, mac_key_len)
    return (iv_key, key, mac_key)
}
