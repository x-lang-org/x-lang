// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/retry.go
module quic

import bytes
import crypto.aes
import crypto.cipher
import crypto.rand
import encoding.binary
import net.netip
import time
import "golang.org/x/crypto/chacha20poly1305"
import "golang.org/x/net/internal/quic/quicwire"

let retry_secret: [byte] = [0xbe, 0x0c, 0x69, 0x0b, 0x9f, 0x66, 0x57, 0x5a, 0x1d, 0x76, 0x6b, 0x54, 0xe3, 0x68, 0xc8, 0x4e]

let retry_nonce: [byte] = [0x46, 0x15, 0x99, 0xd3, 0x5d, 0x63, 0x2b, 0xf2, 0x23, 0x98, 0x25, 0xbb]

let retry_aead = function() -> cipher::AEAD {
    let (c, mutable err) = aes::new_cipher(retry_secret)
    if err != nil {
        panic(err)
    }
    let mutable aead: cipher::AEAD = nil
    (aead, err) = cipher::new_gcm(c)
    if err != nil {
        panic(err)
    }
    return aead
}()

// RETRY_TOKEN_VALIDITY_PERIOD is how long we accept a Retry packet token after sending it.
const RETRY_TOKEN_VALIDITY_PERIOD = 5 * time::SECOND

// RetryState generates and validates an endpoint's retry tokens.
struct RetryState {
    aead: cipher::AEAD,
}

function (mutable rs: &RetryState).init() -> Error {
    let secret = ([byte])::with_length(chacha20poly1305::KEY_SIZE)
    {
        let (_, err) = rand::read(secret)
        if err != nil {
            return err
        }
    }
    let (aead, err) = chacha20poly1305::new_x(secret)
    if err != nil {
        panic(err)
    }
    rs.aead = aead
    return nil
}

function (mutable rs: &RetryState).make_token(now: time::Time, src_conn_id: [byte], orig_dst_conn_id: [byte], addr: netip::AddrPort) -> ([byte], [byte], Error) {
    let mutable token: [byte] = nil
    let nonce = ([byte])::with_length(rs.aead.nonce_size())
    {
        let (_, err) = rand::read(nonce)
        if err != nil {
            return (nil, nil, err)
        }
    }
    let mutable plaintext: [byte] = nil
    plaintext = binary::big_endian.append_uint64(plaintext, now.unix() as uint64)
    plaintext = plaintext.extend(orig_dst_conn_id)
    token = token.extend(nonce[MAX_CONN_ID_LEN..])
    token = rs.aead.seal(token, nonce, plaintext, rs.additional_data(src_conn_id, addr))
    return (token, nonce[..<MAX_CONN_ID_LEN], nil)
}

function (mutable rs: &RetryState).validate_token(now: time::Time, token: [byte], src_conn_id: [byte], dst_conn_id: [byte], addr: netip::AddrPort) -> ([byte], boolean) {
    let mutable orig_dst_conn_id: [byte] = nil
    let token_nonce_len = rs.aead.nonce_size() - MAX_CONN_ID_LEN
    if token.length() < token_nonce_len {
        return (nil, false)
    }
    let mutable nonce = ([byte])::with_length(0).extend(dst_conn_id)
    nonce = nonce.extend(token[..<token_nonce_len])
    let ciphertext = token[token_nonce_len..]
    if nonce.length() != rs.aead.nonce_size() {
        return (nil, false)
    }
    let (plaintext, err) = rs.aead.open(nil, nonce, ciphertext, rs.additional_data(src_conn_id, addr))
    if err != nil {
        return (nil, false)
    }
    if plaintext.length() < 8 {
        return (nil, false)
    }
    let when_val = time::unix(binary::big_endian.uint64(plaintext) as int64, 0)
    orig_dst_conn_id = plaintext[8..]
    {
        let d = abs(now.sub(when_val))
        if d > RETRY_TOKEN_VALIDITY_PERIOD {
            return (nil, false)
        }
    }
    return (orig_dst_conn_id, true)
}

function (rs: &RetryState).additional_data(src_conn_id: [byte], addr: netip::AddrPort) -> [byte] {
    let mutable additional: [byte] = nil
    additional = quicwire::append_uint8_bytes(additional, src_conn_id)
    additional = additional.extend(addr.addr().as_slice())
    additional = binary::big_endian.append_uint16(additional, addr.port())
    return additional
}

function (mutable e: &Endpoint).validate_initial_address(now: time::Time, p: GenericLongPacket, peer_addr: netip::AddrPort) -> ([byte], boolean) {
    let mutable orig_dst_conn_id: [byte] = nil
    let mutable ok: boolean = false
    let (token, n) = quicwire::consume_uint8_bytes(p.data)
    if n < 0 {
        return (nil, false)
    }
    if token.length() == 0 {
        e.send_retry(now, p, peer_addr)
        return (nil, false)
    }
    (orig_dst_conn_id, ok) = e.retry.validate_token(now, token, p.src_conn_id, p.dst_conn_id, peer_addr)
    if not ok {
        e.send_connection_close(p, peer_addr, ERR_INVALID_TOKEN)
        return (nil, false)
    }
    return (orig_dst_conn_id, true)
}

function (mutable e: &Endpoint).send_retry(now: time::Time, p: GenericLongPacket, peer_addr: netip::AddrPort) {
    let (token, src_conn_id, err) = e.retry.make_token(now, p.src_conn_id, p.dst_conn_id, peer_addr)
    if err != nil {
        return
    }
    let b = encode_retry_packet(p.dst_conn_id, RetryPacket { dst_conn_id: p.src_conn_id, src_conn_id: src_conn_id, token: token })
    e.send_datagram(Datagram { b: b, peer_addr: peer_addr })
}

struct RetryPacket {
    dst_conn_id: [byte],
    src_conn_id: [byte],
    token: [byte],
}

function encode_retry_packet(original_dst_conn_id: [byte], p: RetryPacket) -> [byte] {
    let mutable b: [byte] = nil
    b = quicwire::append_uint8_bytes(b, original_dst_conn_id)
    let start = b.length()
    b = b.appending(HEADER_FORM_LONG | FIXED_BIT | LONG_PACKET_TYPE_RETRY)
    b = binary::big_endian.append_uint32(b, QUIC_VERSION1)
    b = quicwire::append_uint8_bytes(b, p.dst_conn_id)
    b = quicwire::append_uint8_bytes(b, p.src_conn_id)
    b = b.extend(p.token)
    b = retry_aead.seal(b, retry_nonce, nil, b)
    return b[start..]
}

function parse_retry_packet(b: [byte], orig_dst_conn_id: [byte]) -> (RetryPacket, boolean) {
    let mutable ok: boolean = false
    const RETRY_INTEGRITY_TAG_LENGTH = 128 / 8
    let mutable lp = GenericLongPacket {}
    (lp, ok) = parse_generic_long_header_packet(b)
    if not ok {
        return (RetryPacket {}, false)
    }
    if lp.data.length() < RETRY_INTEGRITY_TAG_LENGTH {
        return (RetryPacket {}, false)
    }
    let got_tag = lp.data[lp.data.length() - RETRY_INTEGRITY_TAG_LENGTH..]
    let mutable pseudo = quicwire::append_uint8_bytes(nil, orig_dst_conn_id)
    pseudo = pseudo.extend(b[..<b.length() - RETRY_INTEGRITY_TAG_LENGTH])
    let want_tag = retry_aead.seal(nil, retry_nonce, nil, pseudo)
    if not bytes::equal(got_tag, want_tag) {
        return (RetryPacket {}, false)
    }
    let token = lp.data[..<lp.data.length() - RETRY_INTEGRITY_TAG_LENGTH]
    return (RetryPacket { dst_conn_id: lp.dst_conn_id, src_conn_id: lp.src_conn_id, token: token }, true)
}
