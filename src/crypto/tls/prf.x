// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/crypto/tls/prf.x
module tls

import crypto
import crypto.hmac
import crypto.internal.fips140.tls12
import crypto.md5
import crypto.sha1
import crypto.sha256
import crypto.sha512
import errors
import fmt
import hash

type PrfFunc = ([byte], string, [byte], integer) -> [byte]

// Split a premaster secret in two as specified in RFC 4346, Section 5.
function split_pre_master_secret(secret: [byte]) -> ([byte], [byte]) {
    let mutable s1: [byte] = nil
    let mutable s2: [byte] = nil
    s1 = secret[0..<(secret.length() + 1) / 2]
    s2 = secret[secret.length() / 2..]
    return (s1, s2)
}

// p_hash implements the P_hash function, as defined in RFC 4346, Section 5.
function p_hash(result: [byte], secret: [byte], seed: [byte], hash: () -> hash::Hash) {
    let h = hmac::new(hash, secret)
    h.write(seed)
    let mutable a = h.sum(nil)
    let mutable j = 0
    while j < result.length() {
        h.reset()
        h.write(a)
        h.write(seed)
        let b = h.sum(nil)
        result[j..].copy_from(b)
        j += b.length()
        h.reset()
        h.write(a)
        a = h.sum(nil)
    }
}

// prf10 implements the TLS 1.0 pseudo-random function, as defined in RFC 2246, Section 5.
function prf10(secret: [byte], label: string, seed: [byte], key_len: integer) -> [byte] {
    let mutable result = ([byte])::with_length(key_len)
    let hash_sha1 = sha1::new
    let hash_md5 = md5::new
    let label_and_seed = ([byte])::with_length(label.length() + seed.length())
    label_and_seed.copy_from(label)
    label_and_seed[label.length()..].copy_from(seed)
    let (s1, s2) = split_pre_master_secret(secret)
    p_hash(result, s1, label_and_seed, hash_md5)
    let result2 = ([byte])::with_length(result.length())
    p_hash(result2, s2, label_and_seed, hash_sha1)
    for (i, b) in result2 {
        result[i] ^= b
    }
    return result
}

// prf12 implements the TLS 1.2 pseudo-random function, as defined in RFC 5246, Section 5.
function prf12(hash_func: () -> hash::Hash) -> PrfFunc {
    return function(secret: [byte], label: string, seed: [byte], key_len: integer) -> [byte] {
        return tls12::prf(hash_func, secret, label, seed, key_len)
    }
}

const MASTER_SECRET_LENGTH = 48

const FINISHED_VERIFY_LENGTH = 12

const MASTER_SECRET_LABEL = "master secret"

const EXTENDED_MASTER_SECRET_LABEL = "extended master secret"

const KEY_EXPANSION_LABEL = "key expansion"

const CLIENT_FINISHED_LABEL = "client finished"

const SERVER_FINISHED_LABEL = "server finished"

function prf_and_hash_for_version(version: uint16, suite: &CipherSuite_inner) -> (PrfFunc, crypto::Hash) {
    when version is {
        VERSION_TLS10 | VERSION_TLS11 => {
            return (prf10, 0 as crypto::Hash)
        }
        VERSION_TLS12 => {
            if suite.flags & SUITE_SHA384 != 0 {
                return (prf12(sha512::new384), crypto::SHA384)
            }
            return (prf12(sha256::new), crypto::SHA256)
        }
        _ => {
            panic("unknown version")
        }
    }
}

function prf_for_version(version: uint16, suite: &CipherSuite_inner) -> PrfFunc {
    let (prf, _) = prf_and_hash_for_version(version, suite)
    return prf
}

// master_from_pre_master_secret generates the master secret from the pre-master
// secret. See RFC 5246, Section 8.1.
function master_from_pre_master_secret(version: uint16, suite: &CipherSuite_inner, pre_master_secret: [byte], client_random: [byte], server_random: [byte]) -> [byte] {
    let mutable seed = ([byte])::with_capacity(client_random.length() + server_random.length())
    seed = seed.extend(client_random)
    seed = seed.extend(server_random)
    return prf_for_version(version, suite)(pre_master_secret, MASTER_SECRET_LABEL, seed, MASTER_SECRET_LENGTH)
}

// ext_master_from_pre_master_secret generates the extended master secret from the
// pre-master secret. See RFC 7627.
function ext_master_from_pre_master_secret(version: uint16, suite: &CipherSuite_inner, pre_master_secret: [byte], transcript: [byte]) -> [byte] {
    let (prf, hash) = prf_and_hash_for_version(version, suite)
    if version == VERSION_TLS12 {
        return tls12::master_secret(hash.new, pre_master_secret, transcript)
    }
    return prf(pre_master_secret, EXTENDED_MASTER_SECRET_LABEL, transcript, MASTER_SECRET_LENGTH)
}

// keys_from_master_secret generates the connection keys from the master
// secret, given the lengths of the MAC key, cipher key and IV, as defined in
// RFC 2246, Section 6.3.
function keys_from_master_secret(version: uint16, suite: &CipherSuite_inner, master_secret: [byte], client_random: [byte], server_random: [byte], mac_len: integer, key_len: integer, iv_len: integer) -> ([byte], [byte], [byte], [byte], [byte], [byte]) {
    let mutable client_mac: [byte] = nil
    let mutable server_mac: [byte] = nil
    let mutable client_key: [byte] = nil
    let mutable server_key: [byte] = nil
    let mutable client_iv: [byte] = nil
    let mutable server_iv: [byte] = nil
    let mutable seed = ([byte])::with_capacity(server_random.length() + client_random.length())
    seed = seed.extend(server_random)
    seed = seed.extend(client_random)
    let n = 2 * mac_len + 2 * key_len + 2 * iv_len
    let mutable key_material = prf_for_version(version, suite)(master_secret, KEY_EXPANSION_LABEL, seed, n)
    client_mac = key_material[..<mac_len]
    key_material = key_material[mac_len..]
    server_mac = key_material[..<mac_len]
    key_material = key_material[mac_len..]
    client_key = key_material[..<key_len]
    key_material = key_material[key_len..]
    server_key = key_material[..<key_len]
    key_material = key_material[key_len..]
    client_iv = key_material[..<iv_len]
    key_material = key_material[iv_len..]
    server_iv = key_material[..<iv_len]
    return (client_mac, server_mac, client_key, server_key, client_iv, server_iv)
}

function new_finished_hash(version: uint16, cipher_suite: &CipherSuite_inner) -> FinishedHash {
    let mutable buffer: [byte] = nil
    if version >= VERSION_TLS12 {
        buffer = ([byte])::with_length(0)
    }
    let (prf, hash) = prf_and_hash_for_version(version, cipher_suite)
    if hash != 0 {
        return FinishedHash {
            client: hash.new(),
            server: hash.new(),
            client_md5: nil,
            server_md5: nil,
            buffer: buffer,
            version: version,
            prf: prf,
        }
    }
    return FinishedHash {
        client: sha1::new(),
        server: sha1::new(),
        client_md5: md5::new(),
        server_md5: md5::new(),
        buffer: buffer,
        version: version,
        prf: prf,
    }
}

// A finishedHash calculates the hash of a set of handshake messages suitable
// for including in a Finished message.
struct FinishedHash {
    client: hash::Hash,
    server: hash::Hash,
    client_md5: hash::Hash,
    server_md5: hash::Hash,
    buffer: [byte],
    version: uint16,
    prf: PrfFunc,
}

export function (mutable h: &FinishedHash).write(msg: [byte]) -> (integer, Error) {
    h.client.write(msg)
    h.server.write(msg)
    if h.version < VERSION_TLS12 {
        h.client_md5.write(msg)
        h.server_md5.write(msg)
    }
    if h.buffer != nil {
        h.buffer = h.buffer.extend(msg)
    }
    return (msg.length(), nil)
}

export function (h: FinishedHash).sum() -> [byte] {
    if h.version >= VERSION_TLS12 {
        return h.client.sum(nil)
    }
    let mutable out = ([byte])::with_capacity(md5::SIZE + sha1::SIZE)
    out = h.client_md5.sum(out)
    return h.client.sum(out)
}

// FinishedHash.client_sum returns the contents of the verify_data member of a client's
// Finished message.
function (h: FinishedHash).client_sum(master_secret: [byte]) -> [byte] {
    return h.prf(master_secret, CLIENT_FINISHED_LABEL, h.sum(), FINISHED_VERIFY_LENGTH)
}

// FinishedHash.server_sum returns the contents of the verify_data member of a server's
// Finished message.
function (h: FinishedHash).server_sum(master_secret: [byte]) -> [byte] {
    return h.prf(master_secret, SERVER_FINISHED_LABEL, h.sum(), FINISHED_VERIFY_LENGTH)
}

// FinishedHash.hash_for_client_certificate returns the handshake messages so far, pre-hashed,
// suitable for signing by a TLS 1.0 and 1.1 client certificate.
function (h: FinishedHash).hash_for_client_certificate(sig_type: uint8) -> [byte] {
    if sig_type == SIGNATURE_ECDSA {
        return h.server.sum(nil)
    }
    return h.sum()
}

// FinishedHash.discard_handshake_buffer is called when there is no more need to
// buffer the entirety of the handshake messages.
function (mutable h: &FinishedHash).discard_handshake_buffer() {
    h.buffer = nil
}

// no_ekm_because_renegotiation is used as a value of
// ConnectionState.ekm when renegotiation is enabled and thus
// we wish to fail all key-material export requests.
function no_ekm_because_renegotiation(label: string, context: [byte], length: integer) -> ([byte], Error) {
    return (nil, errors::new("crypto/tls: ExportKeyingMaterial is unavailable when renegotiation is enabled"))
}

// no_ekm_because_no_ems is used as a value of ConnectionState.ekm when Extended
// Master Secret is not negotiated and thus we wish to fail all key-material
//export requests.
function no_ekm_because_no_ems(label: string, context: [byte], length: integer) -> ([byte], Error) {
    return (nil, errors::new("crypto/tls: ExportKeyingMaterial is unavailable when neither TLS 1.3 nor Extended Master Secret are negotiated"))
}

// ekm_from_master_secret generates exported keying material as defined in RFC 5705.
function ekm_from_master_secret(version: uint16, suite: &CipherSuite_inner, master_secret: [byte], client_random: [byte], server_random: [byte]) -> (string, [byte], integer) -> ([byte], Error) {
    return function(label: string, context: [byte], length: integer) -> ([byte], Error) {
        when label is {
            "client finished" | "server finished" | "master secret" | "key expansion" => {
                return (nil, fmt::errorf("crypto/tls: reserved ExportKeyingMaterial label: %s", label))
            }
        }
        let mutable seed_len = server_random.length() + client_random.length()
        if context != nil {
            seed_len += 2 + context.length()
        }
        let mutable seed = ([byte])::with_capacity(seed_len)
        seed = seed.extend(client_random)
        seed = seed.extend(server_random)
        if context != nil {
            if context.length() >= 1 << 16 {
                return (nil, fmt::errorf("crypto/tls: ExportKeyingMaterial context too long"))
            }
            seed = seed.appending_all([(context.length() >> 8) as byte, context.length() as byte])
            seed = seed.extend(context)
        }
        return (prf_for_version(version, suite)(master_secret, label, seed, length), nil)
    }
}
