// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/handshake_messages_test.go
module tls

import bytes
import crypto.x509
import encoding.hex
import math
import math.rand
import reflect
import strings
import testing
import testing.quick
import time

let tests: [HandshakeMessage] = [
    &ClientHelloMsg {}, &ServerHelloMsg {}, &FinishedMsg {}, &CertificateMsg {},
    &CertificateRequestMsg {}, &CertificateVerifyMsg { has_signature_algorithm: true },
    &CertificateStatusMsg {}, &ClientKeyExchangeMsg {}, &NewSessionTicketMsg {},
    &EncryptedExtensionsMsg {}, &EndOfEarlyDataMsg {}, &KeyUpdateMsg {},
    &NewSessionTicketMsgTLS13 {}, &CertificateRequestMsgTLS13 {}, &CertificateMsgTLS13 {},
    &SessionState {}
]

function must_marshal(mutable t: &testing::T, msg: HandshakeMessage) -> [byte] {
    t.common.helper()
    let (b, err) = msg.marshal()
    if err != nil {
        t.common.fatal(err)
    }
    return b
}

export function test_marshal_unmarshal(mutable t: &testing::T) {
    let rand = rand::new(rand::new_source(time::now().unix_nano()))
    for (i, m) in tests {
        let ty = reflect::value_of(m).type()
        t.run(ty.string(), function(mutable t: &testing::T) {
            let mutable n = 100
            if testing::short() {
                n = 5
            }
            {
                let mutable j = 0
                while j < n {
                    let (v, ok) = quick::value(ty, rand)
                    if not ok {
                        t.common.errorf("#%d: failed to create value", i)
                        break
                    }
                    let m1 = assert_as<HandshakeMessage>(v.interface())
                    let marshaled = must_marshal(t, m1)
                    if not m.unmarshal(marshaled) {
                        t.common.errorf("#%d failed to unmarshal %#v %x", i, m1, marshaled)
                        break
                    }
                    {
                        let (mutable ch, ok) = try_as<&ClientHelloMsg>(m)
                        if ok {
                            if ch.extensions.length() == 0 {
                                t.common.errorf("expected ch.extensions to be populated on unmarshal")
                            }
                            ch.extensions = nil
                        }
                    }
                    when m is {
                        &ClientHelloMsg as t => {
                            t.original = nil
                        }
                        &ServerHelloMsg as t => {
                            t.original = nil
                        }
                    }
                    if not reflect::deep_equal(m1, m) {
                        t.common.errorf("#%d got:%#v want:%#v %x", i, m, m1, marshaled)
                        break
                    }
                    if i >= 3 {
                        {
                            let mutable j = 0
                            while j < marshaled.length() {
                                if m.unmarshal(marshaled[0..<j]) {
                                    t.common.errorf("#%d unmarshaled a prefix of length %d of %#v", i, j, m1)
                                    break
                                }
                                j += 1
                            }
                        }
                    }
                    j += 1
                }
            }
        })
    }
}

export function test_fuzz(t: &testing::T) {
    let mutable rand = rand::new(rand::new_source(0))
    for m in tests {
        {
            let mutable j = 0
            while j < 1000 {
                let len = rand.intn(1000)
                let bytes = random_bytes(len, rand)
                m.unmarshal(bytes)
                j += 1
            }
        }
    }
}

function random_bytes(n: integer, mutable rand: &rand::Rand) -> [byte] {
    let r = ([byte])::with_length(n)
    {
        let (_, err) = rand.read(r)
        if err != nil {
            panic("rand.Read failed: " + err.error())
        }
    }
    return r
}

function random_string(n: integer, rand: &rand::Rand) -> string {
    let b = random_bytes(n, rand)
    return b as string
}

export function (&ClientHelloMsg).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &ClientHelloMsg {}
    m.vers = rand.intn(65536) as uint16
    m.random = random_bytes(32, rand)
    m.session_id = random_bytes(rand.intn(32), rand)
    m.cipher_suites = ([uint16])::with_length(rand.intn(63) + 1)
    {
        let mutable i = 0
        while i < m.cipher_suites.length() {
            let mutable cs = rand.int31() as uint16
            if cs == SCSV_RENEGOTIATION {
                cs += 1
            }
            m.cipher_suites[i] = cs
            i += 1
        }
    }
    m.compression_methods = random_bytes(rand.intn(63) + 1, rand)
    if rand.intn(10) > 5 {
        m.server_name = random_string(rand.intn(255), rand)
        while strings::has_suffix(m.server_name, ".") {
            m.server_name = m.server_name[..<m.server_name.length() - 1]
        }
    }
    m.ocsp_stapling = rand.intn(10) > 5
    m.supported_points = random_bytes(rand.intn(5) + 1, rand)
    m.supported_curves = ([CurveID])::with_length(rand.intn(5) + 1)
    for i in 0..<m.supported_curves.length() {
        m.supported_curves[i] = (rand.intn(30000) + 1) as CurveID
    }
    if rand.intn(10) > 5 {
        m.ticket_supported = true
        if rand.intn(10) > 5 {
            m.session_ticket = random_bytes(rand.intn(300), rand)
        } else {
            m.session_ticket = ([byte])::with_length(0)
        }
    }
    if rand.intn(10) > 5 {
        m.supported_signature_algorithms = supported_signature_algorithms(VERSION_TLS12, VERSION_TLS13)
    }
    if rand.intn(10) > 5 {
        m.supported_signature_algorithms_cert = supported_signature_algorithms(VERSION_TLS12, VERSION_TLS13)
    }
    {
        let mutable i = 0
        while i < rand.intn(5) {
            m.alpn_protocols = m.alpn_protocols.appending(random_string(rand.intn(20) + 1, rand))
            i += 1
        }
    }
    if rand.intn(10) > 5 {
        m.scts = true
    }
    if rand.intn(10) > 5 {
        m.secure_renegotiation_supported = true
        m.secure_renegotiation = random_bytes(rand.intn(50) + 1, rand)
    }
    if rand.intn(10) > 5 {
        m.extended_master_secret = true
    }
    {
        let mutable i = 0
        while i < rand.intn(5) {
            m.supported_versions = m.supported_versions.appending((rand.intn(0xffff) + 1) as uint16)
            i += 1
        }
    }
    if rand.intn(10) > 5 {
        m.cookie = random_bytes(rand.intn(500) + 1, rand)
    }
    {
        let mutable i = 0
        while i < rand.intn(5) {
            let mutable ks = KeyShare {}
            ks.group = (rand.intn(30000) + 1) as CurveID
            ks.data = random_bytes(rand.intn(200) + 1, rand)
            m.key_shares = m.key_shares.appending(ks)
            i += 1
        }
    }
    when rand.intn(3) is {
        1 => {
            m.psk_modes = [PSK_MODE_DHE]
        }
        2 => {
            m.psk_modes = [PSK_MODE_DHE, PSK_MODE_PLAIN]
        }
    }
    if rand.intn(10) > 5 {
        m.encrypted_client_hello = random_bytes(rand.intn(50) + 1, rand)
    } else {
        if rand.intn(10) > 5 {
            m.encrypted_client_hello = [INNER_ECH_EXT as byte]
        }
        let mutable psk = PskIdentity {}
        psk.obfuscated_ticket_age = rand.intn(500000) as uint32
        psk.label = random_bytes(rand.intn(500) + 1, rand)
        m.psk_identities = m.psk_identities.appending(psk)
        m.psk_binders = m.psk_binders.appending(random_bytes(rand.intn(50) + 32, rand))
    }
    if rand.intn(10) > 5 {
        m.quic_transport_parameters = random_bytes(rand.intn(500), rand)
    }
    if rand.intn(10) > 5 {
        m.early_data = true
    }
    return reflect::value_of(m)
}

export function (&ServerHelloMsg).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &ServerHelloMsg {}
    m.vers = rand.intn(65536) as uint16
    m.random = random_bytes(32, rand)
    m.session_id = random_bytes(rand.intn(32), rand)
    m.cipher_suite = rand.int31() as uint16
    m.compression_method = rand.intn(256) as uint8
    m.supported_points = random_bytes(rand.intn(5) + 1, rand)
    if rand.intn(10) > 5 {
        m.ocsp_stapling = true
    }
    if rand.intn(10) > 5 {
        m.ticket_supported = true
    }
    if rand.intn(10) > 5 {
        m.alpn_protocol = random_string(rand.intn(32) + 1, rand)
    }
    {
        let mutable i = 0
        while i < rand.intn(4) {
            m.scts = m.scts.appending(random_bytes(rand.intn(500) + 1, rand))
            i += 1
        }
    }
    if rand.intn(10) > 5 {
        m.secure_renegotiation_supported = true
        m.secure_renegotiation = random_bytes(rand.intn(50) + 1, rand)
    }
    if rand.intn(10) > 5 {
        m.extended_master_secret = true
    }
    if rand.intn(10) > 5 {
        m.supported_version = (rand.intn(0xffff) + 1) as uint16
    }
    if rand.intn(10) > 5 {
        m.cookie = random_bytes(rand.intn(500) + 1, rand)
    }
    if rand.intn(10) > 5 {
        {
            let mutable i = 0
            while i < rand.intn(5) {
                m.server_share.group = (rand.intn(30000) + 1) as CurveID
                m.server_share.data = random_bytes(rand.intn(200) + 1, rand)
                i += 1
            }
        }
    } else if rand.intn(10) > 5 {
        m.selected_group = (rand.intn(30000) + 1) as CurveID
    }
    if rand.intn(10) > 5 {
        m.selected_identity_present = true
        m.selected_identity = rand.intn(0xffff) as uint16
    }
    if rand.intn(10) > 5 {
        m.encrypted_client_hello = random_bytes(rand.intn(50) + 1, rand)
    }
    if rand.intn(10) > 5 {
        m.server_name_ack = rand.intn(2) == 1
    }
    return reflect::value_of(m)
}

export function (&EncryptedExtensionsMsg).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &EncryptedExtensionsMsg {}
    if rand.intn(10) > 5 {
        m.alpn_protocol = random_string(rand.intn(32) + 1, rand)
    }
    if rand.intn(10) > 5 {
        m.early_data = true
    }
    return reflect::value_of(m)
}

export function (&CertificateMsg).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &CertificateMsg {}
    let num_certs = rand.intn(20)
    m.certificates = ([[byte]])::with_length(num_certs)
    {
        let mutable i = 0
        while i < num_certs {
            m.certificates[i] = random_bytes(rand.intn(10) + 1, rand)
            i += 1
        }
    }
    return reflect::value_of(m)
}

export function (&CertificateRequestMsg).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &CertificateRequestMsg {}
    m.certificate_types = random_bytes(rand.intn(5) + 1, rand)
    {
        let mutable i = 0
        while i < rand.intn(100) {
            m.certificate_authorities = m.certificate_authorities.appending(random_bytes(rand.intn(15) + 1, rand))
            i += 1
        }
    }
    return reflect::value_of(m)
}

export function (&CertificateVerifyMsg).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &CertificateVerifyMsg {}
    m.has_signature_algorithm = true
    m.signature_algorithm = rand.intn(30000) as SignatureScheme
    m.signature = random_bytes(rand.intn(15) + 1, rand)
    return reflect::value_of(m)
}

export function (&CertificateStatusMsg).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &CertificateStatusMsg {}
    m.response = random_bytes(rand.intn(10) + 1, rand)
    return reflect::value_of(m)
}

export function (&ClientKeyExchangeMsg).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &ClientKeyExchangeMsg {}
    m.ciphertext = random_bytes(rand.intn(1000) + 1, rand)
    return reflect::value_of(m)
}

export function (&FinishedMsg).generate(rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &FinishedMsg {}
    m.verify_data = random_bytes(12, rand)
    return reflect::value_of(m)
}

export function (&NewSessionTicketMsg).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &NewSessionTicketMsg {}
    m.ticket = random_bytes(rand.intn(4), rand)
    return reflect::value_of(m)
}

let mutable session_test_certs: [&x509::Certificate] = nil

function init() {
    session_test_certs = session_test_certs.appending(test_rsa2048_cert.leaf)
    session_test_certs = session_test_certs.appending(test_root_cert.leaf)
}

export function (&SessionState).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable s = &SessionState {}
    let is_tls13 = rand.intn(10) > 5
    if is_tls13 {
        s.version = VERSION_TLS13
    } else {
        s.version = rand.intn(VERSION_TLS13) as uint16
    }
    s.is_client = rand.intn(10) > 5
    s.cipher_suite = rand.intn(math::MAX_UINT16) as uint16
    s.created_at = rand.int63() as uint64
    s.secret = random_bytes(rand.intn(100) + 1, rand)
    {
        let n = rand.intn(3)
        let mutable i = 0
        while i < n {
            s.extra = s.extra.appending(random_bytes(rand.intn(100), rand))
            i += 1
        }
    }
    if rand.intn(10) > 5 {
        s.early_data = true
    }
    if rand.intn(10) > 5 {
        s.ext_master_secret = true
    }
    if s.is_client or rand.intn(10) > 5 {
        if rand.intn(10) > 5 {
            s.peer_certificates = session_test_certs
        } else {
            s.peer_certificates = session_test_certs[..<1]
        }
    }
    if rand.intn(10) > 5 and s.peer_certificates != nil {
        s.ocsp_response = random_bytes(rand.intn(100) + 1, rand)
    }
    if rand.intn(10) > 5 and s.peer_certificates != nil {
        {
            let mutable i = 0
            while i < rand.intn(2) + 1 {
                s.scts = s.scts.appending(random_bytes(rand.intn(500) + 1, rand))
                i += 1
            }
        }
    }
    if s.peer_certificates.length() > 0 {
        {
            let mutable i = 0
            while i < rand.intn(3) {
                if rand.intn(10) > 5 {
                    s.verified_chains = s.verified_chains.appending(s.peer_certificates)
                } else {
                    s.verified_chains = s.verified_chains.appending(s.peer_certificates[..<1])
                }
                i += 1
            }
        }
    }
    if rand.intn(10) > 5 and s.early_data {
        s.alpn_protocol = random_bytes(rand.intn(10), rand) as string
    }
    if is_tls13 {
        if s.is_client {
            s.use_by = rand.int63() as uint64
            s.age_add = (rand.int63() & math::MAX_UINT32) as uint32
        }
    } else {
        s.curve_id = (rand.intn(30000) + 1) as CurveID
    }
    return reflect::value_of(s)
}

function (mutable s: &SessionState).marshal() -> ([byte], Error) {
    return s.bytes()
}

function (mutable s: &SessionState).unmarshal(b: [byte]) -> boolean {
    let (ss, err) = parse_session_state(b)
    if err != nil {
        return false
    }
    *s = *ss
    return true
}

export function (&EndOfEarlyDataMsg).generate(rand: &rand::Rand, size: integer) -> reflect::Value {
    let m = &EndOfEarlyDataMsg {}
    return reflect::value_of(m)
}

export function (&KeyUpdateMsg).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &KeyUpdateMsg {}
    m.update_requested = rand.intn(10) > 5
    return reflect::value_of(m)
}

export function (&NewSessionTicketMsgTLS13).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &NewSessionTicketMsgTLS13 {}
    m.lifetime = rand.intn(500000) as uint32
    m.age_add = rand.intn(500000) as uint32
    m.nonce = random_bytes(rand.intn(100), rand)
    m.label = random_bytes(rand.intn(1000), rand)
    if rand.intn(10) > 5 {
        m.max_early_data = rand.intn(500000) as uint32
    }
    return reflect::value_of(m)
}

export function (&CertificateRequestMsgTLS13).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &CertificateRequestMsgTLS13 {}
    if rand.intn(10) > 5 {
        m.ocsp_stapling = true
    }
    if rand.intn(10) > 5 {
        m.scts = true
    }
    if rand.intn(10) > 5 {
        m.supported_signature_algorithms = supported_signature_algorithms(VERSION_TLS12, VERSION_TLS13)
    }
    if rand.intn(10) > 5 {
        m.supported_signature_algorithms_cert = supported_signature_algorithms(VERSION_TLS12, VERSION_TLS13)
    }
    if rand.intn(10) > 5 {
        m.certificate_authorities = ([[byte]])::with_length(3)
        {
            let mutable i = 0
            while i < 3 {
                m.certificate_authorities[i] = random_bytes(rand.intn(10) + 1, rand)
                i += 1
            }
        }
    }
    return reflect::value_of(m)
}

export function (&CertificateMsgTLS13).generate(mutable rand: &rand::Rand, size: integer) -> reflect::Value {
    let mutable m = &CertificateMsgTLS13 {}
    {
        let mutable i = 0
        while i < rand.intn(2) + 1 {
            m.certificate.certificate = m.certificate.certificate.appending(random_bytes(rand.intn(500) + 1, rand))
            i += 1
        }
    }
    if rand.intn(10) > 5 {
        m.ocsp_stapling = true
        m.certificate.ocsp_staple = random_bytes(rand.intn(100) + 1, rand)
    }
    if rand.intn(10) > 5 {
        m.scts = true
        {
            let mutable i = 0
            while i < rand.intn(2) + 1 {
                m.certificate.signed_certificate_timestamps = m.certificate.signed_certificate_timestamps.appending(random_bytes(rand.intn(500) + 1, rand))
                i += 1
            }
        }
    }
    return reflect::value_of(m)
}

export function test_reject_empty_sct_list(mutable t: &testing::T) {
    let random: [byte; 32] = ([byte; 32])::zero()
    let sct: [byte] = [0x42, 0x42, 0x42, 0x42]
    let server_hello = &ServerHelloMsg { vers: VERSION_TLS12, random: random[..], scts: [sct] }
    let server_hello_bytes = must_marshal(t, server_hello)
    let mutable server_hello_copy = ServerHelloMsg {}
    if not server_hello_copy.unmarshal(server_hello_bytes) {
        t.common.fatal("Failed to unmarshal initial message")
    }
    let i = bytes::index(server_hello_bytes, sct)
    if i < 0 {
        t.common.fatal("Cannot find SCT in ServerHello")
    }
    let mutable server_hello_empty_sct: [byte] = nil
    server_hello_empty_sct = server_hello_empty_sct.extend(server_hello_bytes[..<i - 6])
    server_hello_empty_sct = server_hello_empty_sct.extend([0, 2, 0, 0])
    server_hello_empty_sct = server_hello_empty_sct.extend(server_hello_bytes[i + 4..])
    server_hello_empty_sct[1] = ((server_hello_empty_sct.length() - 4) >> 16) as byte
    server_hello_empty_sct[2] = ((server_hello_empty_sct.length() - 4) >> 8) as byte
    server_hello_empty_sct[3] = (server_hello_empty_sct.length() - 4) as byte
    server_hello_empty_sct[42] = ((server_hello_empty_sct.length() - 44) >> 8) as byte
    server_hello_empty_sct[43] = (server_hello_empty_sct.length() - 44) as byte
    if server_hello_copy.unmarshal(server_hello_empty_sct) {
        t.common.fatal("Unmarshaled ServerHello with empty SCT list")
    }
}

export function test_reject_empty_sct(mutable t: &testing::T) {
    let random: [byte; 32] = ([byte; 32])::zero()
    let server_hello = &ServerHelloMsg { vers: VERSION_TLS12, random: random[..], scts: [nil] }
    let server_hello_bytes = must_marshal(t, server_hello)
    let mutable server_hello_copy = ServerHelloMsg {}
    if server_hello_copy.unmarshal(server_hello_bytes) {
        t.common.fatal("Unmarshaled ServerHello with zero-length SCT")
    }
}

export function test_reject_duplicate_extensions(mutable t: &testing::T) {
    let (client_hello_bytes, mutable err) = hex::decode_string("010000440303000000000000000000000000000000000000000000000000000000000000000000000000001c0000000a000800000568656c6c6f0000000a000800000568656c6c6f")
    if err != nil {
        t.common.fatalf("failed to decode test ClientHello: %s", err)
    }
    let mutable client_hello_copy = ClientHelloMsg {}
    if client_hello_copy.unmarshal(client_hello_bytes) {
        t.common.error("Unmarshaled ClientHello with duplicate extensions")
    }
    let mutable server_hello_bytes: [byte] = nil
    (server_hello_bytes, err) = hex::decode_string("02000030030300000000000000000000000000000000000000000000000000000000000000000000000000080005000000050000")
    if err != nil {
        t.common.fatalf("failed to decode test ServerHello: %s", err)
    }
    let mutable server_hello_copy = ServerHelloMsg {}
    if server_hello_copy.unmarshal(server_hello_bytes) {
        t.common.fatal("Unmarshaled ServerHello with duplicate extensions")
    }
}

export function test_ech_remove_outer_psk(mutable t: &testing::T) {
    let r = rand::new(rand::new_source(0))
    for tc in [struct { name: string, ech_inner: boolean, ech_ext: [byte], expect_removed: boolean } { name: "echInner true", ech_inner: true, expect_removed: false }, struct { name: string, ech_inner: boolean, ech_ext: [byte], expect_removed: boolean } { name: "echInner true, no ech ext", ech_inner: true, expect_removed: false }, struct { name: string, ech_inner: boolean, ech_ext: [byte], expect_removed: boolean } {
        name: "echInner true, ech ext present",
        ech_inner: true,
        ech_ext: [254],
        expect_removed: false,
    }, struct { name: string, ech_inner: boolean, ech_ext: [byte], expect_removed: boolean } {
        name: "echInner true, ech ext present, inner ech sentinel",
        ech_inner: true,
        ech_ext: [INNER_ECH_EXT as byte],
        expect_removed: false,
    }, struct { name: string, ech_inner: boolean, ech_ext: [byte], expect_removed: boolean } { name: "echInner false, no ech ext", ech_inner: false, expect_removed: false }, struct { name: string, ech_inner: boolean, ech_ext: [byte], expect_removed: boolean } {
        name: "echInner false, ech ext present",
        ech_inner: false,
        ech_ext: [254],
        expect_removed: true,
    }, struct { name: string, ech_inner: boolean, ech_ext: [byte], expect_removed: boolean } {
        name: "echInner false, ech ext present, inner ech sentinel",
        ech_inner: false,
        ech_ext: [INNER_ECH_EXT as byte],
        expect_removed: false,
    }] {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable ch = assert_as<&ClientHelloMsg>((&ClientHelloMsg {}).generate(r, 0).interface())
            ch.psk_binders = ["test" as [byte]]
            ch.psk_identities = [PskIdentity { label: "test" as [byte] }]
            ch.encrypted_client_hello = tc.ech_ext
            let (b, err) = ch.marshal_msg(tc.ech_inner)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable rch = ClientHelloMsg {}
            if not rch.unmarshal(b) {
                t.common.fatal("Failed to unmarshal ClientHello")
            }
            if tc.expect_removed {
                if rch.psk_identities != nil {
                    t.common.error("expected PSK identities to be removed")
                }
                if rch.psk_binders != nil {
                    t.common.error("expected PSK binders to be removed")
                }
            } else {
                if rch.psk_identities == nil {
                    t.common.error("expected PSK identities to be present")
                }
                if rch.psk_binders == nil {
                    t.common.error("expected PSK binders to be present")
                }
            }
        })
    }
}
