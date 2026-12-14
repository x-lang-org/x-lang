// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/packet_protection.go
module quic

import crypto
import crypto.aes
import crypto.cipher
import crypto.sha256
import crypto.tls
import errors
import hash
import "golang.org/x/crypto/chacha20"
import "golang.org/x/crypto/chacha20poly1305"
import "golang.org/x/crypto/cryptobyte"
import "golang.org/x/crypto/hkdf"

let err_invalid_packet = errors::new("quic: invalid packet")

// HEADER_PROTECTION_SAMPLE_SIZE is the size of the ciphertext sample used for header protection.
// https://www.rfc-editor.org/rfc/rfc9001#section-5.4.2
const HEADER_PROTECTION_SAMPLE_SIZE = 16

// AEAD_OVERHEAD is the difference in size between the AEAD output and input.
// All cipher suites defined for use with QUIC have 16 bytes of overhead.
const AEAD_OVERHEAD = 16

// A headerKey applies or removes header protection.
// https://www.rfc-editor.org/rfc/rfc9001#section-5.4
struct HeaderKey {
    hp: HeaderProtection,
}

function (k: HeaderKey).is_set() -> boolean {
    return k.hp != nil
}

function (mutable k: &HeaderKey).init(suite: uint16, secret: [byte]) {
    let (h, key_size) = hash_for_suite(suite)
    let hp_key = hkdf_expand_label(h.new, secret, "quic hp", nil, key_size)
    when suite is {
        tls::TLS_AES_128_GCM_SHA256 | tls::TLS_AES_256_GCM_SHA384 => {
            let (c, err) = aes::new_cipher(hp_key)
            if err != nil {
                panic(err)
            }
            k.hp = &AesHeaderProtection { cipher: c }
        }
        tls::TLS_CHACHA20_POLY1305_SHA256 => {
            k.hp = ChaCha20HeaderProtection { key: hp_key }
        }
        _ => {
            panic("BUG: unknown cipher suite")
        }
    }
}

// HeaderKey.protect applies header protection.
// pnumOff is the offset of the packet number in the packet.
function (k: HeaderKey).protect(mutable hdr: [byte], pnum_off: integer) {
    let pnum_size = ((hdr[0] & 0x03) as integer) + 1
    let sample = hdr[pnum_off + 4..][..<HEADER_PROTECTION_SAMPLE_SIZE]
    let mask = k.hp.header_protection(sample)
    if is_long_header(hdr[0]) {
        hdr[0] ^= mask[0] & 0x0f
    } else {
        hdr[0] ^= mask[0] & 0x1f
    }
    {
        let mutable i = 0
        while i < pnum_size {
            hdr[pnum_off + i] ^= mask[1 + i]
            i += 1
        }
    }
}

// HeaderKey.unprotect removes header protection.
// pnumOff is the offset of the packet number in the packet.
// pnumMax is the largest packet number seen in the number space of this packet.
function (k: HeaderKey).unprotect(mutable pkt: [byte], pnum_off: integer, pnum_max: PacketNumber) -> ([byte], [byte], PacketNumber, Error) {
    let mutable hdr: [byte] = nil
    let mutable pay: [byte] = nil
    let mutable pnum: PacketNumber = 0
    if pkt.length() < pnum_off + 4 + HEADER_PROTECTION_SAMPLE_SIZE {
        return (nil, nil, 0, err_invalid_packet)
    }
    let mutable numpay = pkt[pnum_off..]
    let sample = numpay[4..][..<HEADER_PROTECTION_SAMPLE_SIZE]
    let mask = k.hp.header_protection(sample)
    if is_long_header(pkt[0]) {
        pkt[0] ^= mask[0] & 0x0f
    } else {
        pkt[0] ^= mask[0] & 0x1f
    }
    let pnum_len = ((pkt[0] & 0x03) as integer) + 1
    pnum = 0 as PacketNumber
    {
        let mutable i = 0
        while i < pnum_len {
            numpay[i] ^= mask[1 + i]
            pnum = (pnum << 8) | (numpay[i] as PacketNumber)
            i += 1
        }
    }
    pnum = decode_packet_number(pnum_max, pnum, pnum_len)
    hdr = pkt[..<pnum_off + pnum_len]
    pay = numpay[pnum_len..]
    return (hdr, pay, pnum, nil)
}

// HeaderProtection is the  header_protection function as defined in:
// https://www.rfc-editor.org/rfc/rfc9001#section-5.4.1
// This function takes a sample of the packet ciphertext
// and returns a 5-byte mask which will be applied to the
// protected portions of the packet header.
interface HeaderProtection {
    private function header_protection(sample: [byte]) -> [byte; 5]
}

// AES-based header protection.
// https://www.rfc-editor.org/rfc/rfc9001#section-5.4.3
struct AesHeaderProtection {
    cipher: cipher::Block,
    scratch: [byte; aes::BLOCK_SIZE],
}

function (hp: &AesHeaderProtection).header_protection(sample: [byte]) -> [byte; 5] {
    let mask: [byte; 5] = ([byte; 5])::zero()
    hp.cipher.encrypt(hp.scratch[..], sample)
    mask[..].copy_from(hp.scratch[..])
    return mask
}

// ChaCha20-based header protection.
// https://www.rfc-editor.org/rfc/rfc9001#section-5.4.4
struct ChaCha20HeaderProtection {
    key: [byte],
}

function (hp: ChaCha20HeaderProtection).header_protection(sample: [byte]) -> [byte; 5] {
    let mask: [byte; 5] = ([byte; 5])::zero()
    let counter = ((sample[3] as uint32) << 24) | ((sample[2] as uint32) << 16) | ((sample[1] as uint32) << 8) | (sample[0] as uint32)
    let nonce = sample[4..<16]
    let (mutable c, err) = chacha20::new_unauthenticated_cipher(hp.key, nonce)
    if err != nil {
        panic(err)
    }
    c.set_counter(counter)
    c.xor_key_stream(mask[..], mask[..])
    return mask
}

// A packetKey applies or removes packet protection.
// https://www.rfc-editor.org/rfc/rfc9001#section-5.1
struct PacketKey {
    aead: cipher::AEAD,
    iv: [byte],
}

function (mutable k: &PacketKey).init(suite: uint16, secret: [byte]) {
    let (h, key_size) = hash_for_suite(suite)
    let key = hkdf_expand_label(h.new, secret, "quic key", nil, key_size)
    when suite is {
        tls::TLS_AES_128_GCM_SHA256 | tls::TLS_AES_256_GCM_SHA384 => {
            k.aead = new_aesaead(key)
        }
        tls::TLS_CHACHA20_POLY1305_SHA256 => {
            k.aead = new_cha_cha20_aead(key)
        }
        _ => {
            panic("BUG: unknown cipher suite")
        }
    }
    k.iv = hkdf_expand_label(h.new, secret, "quic iv", nil, k.aead.nonce_size())
}

function new_aesaead(key: [byte]) -> cipher::AEAD {
    let (c, mutable err) = aes::new_cipher(key)
    if err != nil {
        panic(err)
    }
    let mutable aead: cipher::AEAD = nil
    (aead, err) = cipher::new_gcm(c)
    if err != nil {
        panic(err)
    }
    return aead
}

function new_cha_cha20_aead(key: [byte]) -> cipher::AEAD {
    let mutable err: Error = nil
    let mutable aead: cipher::AEAD = nil
    (aead, err) = chacha20poly1305::new(key)
    if err != nil {
        panic(err)
    }
    return aead
}

function (k: PacketKey).protect(hdr: [byte], pay: [byte], pnum: PacketNumber) -> [byte] {
    k.xor_iv(pnum)
    defer k.xor_iv(pnum)
    return k.aead.seal(hdr, k.iv, pay, hdr)
}

function (k: PacketKey).unprotect(hdr: [byte], pay: [byte], pnum: PacketNumber) -> ([byte], Error) {
    k.xor_iv(pnum)
    defer k.xor_iv(pnum)
    return k.aead.open(pay[..<0], k.iv, pay, hdr)
}

// PacketKey.xor_iv xors the packet protection IV with the packet number.
function (mutable k: PacketKey).xor_iv(pnum: PacketNumber) {
    k.iv[k.iv.length() - 8] ^= (pnum >> 56) as uint8
    k.iv[k.iv.length() - 7] ^= (pnum >> 48) as uint8
    k.iv[k.iv.length() - 6] ^= (pnum >> 40) as uint8
    k.iv[k.iv.length() - 5] ^= (pnum >> 32) as uint8
    k.iv[k.iv.length() - 4] ^= (pnum >> 24) as uint8
    k.iv[k.iv.length() - 3] ^= (pnum >> 16) as uint8
    k.iv[k.iv.length() - 2] ^= (pnum >> 8) as uint8
    k.iv[k.iv.length() - 1] ^= pnum as uint8
}

// A fixedKeys is a header protection key and fixed packet protection key.
// The packet protection key is fixed (it does not update).
// Fixed keys are used for Initial and Handshake keys, which do not update.
struct FixedKeys {
    hdr: HeaderKey,
    pkt: PacketKey,
}

function (mutable k: &FixedKeys).init(suite: uint16, secret: [byte]) {
    k.hdr.init(suite, secret)
    k.pkt.init(suite, secret)
}

function (k: FixedKeys).is_set() -> boolean {
    return k.hdr.hp != nil
}

// FixedKeys.protect applies packet protection to a packet.
// On input, hdr contains the packet header, pay the unencrypted payload,
// pnumOff the offset of the packet number in the header, and pnum the untruncated
// packet number.
// protect returns the result of appending the encrypted payload to hdr and
// applying header protection.
function (k: FixedKeys).protect(hdr: [byte], pay: [byte], pnum_off: integer, pnum: PacketNumber) -> [byte] {
    let pkt = k.pkt.protect(hdr, pay, pnum)
    k.hdr.protect(pkt, pnum_off)
    return pkt
}

// FixedKeys.unprotect removes packet protection from a packet.
// On input, pkt contains the full protected packet, pnumOff the offset of
// the packet number in the header, and pnumMax the largest packet number
// seen in the number space of this packet.
// unprotect removes header protection from the header in pkt, and returns
// the unprotected payload and packet number.
function (k: FixedKeys).unprotect(pkt: [byte], pnum_off: integer, pnum_max: PacketNumber) -> ([byte], PacketNumber, Error) {
    let mutable pay: [byte] = nil
    let mutable err: Error = nil
    let mutable hdr: [byte] = nil
    let mutable pnum: PacketNumber = 0
    (hdr, pay, pnum, err) = k.hdr.unprotect(pkt, pnum_off, pnum_max)
    if err != nil {
        return (nil, 0, err)
    }
    (pay, err) = k.pkt.unprotect(hdr, pay, pnum)
    if err != nil {
        return (nil, 0, err)
    }
    return (pay, pnum, nil)
}

// A fixedKeyPair is a read/write pair of fixed keys.
struct FixedKeyPair {
    r: FixedKeys,
    w: FixedKeys,
}

function (mutable k: &FixedKeyPair).discard() {
    *k = FixedKeyPair {}
}

function (k: &FixedKeyPair).can_read() -> boolean {
    return k.r.is_set()
}

function (k: &FixedKeyPair).can_write() -> boolean {
    return k.w.is_set()
}

// An updatingKeys is a header protection key and updatable packet protection key.
// updatingKeys are used for 1-RTT keys, where the packet protection key changes
// over the lifetime of a connection.
// https://www.rfc-editor.org/rfc/rfc9001#section-6
struct UpdatingKeys {
    suite: uint16,
    hdr: HeaderKey,
    pkt: [PacketKey; 2],
    next_secret: [byte],
}

function (mutable k: &UpdatingKeys).init(suite: uint16, secret: [byte]) {
    k.suite = suite
    k.hdr.init(suite, secret)
    k.pkt[1].init(suite, secret)
    k.next_secret = secret
    k.update()
}

// UpdatingKeys.update performs a key update.
// The current key in pkt[0] is discarded.
// The next key in pkt[1] becomes the current key.
// A new next key is generated in pkt[1].
function (mutable k: &UpdatingKeys).update() {
    k.next_secret = update_secret(k.suite, k.next_secret)
    k.pkt[0] = k.pkt[1]
    k.pkt[1].init(k.suite, k.next_secret)
}

function update_secret(suite: uint16, secret: [byte]) -> [byte] {
    let (h, _) = hash_for_suite(suite)
    return hkdf_expand_label(h.new, secret, "quic ku", nil, secret.length())
}

// An updatingKeyPair is a read/write pair of updating keys.
// We keep two keys (current and next) in both read and write directions.
// When an incoming packet's phase matches the current phase bit,
// we unprotect it using the current keys; otherwise we use the next keys.
// When updating=false, outgoing packets are protected using the current phase.
// An update is initiated and updating is set to true when:
// - we decide to initiate a key update; or
// - we successfully unprotect a packet using the next keys,
// indicating the peer has initiated a key update.
// When updating=true, outgoing packets are protected using the next phase.
// We do not change the current phase bit or generate new keys yet.
// The update concludes when we receive an ACK frame for a packet sent
// with the next keys. At this time, we set updating to false, flip the
// phase bit, and update the keys. This permits us to handle up to 1-RTT
// of reordered packets before discarding the previous phase's keys after
// an update.
struct UpdatingKeyPair {
    phase: uint8,
    updating: boolean,
    auth_failures: int64,
    min_sent: PacketNumber,
    min_received: PacketNumber,
    update_after: PacketNumber,
    r: UpdatingKeys,
    w: UpdatingKeys,
}

function (mutable k: &UpdatingKeyPair).init() {
    k.update_after = 100
}

function (k: &UpdatingKeyPair).can_read() -> boolean {
    return k.r.hdr.hp != nil
}

function (k: &UpdatingKeyPair).can_write() -> boolean {
    return k.w.hdr.hp != nil
}

// UpdatingKeyPair.handle_ack_for finishes a key update after receiving an ACK for a packet in the next phase.
function (mutable k: &UpdatingKeyPair).handle_ack_for(pnum: PacketNumber) {
    if k.updating and pnum >= k.min_sent {
        k.updating = false
        k.phase ^= KEY_PHASE_BIT
        k.r.update()
        k.w.update()
    }
}

// UpdatingKeyPair.need_ack_eliciting reports whether we should send an ack-eliciting packet in the next phase.
// The first packet sent in a phase is ack-eliciting, since the peer must acknowledge a
// packet in the new phase for us to finish the update.
function (k: &UpdatingKeyPair).need_ack_eliciting() -> boolean {
    return k.updating and k.min_sent == MAX_PACKET_NUMBER
}

// UpdatingKeyPair.protect applies packet protection to a packet.
// Parameters and returns are as for fixedKeyPair.protect.
function (mutable k: &UpdatingKeyPair).protect(mutable hdr: [byte], pay: [byte], pnum_off: integer, pnum: PacketNumber) -> [byte] {
    let mutable pkt: [byte] = nil
    if k.updating {
        hdr[0] |= k.phase ^ KEY_PHASE_BIT
        pkt = k.w.pkt[1].protect(hdr, pay, pnum)
        k.min_sent = min(pnum, k.min_sent)
    } else {
        hdr[0] |= k.phase
        pkt = k.w.pkt[0].protect(hdr, pay, pnum)
        if pnum >= k.update_after {
            k.updating = true
            k.min_sent = MAX_PACKET_NUMBER
            k.min_received = MAX_PACKET_NUMBER
            k.update_after += 1 << 22
        }
    }
    k.w.hdr.protect(pkt, pnum_off)
    return pkt
}

// UpdatingKeyPair.unprotect removes packet protection from a packet.
// Parameters and returns are as for fixedKeyPair.unprotect.
function (mutable k: &UpdatingKeyPair).unprotect(pkt: [byte], pnum_off: integer, pnum_max: PacketNumber) -> ([byte], PacketNumber, Error) {
    let mutable pay: [byte] = nil
    let mutable pnum: PacketNumber = 0
    let mutable err: Error = nil
    let mutable hdr: [byte] = nil
    (hdr, pay, pnum, err) = k.r.hdr.unprotect(pkt, pnum_off, pnum_max)
    if err != nil {
        return (nil, 0, err)
    }
    if hdr[0] & KEY_PHASE_BIT == k.phase and (not k.updating or pnum < k.min_received) {
        (pay, err) = k.r.pkt[0].unprotect(hdr, pay, pnum)
    } else {
        (pay, err) = k.r.pkt[1].unprotect(hdr, pay, pnum)
        if err == nil {
            if not k.updating {
                k.updating = true
                k.min_sent = MAX_PACKET_NUMBER
                k.min_received = pnum
            } else {
                k.min_received = min(pnum, k.min_received)
            }
        }
    }
    if err != nil {
        k.auth_failures += 1
        if k.auth_failures >= aead_integrity_limit(k.r.suite) {
            return (nil, 0, LocalTransportError { code: ERR_AEAD_LIMIT_REACHED })
        }
        return (nil, 0, err)
    }
    return (pay, pnum, nil)
}

// aead_integrity_limit returns the integrity limit for an AEAD:
// The maximum number of received packets that may fail authentication
// before closing the connection.
// https://www.rfc-editor.org/rfc/rfc9001#section-6.6-4
function aead_integrity_limit(suite: uint16) -> int64 {
    when suite is {
        tls::TLS_AES_128_GCM_SHA256 | tls::TLS_AES_256_GCM_SHA384 => {
            return 1 << 52
        }
        tls::TLS_CHACHA20_POLY1305_SHA256 => {
            return 1 << 36
        }
        _ => {
            panic("BUG: unknown cipher suite")
        }
    }
}

// https://www.rfc-editor.org/rfc/rfc9001#section-5.2-2
let initial_salt: [byte] = [
    0x38, 0x76, 0x2c, 0xf7, 0xf5, 0x59, 0x34, 0xb3, 0x4d, 0x17, 0x9a, 0xe6, 0xa4, 0xc8, 0x0c,
    0xad, 0xcc, 0xbb, 0x7f, 0x0a
]

// initial_keys returns the keys used to protect Initial packets.
// The Initial packet keys are derived from the Destination Connection ID
// field in the client's first Initial packet.
// https://www.rfc-editor.org/rfc/rfc9001#section-5.2
function initial_keys(cid: [byte], side: ConnSide) -> FixedKeyPair {
    let initial_secret = hkdf::extract(sha256::new, cid, initial_salt)
    let mutable client_keys = FixedKeys {}
    let client_secret = hkdf_expand_label(sha256::new, initial_secret, "client in", nil, sha256::SIZE)
    client_keys.init(tls::TLS_AES_128_GCM_SHA256, client_secret)
    let mutable server_keys = FixedKeys {}
    let server_secret = hkdf_expand_label(sha256::new, initial_secret, "server in", nil, sha256::SIZE)
    server_keys.init(tls::TLS_AES_128_GCM_SHA256, server_secret)
    if side == CLIENT_SIDE {
        return FixedKeyPair { r: server_keys, w: client_keys }
    } else {
        return FixedKeyPair { w: server_keys, r: client_keys }
    }
}

// check_cipher_suite returns an error if suite is not a supported cipher suite.
function check_cipher_suite(suite: uint16) -> Error {
    when suite is {
        tls::TLS_AES_128_GCM_SHA256 => {
        }
        tls::TLS_AES_256_GCM_SHA384 => {
        }
        tls::TLS_CHACHA20_POLY1305_SHA256 => {
        }
        _ => {
            return errors::new("invalid cipher suite")
        }
    }
    return nil
}

function hash_for_suite(suite: uint16) -> (crypto::Hash, integer) {
    when suite is {
        tls::TLS_AES_128_GCM_SHA256 => {
            return (crypto::SHA256, 128 / 8)
        }
        tls::TLS_AES_256_GCM_SHA384 => {
            return (crypto::SHA384, 256 / 8)
        }
        tls::TLS_CHACHA20_POLY1305_SHA256 => {
            return (crypto::SHA256, chacha20::KEY_SIZE)
        }
        _ => {
            panic("BUG: unknown cipher suite")
        }
    }
}

// hkdf_expand_label implements HKDF-Expand-Label from RFC 8446, Section 7.1.
// Copied from crypto/tls/key_schedule.go.
function hkdf_expand_label(hash: () -> hash::Hash, secret: [byte], label: string, context: [byte], length: integer) -> [byte] {
    let mutable hkdf_label = cryptobyte::Builder {}
    hkdf_label.add_uint16(length as uint16)
    hkdf_label.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_bytes("tls13 " as [byte])
        b.add_bytes(label as [byte])
    })
    hkdf_label.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_bytes(context)
    })
    let out = ([byte])::with_length(length)
    let (n, err) = hkdf::expand(hash, secret, hkdf_label.bytes_or_panic()).read(out)
    if err != nil or n != length {
        panic("quic: HKDF-Expand-Label invocation failed unexpectedly")
    }
    return out
}
