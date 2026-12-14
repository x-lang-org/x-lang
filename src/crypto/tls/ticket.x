// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/ticket.go
module tls

import crypto.aes
import crypto.cipher
import crypto.hmac
import crypto.sha256
import crypto.subtle
import crypto.x509
import errors
import io
import "golang.org/x/crypto/cryptobyte"

// A SessionState is a resumable session.
export struct SessionState {
    export extra: [[byte]],
    export early_data: boolean,
    version: uint16,
    is_client: boolean,
    cipher_suite: uint16,
    created_at: uint64,
    secret: [byte],
    ext_master_secret: boolean,
    peer_certificates: [&x509::Certificate],
    ocsp_response: [byte],
    scts: [[byte]],
    verified_chains: [[&x509::Certificate]],
    alpn_protocol: string,
    use_by: uint64,
    age_add: uint32,
    ticket: [byte],
    curve_id: CurveID,
}

// SessionState.bytes encodes the session, including any private fields, so that it can be
// parsed by `parse_session_state`. The encoding contains secret values critical
// to the security of future and possibly past sessions.
// The specific encoding should be considered opaque and may change incompatibly
// between Go versions.
export function (s: &SessionState).bytes() -> ([byte], Error) {
    let mutable b = cryptobyte::Builder {}
    b.add_uint16(s.version)
    if s.is_client {
        b.add_uint8(2)
    } else {
        b.add_uint8(1)
    }
    b.add_uint16(s.cipher_suite)
    add_uint64(&b, s.created_at)
    b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_bytes(s.secret)
    })
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        for extra in s.extra {
            b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                b.add_bytes(extra)
            })
        }
    })
    if s.ext_master_secret {
        b.add_uint8(1)
    } else {
        b.add_uint8(0)
    }
    if s.early_data {
        b.add_uint8(1)
    } else {
        b.add_uint8(0)
    }
    marshal_certificate(&b, Certificate { certificate: certificates_to_bytes_slice(s.peer_certificates), ocsp_staple: s.ocsp_response, signed_certificate_timestamps: s.scts })
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        for chain in s.verified_chains {
            b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                if chain.length() == 0 {
                    b.set_error(errors::new("tls: internal error: empty verified chain"))
                    return
                }
                for cert in chain[1..] {
                    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                        b.add_bytes(cert.raw)
                    })
                }
            })
        }
    })
    if s.early_data {
        b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_bytes(s.alpn_protocol as [byte])
        })
    }
    if s.version >= VERSION_TLS13 {
        if s.is_client {
            add_uint64(&b, s.use_by)
            b.add_uint32(s.age_add)
        }
    } else {
        b.add_uint16(s.curve_id as uint16)
    }
    return b.bytes()
}

function certificates_to_bytes_slice(certs: [&x509::Certificate]) -> [[byte]] {
    let mutable s = ([[byte]])::with_capacity(certs.length())
    for c in certs {
        s = s.appending(c.raw)
    }
    return s
}

// parse_session_state parses a `SessionState` encoded by `SessionState.bytes`.
export function parse_session_state(data: [byte]) -> (&SessionState, Error) {
    let mutable ss = &SessionState {}
    let mutable s = data as cryptobyte::StringValue
    let mutable typ: uint8 = 0
    let mutable ext_master_secret: uint8 = 0
    let mutable early_data: uint8 = 0
    let mutable cert = Certificate {}
    let mutable extra: cryptobyte::StringValue = nil
    if not s.read_uint16(&ss.version) or not s.read_uint8(&typ) or not s.read_uint16(&ss.cipher_suite) or not read_uint64(&s, &ss.created_at) or not read_uint8_length_prefixed(&s, &ss.secret) or not s.read_uint24_length_prefixed(&extra) or not s.read_uint8(&ext_master_secret) or not s.read_uint8(&early_data) or ss.secret.length() == 0 or not unmarshal_certificate(&s, &cert) {
        return (nil, errors::new("tls: invalid session encoding"))
    }
    while not extra.empty() {
        let mutable e: [byte] = nil
        if not read_uint24_length_prefixed(&extra, &e) {
            return (nil, errors::new("tls: invalid session encoding"))
        }
        ss.extra = ss.extra.appending(e)
    }
    when typ is {
        1 => {
            ss.is_client = false
        }
        2 => {
            ss.is_client = true
        }
        _ => {
            return (nil, errors::new("tls: unknown session encoding"))
        }
    }
    when ext_master_secret is {
        0 => {
            ss.ext_master_secret = false
        }
        1 => {
            ss.ext_master_secret = true
        }
        _ => {
            return (nil, errors::new("tls: invalid session encoding"))
        }
    }
    when early_data is {
        0 => {
            ss.early_data = false
        }
        1 => {
            ss.early_data = true
        }
        _ => {
            return (nil, errors::new("tls: invalid session encoding"))
        }
    }
    for cert in cert.certificate {
        let (c, err) = global_cert_cache.new_cert(cert)
        if err != nil {
            return (nil, err)
        }
        ss.peer_certificates = ss.peer_certificates.appending(c)
    }
    if ss.is_client and ss.peer_certificates.length() == 0 {
        return (nil, errors::new("tls: no server certificates in client session"))
    }
    ss.ocsp_response = cert.ocsp_staple
    ss.scts = cert.signed_certificate_timestamps
    let mutable chain_list: cryptobyte::StringValue = nil
    if not s.read_uint24_length_prefixed(&chain_list) {
        return (nil, errors::new("tls: invalid session encoding"))
    }
    while not chain_list.empty() {
        let mutable cert_list: cryptobyte::StringValue = nil
        if not chain_list.read_uint24_length_prefixed(&cert_list) {
            return (nil, errors::new("tls: invalid session encoding"))
        }
        let mutable chain: [&x509::Certificate] = nil
        if ss.peer_certificates.length() == 0 {
            return (nil, errors::new("tls: invalid session encoding"))
        }
        chain = chain.appending(ss.peer_certificates[0])
        while not cert_list.empty() {
            let mutable cert: [byte] = nil
            if not read_uint24_length_prefixed(&cert_list, &cert) {
                return (nil, errors::new("tls: invalid session encoding"))
            }
            let (c, err) = global_cert_cache.new_cert(cert)
            if err != nil {
                return (nil, err)
            }
            chain = chain.appending(c)
        }
        ss.verified_chains = ss.verified_chains.appending(chain)
    }
    if ss.early_data {
        let mutable alpn: [byte] = nil
        if not read_uint8_length_prefixed(&s, &alpn) {
            return (nil, errors::new("tls: invalid session encoding"))
        }
        ss.alpn_protocol = alpn as string
    }
    if ss.version >= VERSION_TLS13 {
        if ss.is_client {
            if not s.read_uint64(&ss.use_by) or not s.read_uint32(&ss.age_add) {
                return (nil, errors::new("tls: invalid session encoding"))
            }
        }
    } else {
        if not s.read_uint16((&ss.curve_id) as &uint16) {
            return (nil, errors::new("tls: invalid session encoding"))
        }
    }
    return (ss, nil)
}

// Conn.session_state returns a partially filled-out `SessionState` with information
// from the current connection.
function (mutable c: &Conn).session_state() -> &SessionState {
    return &SessionState {
        version: c.vers,
        cipher_suite: c.cipher_suite,
        created_at: c.config.time_inner().unix() as uint64,
        alpn_protocol: c.client_protocol,
        peer_certificates: c.peer_certificates,
        ocsp_response: c.ocsp_response_field,
        scts: c.scts,
        is_client: c.is_client,
        ext_master_secret: c.ext_master_secret,
        verified_chains: c.verified_chains,
        curve_id: c.curve_id,
    }
}

// Config.encrypt_ticket encrypts a ticket with the `Config`'s configured (or default)
// session ticket keys. It can be used as a `Config.wrap_session` implementation.
export function (mutable c: &Config).encrypt_ticket(cs: ConnectionState, mutable ss: &SessionState) -> ([byte], Error) {
    let ticket_keys = c.ticket_keys(nil)
    let (state_bytes, err) = ss.bytes()
    if err != nil {
        return (nil, err)
    }
    return c.encrypt_ticket_inner(state_bytes, ticket_keys)
}

function (mutable c: &Config).encrypt_ticket_inner(state: [byte], ticket_keys: [TicketKey]) -> ([byte], Error) {
    if ticket_keys.length() == 0 {
        return (nil, errors::new("tls: internal error: session ticket keys unavailable"))
    }
    let encrypted = ([byte])::with_length(aes::BLOCK_SIZE + state.length() + sha256::SIZE)
    let iv = encrypted[..<aes::BLOCK_SIZE]
    let ciphertext = encrypted[aes::BLOCK_SIZE..<encrypted.length() - sha256::SIZE]
    let authenticated = encrypted[..<encrypted.length() - sha256::SIZE]
    let mac_bytes = encrypted[encrypted.length() - sha256::SIZE..]
    {
        let (_, err) = io::read_full(c.rand_inner(), iv)
        if err != nil {
            return (nil, err)
        }
    }
    let key = ticket_keys[0]
    let (block, err) = aes::new_cipher(key.aes_key[..])
    if err != nil {
        return (nil, errors::new("tls: failed to create cipher while encrypting ticket: " + err.error()))
    }
    cipher::new_ctr(block, iv).xor_key_stream(ciphertext, state)
    let mac = hmac::new(sha256::new, key.hmac_key[..])
    mac.write(authenticated)
    mac.sum(mac_bytes[..<0])
    return (encrypted, nil)
}

// Config.decrypt_ticket decrypts a ticket encrypted by `Config.encrypt_ticket`. It can
// be used as a `Config.unwrap_session` implementation.
// If the ticket can't be decrypted or parsed, DecryptTicket returns (nil, nil).
export function (mutable c: &Config).decrypt_ticket(identity: [byte], cs: ConnectionState) -> (&SessionState, Error) {
    let ticket_keys = c.ticket_keys(nil)
    let state_bytes = c.decrypt_ticket_inner(identity, ticket_keys)
    if state_bytes == nil {
        return (nil, nil)
    }
    let (s, err) = parse_session_state(state_bytes)
    if err != nil {
        return (nil, nil)
    }
    return (s, nil)
}

function (c: &Config).decrypt_ticket_inner(encrypted: [byte], ticket_keys: [TicketKey]) -> [byte] {
    if encrypted.length() < aes::BLOCK_SIZE + sha256::SIZE {
        return nil
    }
    let iv = encrypted[..<aes::BLOCK_SIZE]
    let ciphertext = encrypted[aes::BLOCK_SIZE..<encrypted.length() - sha256::SIZE]
    let authenticated = encrypted[..<encrypted.length() - sha256::SIZE]
    let mac_bytes = encrypted[encrypted.length() - sha256::SIZE..]
    for key in ticket_keys {
        let mac = hmac::new(sha256::new, key.hmac_key[..])
        mac.write(authenticated)
        let expected = mac.sum(nil)
        if subtle::constant_time_compare(mac_bytes, expected) != 1 {
            continue
        }
        let (block, err) = aes::new_cipher(key.aes_key[..])
        if err != nil {
            return nil
        }
        let plaintext = ([byte])::with_length(ciphertext.length())
        cipher::new_ctr(block, iv).xor_key_stream(plaintext, ciphertext)
        return plaintext
    }
    return nil
}

// ClientSessionState contains the state needed by a client to
// resume a previous TLS session.
export struct ClientSessionState {
    session: &SessionState,
}

// ClientSessionState.resumption_state returns the session ticket sent by the server (also known as
// the session's identity) and the state necessary to resume this session.
// It can be called by `ClientSessionCache.put` to serialize (with
// `SessionState.bytes`) and store the session.
export function (cs: &ClientSessionState).resumption_state() -> ([byte], &SessionState, Error) {
    if cs == nil or cs.session == nil {
        return (nil, nil, nil)
    }
    return (cs.session.ticket, cs.session, nil)
}

// new_resumption_state returns a state value that can be returned by
// `ClientSessionCache.get` to resume a previous session.
// state needs to be returned by `parse_session_state`, and the ticket and session
// state must have been returned by `ClientSessionState.resumption_state`.
export function new_resumption_state(ticket: [byte], mutable state: &SessionState) -> (&ClientSessionState, Error) {
    state.ticket = ticket
    return (&ClientSessionState { session: state }, nil)
}
