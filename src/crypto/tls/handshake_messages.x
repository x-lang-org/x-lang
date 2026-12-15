// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/tls/handshake_messages.x
module tls

import bytes
import errors
import fmt
import slices
import strings
import "golang.org/x/crypto/cryptobyte"

// The marshalingFunction type is an adapter to allow the use of ordinary
// functions as cryptobyte.MarshalingValue.
type MarshalingFunction = (&cryptobyte::Builder) -> Error

export function (f: MarshalingFunction).marshal(b: &cryptobyte::Builder) -> Error {
    return f(b)
}

// add_bytes_with_length appends a sequence of bytes to the cryptobyte.Builder. If
// the length of the sequence is not the value specified, it produces an error.
function add_bytes_with_length(mutable b: &cryptobyte::Builder, v: [byte], n: integer) {
    b.add_value(function(mutable b: &cryptobyte::Builder) -> Error {
        if v.length() != n {
            return fmt::errorf("invalid value length: expected %d, got %d", n, v.length())
        }
        b.add_bytes(v)
        return nil
    } as MarshalingFunction)
}

// add_uint64 appends a big-endian, 64-bit value to the cryptobyte.Builder.
function add_uint64(mutable b: &cryptobyte::Builder, v: uint64) {
    b.add_uint32((v >> 32) as uint32)
    b.add_uint32(v as uint32)
}

// read_uint64 decodes a big-endian, 64-bit value into out and advances over it.
// It reports whether the read was successful.
function read_uint64(mutable s: &cryptobyte::StringValue, mutable out: &uint64) -> boolean {
    let mutable hi: uint32 = 0
    let mutable lo: uint32 = 0
    if not s.read_uint32(&hi) or not s.read_uint32(&lo) {
        return false
    }
    *out = ((hi as uint64) << 32) | (lo as uint64)
    return true
}

// read_uint8_length_prefixed acts like s.ReadUint8LengthPrefixed, but targets a
// [byte] instead of a cryptobyte.String.
function read_uint8_length_prefixed(mutable s: &cryptobyte::StringValue, out: &[byte]) -> boolean {
    return s.read_uint8_length_prefixed(out as &cryptobyte::StringValue)
}

// read_uint16_length_prefixed acts like s.ReadUint16LengthPrefixed, but targets a
// [byte] instead of a cryptobyte.String.
function read_uint16_length_prefixed(mutable s: &cryptobyte::StringValue, out: &[byte]) -> boolean {
    return s.read_uint16_length_prefixed(out as &cryptobyte::StringValue)
}

// read_uint24_length_prefixed acts like s.ReadUint24LengthPrefixed, but targets a
// [byte] instead of a cryptobyte.String.
function read_uint24_length_prefixed(mutable s: &cryptobyte::StringValue, out: &[byte]) -> boolean {
    return s.read_uint24_length_prefixed(out as &cryptobyte::StringValue)
}

struct ClientHelloMsg {
    original: [byte],
    vers: uint16,
    random: [byte],
    session_id: [byte],
    cipher_suites: [uint16],
    compression_methods: [uint8],
    server_name: string,
    ocsp_stapling: boolean,
    supported_curves: [CurveID],
    supported_points: [uint8],
    ticket_supported: boolean,
    session_ticket: [uint8],
    supported_signature_algorithms: [SignatureScheme],
    supported_signature_algorithms_cert: [SignatureScheme],
    secure_renegotiation_supported: boolean,
    secure_renegotiation: [byte],
    extended_master_secret: boolean,
    alpn_protocols: [string],
    scts: boolean,
    supported_versions: [uint16],
    cookie: [byte],
    key_shares: [KeyShare],
    early_data: boolean,
    psk_modes: [uint8],
    psk_identities: [PskIdentity],
    psk_binders: [[byte]],
    quic_transport_parameters: [byte],
    encrypted_client_hello: [byte],
    extensions: [uint16],
}

function (m: &ClientHelloMsg).marshal_msg(ech_inner: boolean) -> ([byte], Error) {
    let mutable exts = cryptobyte::Builder {}
    if m.server_name.length() > 0 {
        exts.add_uint16(EXTENSION_SERVER_NAME)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_uint8(0)
                exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                    exts.add_bytes(m.server_name as [byte])
                })
            })
        })
    }
    if m.supported_points.length() > 0 and not ech_inner {
        exts.add_uint16(EXTENSION_SUPPORTED_POINTS)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint8_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_bytes(m.supported_points)
            })
        })
    }
    if m.ticket_supported and not ech_inner {
        exts.add_uint16(EXTENSION_SESSION_TICKET)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_bytes(m.session_ticket)
        })
    }
    if m.secure_renegotiation_supported and not ech_inner {
        exts.add_uint16(EXTENSION_RENEGOTIATION_INFO)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint8_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_bytes(m.secure_renegotiation)
            })
        })
    }
    if m.extended_master_secret and not ech_inner {
        exts.add_uint16(EXTENSION_EXTENDED_MASTER_SECRET)
        exts.add_uint16(0)
    }
    if m.scts {
        exts.add_uint16(EXTENSION_SCT)
        exts.add_uint16(0)
    }
    if m.early_data {
        exts.add_uint16(EXTENSION_EARLY_DATA)
        exts.add_uint16(0)
    }
    if m.quic_transport_parameters != nil {
        exts.add_uint16(EXTENSION_QUIC_TRANSPORT_PARAMETERS)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_bytes(m.quic_transport_parameters)
        })
    }
    if m.encrypted_client_hello.length() > 0 {
        exts.add_uint16(EXTENSION_ENCRYPTED_CLIENT_HELLO)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_bytes(m.encrypted_client_hello)
        })
    }
    let mutable ech_outer_exts: [uint16] = nil
    if m.ocsp_stapling {
        if ech_inner {
            ech_outer_exts = ech_outer_exts.appending(EXTENSION_STATUS_REQUEST)
        } else {
            exts.add_uint16(EXTENSION_STATUS_REQUEST)
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_uint8(1)
                exts.add_uint16(0)
                exts.add_uint16(0)
            })
        }
    }
    if m.supported_curves.length() > 0 {
        if ech_inner {
            ech_outer_exts = ech_outer_exts.appending(EXTENSION_SUPPORTED_CURVES)
        } else {
            exts.add_uint16(EXTENSION_SUPPORTED_CURVES)
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                    for curve in m.supported_curves {
                        exts.add_uint16(curve as uint16)
                    }
                })
            })
        }
    }
    if m.supported_signature_algorithms.length() > 0 {
        if ech_inner {
            ech_outer_exts = ech_outer_exts.appending(EXTENSION_SIGNATURE_ALGORITHMS)
        } else {
            exts.add_uint16(EXTENSION_SIGNATURE_ALGORITHMS)
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                    for sig_algo in m.supported_signature_algorithms {
                        exts.add_uint16(sig_algo as uint16)
                    }
                })
            })
        }
    }
    if m.supported_signature_algorithms_cert.length() > 0 {
        if ech_inner {
            ech_outer_exts = ech_outer_exts.appending(EXTENSION_SIGNATURE_ALGORITHMS_CERT)
        } else {
            exts.add_uint16(EXTENSION_SIGNATURE_ALGORITHMS_CERT)
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                    for sig_algo in m.supported_signature_algorithms_cert {
                        exts.add_uint16(sig_algo as uint16)
                    }
                })
            })
        }
    }
    if m.alpn_protocols.length() > 0 {
        if ech_inner {
            ech_outer_exts = ech_outer_exts.appending(EXTENSION_ALPN)
        } else {
            exts.add_uint16(EXTENSION_ALPN)
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                    for proto in m.alpn_protocols {
                        exts.add_uint8_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                            exts.add_bytes(proto as [byte])
                        })
                    }
                })
            })
        }
    }
    if m.supported_versions.length() > 0 {
        if ech_inner {
            ech_outer_exts = ech_outer_exts.appending(EXTENSION_SUPPORTED_VERSIONS)
        } else {
            exts.add_uint16(EXTENSION_SUPPORTED_VERSIONS)
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_uint8_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                    for vers in m.supported_versions {
                        exts.add_uint16(vers)
                    }
                })
            })
        }
    }
    if m.cookie.length() > 0 {
        if ech_inner {
            ech_outer_exts = ech_outer_exts.appending(EXTENSION_COOKIE)
        } else {
            exts.add_uint16(EXTENSION_COOKIE)
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                    exts.add_bytes(m.cookie)
                })
            })
        }
    }
    if m.key_shares.length() > 0 {
        if ech_inner {
            ech_outer_exts = ech_outer_exts.appending(EXTENSION_KEY_SHARE)
        } else {
            exts.add_uint16(EXTENSION_KEY_SHARE)
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                    for ks in m.key_shares {
                        exts.add_uint16(ks.group as uint16)
                        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                            exts.add_bytes(ks.data)
                        })
                    }
                })
            })
        }
    }
    if m.psk_modes.length() > 0 {
        if ech_inner {
            ech_outer_exts = ech_outer_exts.appending(EXTENSION_PSK_MODES)
        } else {
            exts.add_uint16(EXTENSION_PSK_MODES)
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_uint8_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                    exts.add_bytes(m.psk_modes)
                })
            })
        }
    }
    if ech_outer_exts.length() > 0 and ech_inner {
        exts.add_uint16(EXTENSION_ECH_OUTER_EXTENSIONS)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint8_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                for e in ech_outer_exts {
                    exts.add_uint16(e)
                }
            })
        })
    }
    if m.psk_identities.length() > 0 and (ech_inner or m.encrypted_client_hello.length() == 0 or bytes::equal(m.encrypted_client_hello, [INNER_ECH_EXT as byte])) {
        exts.add_uint16(EXTENSION_PRE_SHARED_KEY)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                for psk in m.psk_identities {
                    exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                        exts.add_bytes(psk.label)
                    })
                    exts.add_uint32(psk.obfuscated_ticket_age)
                }
            })
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                for binder in m.psk_binders {
                    exts.add_uint8_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                        exts.add_bytes(binder)
                    })
                }
            })
        })
    }
    let (ext_bytes, err) = exts.bytes()
    if err != nil {
        return (nil, err)
    }
    let mutable b = cryptobyte::Builder {}
    b.add_uint8(TYPE_CLIENT_HELLO)
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_uint16(m.vers)
        add_bytes_with_length(b, m.random, 32)
        b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            if not ech_inner {
                b.add_bytes(m.session_id)
            }
        })
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            for suite in m.cipher_suites {
                b.add_uint16(suite)
            }
        })
        b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_bytes(m.compression_methods)
        })
        if ext_bytes.length() > 0 {
            b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                b.add_bytes(ext_bytes)
            })
        }
    })
    return b.bytes()
}

function (mutable m: &ClientHelloMsg).marshal() -> ([byte], Error) {
    return m.marshal_msg(false)
}

// ClientHelloMsg.marshal_without_binders returns the ClientHello through the
// PreSharedKeyExtension.identities field, according to RFC 8446, Section
// 4.2.11.2. Note that m.pskBinders must be set to slices of the correct length.
function (mutable m: &ClientHelloMsg).marshal_without_binders() -> ([byte], Error) {
    let mutable binders_len = 2
    for binder in m.psk_binders {
        binders_len += 1
        binders_len += binder.length()
    }
    let mutable full_message: [byte] = nil
    if m.original != nil {
        full_message = m.original
    } else {
        let mutable err: Error = nil
        (full_message, err) = m.marshal()
        if err != nil {
            return (nil, err)
        }
    }
    return (full_message[..<full_message.length() - binders_len], nil)
}

// ClientHelloMsg.update_binders updates the m.pskBinders field. The supplied binders must have
// the same length as the current m.pskBinders.
function (mutable m: &ClientHelloMsg).update_binders(psk_binders: [[byte]]) -> Error {
    if psk_binders.length() != m.psk_binders.length() {
        return errors::new("tls: internal error: pskBinders length mismatch")
    }
    for i in 0..<m.psk_binders.length() {
        if psk_binders[i].length() != m.psk_binders[i].length() {
            return errors::new("tls: internal error: pskBinders length mismatch")
        }
    }
    m.psk_binders = psk_binders
    return nil
}

function (mutable m: &ClientHelloMsg).unmarshal(data: [byte]) -> boolean {
    *m = ClientHelloMsg { original: data }
    let mutable s = data as cryptobyte::StringValue
    if not s.skip(4) or not s.read_uint16(&m.vers) or not s.read_bytes(&m.random, 32) or not read_uint8_length_prefixed(&s, &m.session_id) {
        return false
    }
    let mutable cipher_suites: cryptobyte::StringValue = nil
    if not s.read_uint16_length_prefixed(&cipher_suites) {
        return false
    }
    m.cipher_suites = ([uint16])::with_length(0)
    m.secure_renegotiation_supported = false
    while not cipher_suites.empty() {
        let mutable suite: uint16 = 0
        if not cipher_suites.read_uint16(&suite) {
            return false
        }
        if suite == SCSV_RENEGOTIATION {
            m.secure_renegotiation_supported = true
        }
        m.cipher_suites = m.cipher_suites.appending(suite)
    }
    if not read_uint8_length_prefixed(&s, &m.compression_methods) {
        return false
    }
    if s.empty() {
        return true
    }
    let mutable extensions: cryptobyte::StringValue = nil
    if not s.read_uint16_length_prefixed(&extensions) or not s.empty() {
        return false
    }
    let mutable seen_exts = ({uint16: boolean})::new()
    while not extensions.empty() {
        let mutable extension: uint16 = 0
        let mutable ext_data: cryptobyte::StringValue = nil
        if not extensions.read_uint16(&extension) or not extensions.read_uint16_length_prefixed(&ext_data) {
            return false
        }
        if seen_exts[extension] {
            return false
        }
        seen_exts[extension] = true
        m.extensions = m.extensions.appending(extension)
        when extension is {
            EXTENSION_SERVER_NAME => {
                let mutable name_list: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&name_list) or name_list.empty() {
                    return false
                }
                while not name_list.empty() {
                    let mutable name_type: uint8 = 0
                    let mutable server_name: cryptobyte::StringValue = nil
                    if not name_list.read_uint8(&name_type) or not name_list.read_uint16_length_prefixed(&server_name) or server_name.empty() {
                        return false
                    }
                    if name_type != 0 {
                        continue
                    }
                    if m.server_name.length() != 0 {
                        return false
                    }
                    m.server_name = server_name as string
                    if strings::has_suffix(m.server_name, ".") {
                        return false
                    }
                }
            }
            EXTENSION_STATUS_REQUEST => {
                let mutable status_type: uint8 = 0
                let mutable ignored: cryptobyte::StringValue = nil
                if not ext_data.read_uint8(&status_type) or not ext_data.read_uint16_length_prefixed(&ignored) or not ext_data.read_uint16_length_prefixed(&ignored) {
                    return false
                }
                m.ocsp_stapling = status_type == STATUS_TYPE_OCSP
            }
            EXTENSION_SUPPORTED_CURVES => {
                let mutable curves: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&curves) or curves.empty() {
                    return false
                }
                while not curves.empty() {
                    let mutable curve: uint16 = 0
                    if not curves.read_uint16(&curve) {
                        return false
                    }
                    m.supported_curves = m.supported_curves.appending(curve as CurveID)
                }
            }
            EXTENSION_SUPPORTED_POINTS => {
                if not read_uint8_length_prefixed(&ext_data, &m.supported_points) or m.supported_points.length() == 0 {
                    return false
                }
            }
            EXTENSION_SESSION_TICKET => {
                m.ticket_supported = true
                ext_data.read_bytes(&m.session_ticket, ext_data.length())
            }
            EXTENSION_SIGNATURE_ALGORITHMS => {
                let mutable sig_and_algs: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&sig_and_algs) or sig_and_algs.empty() {
                    return false
                }
                while not sig_and_algs.empty() {
                    let mutable sig_and_alg: uint16 = 0
                    if not sig_and_algs.read_uint16(&sig_and_alg) {
                        return false
                    }
                    m.supported_signature_algorithms = m.supported_signature_algorithms.appending(sig_and_alg as SignatureScheme)
                }
            }
            EXTENSION_SIGNATURE_ALGORITHMS_CERT => {
                let mutable sig_and_algs: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&sig_and_algs) or sig_and_algs.empty() {
                    return false
                }
                while not sig_and_algs.empty() {
                    let mutable sig_and_alg: uint16 = 0
                    if not sig_and_algs.read_uint16(&sig_and_alg) {
                        return false
                    }
                    m.supported_signature_algorithms_cert = m.supported_signature_algorithms_cert.appending(sig_and_alg as SignatureScheme)
                }
            }
            EXTENSION_RENEGOTIATION_INFO => {
                if not read_uint8_length_prefixed(&ext_data, &m.secure_renegotiation) {
                    return false
                }
                m.secure_renegotiation_supported = true
            }
            EXTENSION_EXTENDED_MASTER_SECRET => {
                m.extended_master_secret = true
            }
            EXTENSION_ALPN => {
                let mutable proto_list: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&proto_list) or proto_list.empty() {
                    return false
                }
                while not proto_list.empty() {
                    let mutable proto: cryptobyte::StringValue = nil
                    if not proto_list.read_uint8_length_prefixed(&proto) or proto.empty() {
                        return false
                    }
                    m.alpn_protocols = m.alpn_protocols.appending(proto as string)
                }
            }
            EXTENSION_SCT => {
                m.scts = true
            }
            EXTENSION_SUPPORTED_VERSIONS => {
                let mutable vers_list: cryptobyte::StringValue = nil
                if not ext_data.read_uint8_length_prefixed(&vers_list) or vers_list.empty() {
                    return false
                }
                while not vers_list.empty() {
                    let mutable vers: uint16 = 0
                    if not vers_list.read_uint16(&vers) {
                        return false
                    }
                    m.supported_versions = m.supported_versions.appending(vers)
                }
            }
            EXTENSION_COOKIE => {
                if not read_uint16_length_prefixed(&ext_data, &m.cookie) or m.cookie.length() == 0 {
                    return false
                }
            }
            EXTENSION_KEY_SHARE => {
                let mutable client_shares: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&client_shares) {
                    return false
                }
                while not client_shares.empty() {
                    let mutable ks = KeyShare {}
                    if not client_shares.read_uint16((&ks.group) as &uint16) or not read_uint16_length_prefixed(&client_shares, &ks.data) or ks.data.length() == 0 {
                        return false
                    }
                    m.key_shares = m.key_shares.appending(ks)
                }
            }
            EXTENSION_EARLY_DATA => {
                m.early_data = true
            }
            EXTENSION_PSK_MODES => {
                if not read_uint8_length_prefixed(&ext_data, &m.psk_modes) {
                    return false
                }
            }
            EXTENSION_QUIC_TRANSPORT_PARAMETERS => {
                m.quic_transport_parameters = ([byte])::with_length(ext_data.length())
                if not ext_data.copy_bytes(m.quic_transport_parameters) {
                    return false
                }
            }
            EXTENSION_PRE_SHARED_KEY => {
                if not extensions.empty() {
                    return false
                }
                let mutable identities: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&identities) or identities.empty() {
                    return false
                }
                while not identities.empty() {
                    let mutable psk = PskIdentity {}
                    if not read_uint16_length_prefixed(&identities, &psk.label) or not identities.read_uint32(&psk.obfuscated_ticket_age) or psk.label.length() == 0 {
                        return false
                    }
                    m.psk_identities = m.psk_identities.appending(psk)
                }
                let mutable binders: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&binders) or binders.empty() {
                    return false
                }
                while not binders.empty() {
                    let mutable binder: [byte] = nil
                    if not read_uint8_length_prefixed(&binders, &binder) or binder.length() == 0 {
                        return false
                    }
                    m.psk_binders = m.psk_binders.appending(binder)
                }
            }
            EXTENSION_ENCRYPTED_CLIENT_HELLO => {
                if not ext_data.read_bytes(&m.encrypted_client_hello, ext_data.length()) {
                    return false
                }
            }
            _ => {
                continue
            }
        }
        if not ext_data.empty() {
            return false
        }
    }
    return true
}

function (m: &ClientHelloMsg).original_bytes() -> [byte] {
    return m.original
}

function (m: &ClientHelloMsg).clone() -> &ClientHelloMsg {
    return &ClientHelloMsg {
        original: slices::clone(m.original),
        vers: m.vers,
        random: slices::clone(m.random),
        session_id: slices::clone(m.session_id),
        cipher_suites: slices::clone(m.cipher_suites),
        compression_methods: slices::clone(m.compression_methods),
        server_name: m.server_name,
        ocsp_stapling: m.ocsp_stapling,
        supported_curves: slices::clone(m.supported_curves),
        supported_points: slices::clone(m.supported_points),
        ticket_supported: m.ticket_supported,
        session_ticket: slices::clone(m.session_ticket),
        supported_signature_algorithms: slices::clone(m.supported_signature_algorithms),
        supported_signature_algorithms_cert: slices::clone(m.supported_signature_algorithms_cert),
        secure_renegotiation_supported: m.secure_renegotiation_supported,
        secure_renegotiation: slices::clone(m.secure_renegotiation),
        extended_master_secret: m.extended_master_secret,
        alpn_protocols: slices::clone(m.alpn_protocols),
        scts: m.scts,
        supported_versions: slices::clone(m.supported_versions),
        cookie: slices::clone(m.cookie),
        key_shares: slices::clone(m.key_shares),
        early_data: m.early_data,
        psk_modes: slices::clone(m.psk_modes),
        psk_identities: slices::clone(m.psk_identities),
        psk_binders: slices::clone(m.psk_binders),
        quic_transport_parameters: slices::clone(m.quic_transport_parameters),
        encrypted_client_hello: slices::clone(m.encrypted_client_hello),
    }
}

struct ServerHelloMsg {
    original: [byte],
    vers: uint16,
    random: [byte],
    session_id: [byte],
    cipher_suite: uint16,
    compression_method: uint8,
    ocsp_stapling: boolean,
    ticket_supported: boolean,
    secure_renegotiation_supported: boolean,
    secure_renegotiation: [byte],
    extended_master_secret: boolean,
    alpn_protocol: string,
    scts: [[byte]],
    supported_version: uint16,
    server_share: KeyShare,
    selected_identity_present: boolean,
    selected_identity: uint16,
    supported_points: [uint8],
    encrypted_client_hello: [byte],
    server_name_ack: boolean,
    cookie: [byte],
    selected_group: CurveID,
}

function (m: &ServerHelloMsg).marshal() -> ([byte], Error) {
    let mutable exts = cryptobyte::Builder {}
    if m.ocsp_stapling {
        exts.add_uint16(EXTENSION_STATUS_REQUEST)
        exts.add_uint16(0)
    }
    if m.ticket_supported {
        exts.add_uint16(EXTENSION_SESSION_TICKET)
        exts.add_uint16(0)
    }
    if m.secure_renegotiation_supported {
        exts.add_uint16(EXTENSION_RENEGOTIATION_INFO)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint8_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_bytes(m.secure_renegotiation)
            })
        })
    }
    if m.extended_master_secret {
        exts.add_uint16(EXTENSION_EXTENDED_MASTER_SECRET)
        exts.add_uint16(0)
    }
    if m.alpn_protocol.length() > 0 {
        exts.add_uint16(EXTENSION_ALPN)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_uint8_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                    exts.add_bytes(m.alpn_protocol as [byte])
                })
            })
        })
    }
    if m.scts.length() > 0 {
        exts.add_uint16(EXTENSION_SCT)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                for sct in m.scts {
                    exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                        exts.add_bytes(sct)
                    })
                }
            })
        })
    }
    if m.supported_version != 0 {
        exts.add_uint16(EXTENSION_SUPPORTED_VERSIONS)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint16(m.supported_version)
        })
    }
    if m.server_share.group != 0 {
        exts.add_uint16(EXTENSION_KEY_SHARE)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint16(m.server_share.group as uint16)
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_bytes(m.server_share.data)
            })
        })
    }
    if m.selected_identity_present {
        exts.add_uint16(EXTENSION_PRE_SHARED_KEY)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint16(m.selected_identity)
        })
    }
    if m.cookie.length() > 0 {
        exts.add_uint16(EXTENSION_COOKIE)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_bytes(m.cookie)
            })
        })
    }
    if m.selected_group != 0 {
        exts.add_uint16(EXTENSION_KEY_SHARE)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint16(m.selected_group as uint16)
        })
    }
    if m.supported_points.length() > 0 {
        exts.add_uint16(EXTENSION_SUPPORTED_POINTS)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_uint8_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
                exts.add_bytes(m.supported_points)
            })
        })
    }
    if m.encrypted_client_hello.length() > 0 {
        exts.add_uint16(EXTENSION_ENCRYPTED_CLIENT_HELLO)
        exts.add_uint16_length_prefixed(function(mutable exts: &cryptobyte::Builder) {
            exts.add_bytes(m.encrypted_client_hello)
        })
    }
    if m.server_name_ack {
        exts.add_uint16(EXTENSION_SERVER_NAME)
        exts.add_uint16(0)
    }
    let (ext_bytes, err) = exts.bytes()
    if err != nil {
        return (nil, err)
    }
    let mutable b = cryptobyte::Builder {}
    b.add_uint8(TYPE_SERVER_HELLO)
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_uint16(m.vers)
        add_bytes_with_length(b, m.random, 32)
        b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_bytes(m.session_id)
        })
        b.add_uint16(m.cipher_suite)
        b.add_uint8(m.compression_method)
        if ext_bytes.length() > 0 {
            b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                b.add_bytes(ext_bytes)
            })
        }
    })
    return b.bytes()
}

function (mutable m: &ServerHelloMsg).unmarshal(data: [byte]) -> boolean {
    *m = ServerHelloMsg { original: data }
    let mutable s = data as cryptobyte::StringValue
    if not s.skip(4) or not s.read_uint16(&m.vers) or not s.read_bytes(&m.random, 32) or not read_uint8_length_prefixed(&s, &m.session_id) or not s.read_uint16(&m.cipher_suite) or not s.read_uint8(&m.compression_method) {
        return false
    }
    if s.empty() {
        return true
    }
    let mutable extensions: cryptobyte::StringValue = nil
    if not s.read_uint16_length_prefixed(&extensions) or not s.empty() {
        return false
    }
    let mutable seen_exts = ({uint16: boolean})::new()
    while not extensions.empty() {
        let mutable extension: uint16 = 0
        let mutable ext_data: cryptobyte::StringValue = nil
        if not extensions.read_uint16(&extension) or not extensions.read_uint16_length_prefixed(&ext_data) {
            return false
        }
        if seen_exts[extension] {
            return false
        }
        seen_exts[extension] = true
        when extension is {
            EXTENSION_STATUS_REQUEST => {
                m.ocsp_stapling = true
            }
            EXTENSION_SESSION_TICKET => {
                m.ticket_supported = true
            }
            EXTENSION_RENEGOTIATION_INFO => {
                if not read_uint8_length_prefixed(&ext_data, &m.secure_renegotiation) {
                    return false
                }
                m.secure_renegotiation_supported = true
            }
            EXTENSION_EXTENDED_MASTER_SECRET => {
                m.extended_master_secret = true
            }
            EXTENSION_ALPN => {
                let mutable proto_list: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&proto_list) or proto_list.empty() {
                    return false
                }
                let mutable proto: cryptobyte::StringValue = nil
                if not proto_list.read_uint8_length_prefixed(&proto) or proto.empty() or not proto_list.empty() {
                    return false
                }
                m.alpn_protocol = proto as string
            }
            EXTENSION_SCT => {
                let mutable sct_list: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&sct_list) or sct_list.empty() {
                    return false
                }
                while not sct_list.empty() {
                    let mutable sct: [byte] = nil
                    if not read_uint16_length_prefixed(&sct_list, &sct) or sct.length() == 0 {
                        return false
                    }
                    m.scts = m.scts.appending(sct)
                }
            }
            EXTENSION_SUPPORTED_VERSIONS => {
                if not ext_data.read_uint16(&m.supported_version) {
                    return false
                }
            }
            EXTENSION_COOKIE => {
                if not read_uint16_length_prefixed(&ext_data, &m.cookie) or m.cookie.length() == 0 {
                    return false
                }
            }
            EXTENSION_KEY_SHARE => {
                if ext_data.length() == 2 {
                    if not ext_data.read_uint16((&m.selected_group) as &uint16) {
                        return false
                    }
                } else {
                    if not ext_data.read_uint16((&m.server_share.group) as &uint16) or not read_uint16_length_prefixed(&ext_data, &m.server_share.data) {
                        return false
                    }
                }
            }
            EXTENSION_PRE_SHARED_KEY => {
                m.selected_identity_present = true
                if not ext_data.read_uint16(&m.selected_identity) {
                    return false
                }
            }
            EXTENSION_SUPPORTED_POINTS => {
                if not read_uint8_length_prefixed(&ext_data, &m.supported_points) or m.supported_points.length() == 0 {
                    return false
                }
            }
            EXTENSION_ENCRYPTED_CLIENT_HELLO => {
                m.encrypted_client_hello = ([byte])::with_length(ext_data.length())
                if not ext_data.copy_bytes(m.encrypted_client_hello) {
                    return false
                }
            }
            EXTENSION_SERVER_NAME => {
                if ext_data.length() != 0 {
                    return false
                }
                m.server_name_ack = true
            }
            _ => {
                continue
            }
        }
        if not ext_data.empty() {
            return false
        }
    }
    return true
}

function (m: &ServerHelloMsg).original_bytes() -> [byte] {
    return m.original
}

struct EncryptedExtensionsMsg {
    alpn_protocol: string,
    quic_transport_parameters: [byte],
    early_data: boolean,
    ech_retry_configs: [byte],
    server_name_ack: boolean,
}

function (m: &EncryptedExtensionsMsg).marshal() -> ([byte], Error) {
    let mutable b = cryptobyte::Builder {}
    b.add_uint8(TYPE_ENCRYPTED_EXTENSIONS)
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            if m.alpn_protocol.length() > 0 {
                b.add_uint16(EXTENSION_ALPN)
                b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                    b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                        b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                            b.add_bytes(m.alpn_protocol as [byte])
                        })
                    })
                })
            }
            if m.quic_transport_parameters != nil {
                b.add_uint16(EXTENSION_QUIC_TRANSPORT_PARAMETERS)
                b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                    b.add_bytes(m.quic_transport_parameters)
                })
            }
            if m.early_data {
                b.add_uint16(EXTENSION_EARLY_DATA)
                b.add_uint16(0)
            }
            if m.ech_retry_configs.length() > 0 {
                b.add_uint16(EXTENSION_ENCRYPTED_CLIENT_HELLO)
                b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                    b.add_bytes(m.ech_retry_configs)
                })
            }
            if m.server_name_ack {
                b.add_uint16(EXTENSION_SERVER_NAME)
                b.add_uint16(0)
            }
        })
    })
    return b.bytes()
}

function (mutable m: &EncryptedExtensionsMsg).unmarshal(data: [byte]) -> boolean {
    *m = EncryptedExtensionsMsg {}
    let mutable s = data as cryptobyte::StringValue
    let mutable extensions: cryptobyte::StringValue = nil
    if not s.skip(4) or not s.read_uint16_length_prefixed(&extensions) or not s.empty() {
        return false
    }
    let mutable seen_exts = ({uint16: boolean})::new()
    while not extensions.empty() {
        let mutable extension: uint16 = 0
        let mutable ext_data: cryptobyte::StringValue = nil
        if not extensions.read_uint16(&extension) or not extensions.read_uint16_length_prefixed(&ext_data) {
            return false
        }
        if seen_exts[extension] {
            return false
        }
        seen_exts[extension] = true
        when extension is {
            EXTENSION_ALPN => {
                let mutable proto_list: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&proto_list) or proto_list.empty() {
                    return false
                }
                let mutable proto: cryptobyte::StringValue = nil
                if not proto_list.read_uint8_length_prefixed(&proto) or proto.empty() or not proto_list.empty() {
                    return false
                }
                m.alpn_protocol = proto as string
            }
            EXTENSION_QUIC_TRANSPORT_PARAMETERS => {
                m.quic_transport_parameters = ([byte])::with_length(ext_data.length())
                if not ext_data.copy_bytes(m.quic_transport_parameters) {
                    return false
                }
            }
            EXTENSION_EARLY_DATA => {
                m.early_data = true
            }
            EXTENSION_ENCRYPTED_CLIENT_HELLO => {
                m.ech_retry_configs = ([byte])::with_length(ext_data.length())
                if not ext_data.copy_bytes(m.ech_retry_configs) {
                    return false
                }
            }
            EXTENSION_SERVER_NAME => {
                if ext_data.length() != 0 {
                    return false
                }
                m.server_name_ack = true
            }
            _ => {
                continue
            }
        }
        if not ext_data.empty() {
            return false
        }
    }
    return true
}

struct EndOfEarlyDataMsg {}

function (m: &EndOfEarlyDataMsg).marshal() -> ([byte], Error) {
    let mutable x = ([byte])::with_length(4)
    x[0] = TYPE_END_OF_EARLY_DATA
    return (x, nil)
}

function (m: &EndOfEarlyDataMsg).unmarshal(data: [byte]) -> boolean {
    return data.length() == 4
}

struct KeyUpdateMsg {
    update_requested: boolean,
}

function (m: &KeyUpdateMsg).marshal() -> ([byte], Error) {
    let mutable b = cryptobyte::Builder {}
    b.add_uint8(TYPE_KEY_UPDATE)
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        if m.update_requested {
            b.add_uint8(1)
        } else {
            b.add_uint8(0)
        }
    })
    return b.bytes()
}

function (mutable m: &KeyUpdateMsg).unmarshal(data: [byte]) -> boolean {
    let mutable s = data as cryptobyte::StringValue
    let mutable update_requested: uint8 = 0
    if not s.skip(4) or not s.read_uint8(&update_requested) or not s.empty() {
        return false
    }
    when update_requested is {
        0 => {
            m.update_requested = false
        }
        1 => {
            m.update_requested = true
        }
        _ => {
            return false
        }
    }
    return true
}

struct NewSessionTicketMsgTLS13 {
    lifetime: uint32,
    age_add: uint32,
    nonce: [byte],
    label: [byte],
    max_early_data: uint32,
}

function (m: &NewSessionTicketMsgTLS13).marshal() -> ([byte], Error) {
    let mutable b = cryptobyte::Builder {}
    b.add_uint8(TYPE_NEW_SESSION_TICKET)
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_uint32(m.lifetime)
        b.add_uint32(m.age_add)
        b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_bytes(m.nonce)
        })
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_bytes(m.label)
        })
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            if m.max_early_data > 0 {
                b.add_uint16(EXTENSION_EARLY_DATA)
                b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                    b.add_uint32(m.max_early_data)
                })
            }
        })
    })
    return b.bytes()
}

function (mutable m: &NewSessionTicketMsgTLS13).unmarshal(data: [byte]) -> boolean {
    *m = NewSessionTicketMsgTLS13 {}
    let mutable s = data as cryptobyte::StringValue
    let mutable extensions: cryptobyte::StringValue = nil
    if not s.skip(4) or not s.read_uint32(&m.lifetime) or not s.read_uint32(&m.age_add) or not read_uint8_length_prefixed(&s, &m.nonce) or not read_uint16_length_prefixed(&s, &m.label) or not s.read_uint16_length_prefixed(&extensions) or not s.empty() {
        return false
    }
    while not extensions.empty() {
        let mutable extension: uint16 = 0
        let mutable ext_data: cryptobyte::StringValue = nil
        if not extensions.read_uint16(&extension) or not extensions.read_uint16_length_prefixed(&ext_data) {
            return false
        }
        when extension is {
            EXTENSION_EARLY_DATA => {
                if not ext_data.read_uint32(&m.max_early_data) {
                    return false
                }
            }
            _ => {
                continue
            }
        }
        if not ext_data.empty() {
            return false
        }
    }
    return true
}

struct CertificateRequestMsgTLS13 {
    ocsp_stapling: boolean,
    scts: boolean,
    supported_signature_algorithms: [SignatureScheme],
    supported_signature_algorithms_cert: [SignatureScheme],
    certificate_authorities: [[byte]],
}

function (m: &CertificateRequestMsgTLS13).marshal() -> ([byte], Error) {
    let mutable b = cryptobyte::Builder {}
    b.add_uint8(TYPE_CERTIFICATE_REQUEST)
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_uint8(0)
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            if m.ocsp_stapling {
                b.add_uint16(EXTENSION_STATUS_REQUEST)
                b.add_uint16(0)
            }
            if m.scts {
                b.add_uint16(EXTENSION_SCT)
                b.add_uint16(0)
            }
            if m.supported_signature_algorithms.length() > 0 {
                b.add_uint16(EXTENSION_SIGNATURE_ALGORITHMS)
                b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                    b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                        for sig_algo in m.supported_signature_algorithms {
                            b.add_uint16(sig_algo as uint16)
                        }
                    })
                })
            }
            if m.supported_signature_algorithms_cert.length() > 0 {
                b.add_uint16(EXTENSION_SIGNATURE_ALGORITHMS_CERT)
                b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                    b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                        for sig_algo in m.supported_signature_algorithms_cert {
                            b.add_uint16(sig_algo as uint16)
                        }
                    })
                })
            }
            if m.certificate_authorities.length() > 0 {
                b.add_uint16(EXTENSION_CERTIFICATE_AUTHORITIES)
                b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                    b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                        for ca in m.certificate_authorities {
                            b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                                b.add_bytes(ca)
                            })
                        }
                    })
                })
            }
        })
    })
    return b.bytes()
}

function (mutable m: &CertificateRequestMsgTLS13).unmarshal(data: [byte]) -> boolean {
    *m = CertificateRequestMsgTLS13 {}
    let mutable s = data as cryptobyte::StringValue
    let mutable context: cryptobyte::StringValue = nil
    let mutable extensions: cryptobyte::StringValue = nil
    if not s.skip(4) or not s.read_uint8_length_prefixed(&context) or not context.empty() or not s.read_uint16_length_prefixed(&extensions) or not s.empty() {
        return false
    }
    while not extensions.empty() {
        let mutable extension: uint16 = 0
        let mutable ext_data: cryptobyte::StringValue = nil
        if not extensions.read_uint16(&extension) or not extensions.read_uint16_length_prefixed(&ext_data) {
            return false
        }
        when extension is {
            EXTENSION_STATUS_REQUEST => {
                m.ocsp_stapling = true
            }
            EXTENSION_SCT => {
                m.scts = true
            }
            EXTENSION_SIGNATURE_ALGORITHMS => {
                let mutable sig_and_algs: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&sig_and_algs) or sig_and_algs.empty() {
                    return false
                }
                while not sig_and_algs.empty() {
                    let mutable sig_and_alg: uint16 = 0
                    if not sig_and_algs.read_uint16(&sig_and_alg) {
                        return false
                    }
                    m.supported_signature_algorithms = m.supported_signature_algorithms.appending(sig_and_alg as SignatureScheme)
                }
            }
            EXTENSION_SIGNATURE_ALGORITHMS_CERT => {
                let mutable sig_and_algs: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&sig_and_algs) or sig_and_algs.empty() {
                    return false
                }
                while not sig_and_algs.empty() {
                    let mutable sig_and_alg: uint16 = 0
                    if not sig_and_algs.read_uint16(&sig_and_alg) {
                        return false
                    }
                    m.supported_signature_algorithms_cert = m.supported_signature_algorithms_cert.appending(sig_and_alg as SignatureScheme)
                }
            }
            EXTENSION_CERTIFICATE_AUTHORITIES => {
                let mutable auths: cryptobyte::StringValue = nil
                if not ext_data.read_uint16_length_prefixed(&auths) or auths.empty() {
                    return false
                }
                while not auths.empty() {
                    let mutable ca: [byte] = nil
                    if not read_uint16_length_prefixed(&auths, &ca) or ca.length() == 0 {
                        return false
                    }
                    m.certificate_authorities = m.certificate_authorities.appending(ca)
                }
            }
            _ => {
                continue
            }
        }
        if not ext_data.empty() {
            return false
        }
    }
    return true
}

struct CertificateMsg {
    certificates: [[byte]],
}

function (m: &CertificateMsg).marshal() -> ([byte], Error) {
    let mutable i: integer = 0
    for slice in m.certificates {
        i += slice.length()
    }
    let length = 3 + 3 * m.certificates.length() + i
    let mutable x = ([byte])::with_length(4 + length)
    x[0] = TYPE_CERTIFICATE
    x[1] = (length >> 16) as uint8
    x[2] = (length >> 8) as uint8
    x[3] = length as uint8
    let certificate_octets = length - 3
    x[4] = (certificate_octets >> 16) as uint8
    x[5] = (certificate_octets >> 8) as uint8
    x[6] = certificate_octets as uint8
    let mutable y = x[7..]
    for slice in m.certificates {
        y[0] = (slice.length() >> 16) as uint8
        y[1] = (slice.length() >> 8) as uint8
        y[2] = slice.length() as uint8
        y[3..].copy_from(slice)
        y = y[3 + slice.length()..]
    }
    return (x, nil)
}

function (mutable m: &CertificateMsg).unmarshal(data: [byte]) -> boolean {
    if data.length() < 7 {
        return false
    }
    let mutable certs_len = ((data[4] as uint32) << 16) | ((data[5] as uint32) << 8) | (data[6] as uint32)
    if data.length() as uint32 != certs_len + 7 {
        return false
    }
    let mutable num_certs = 0
    let mutable d = data[7..]
    while certs_len > 0 {
        if d.length() < 4 {
            return false
        }
        let cert_len = ((d[0] as uint32) << 16) | ((d[1] as uint32) << 8) | (d[2] as uint32)
        if d.length() as uint32 < 3 + cert_len {
            return false
        }
        d = d[3 + cert_len..]
        certs_len -= 3 + cert_len
        num_certs += 1
    }
    m.certificates = ([[byte]])::with_length(num_certs)
    d = data[7..]
    {
        let mutable i = 0
        while i < num_certs {
            let cert_len = ((d[0] as uint32) << 16) | ((d[1] as uint32) << 8) | (d[2] as uint32)
            m.certificates[i] = d[3..<3 + cert_len]
            d = d[3 + cert_len..]
            i += 1
        }
    }
    return true
}

struct CertificateMsgTLS13 {
    certificate: Certificate,
    ocsp_stapling: boolean,
    scts: boolean,
}

function (m: &CertificateMsgTLS13).marshal() -> ([byte], Error) {
    let mutable b = cryptobyte::Builder {}
    b.add_uint8(TYPE_CERTIFICATE)
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_uint8(0)
        let mutable certificate = m.certificate
        if not m.ocsp_stapling {
            certificate.ocsp_staple = nil
        }
        if not m.scts {
            certificate.signed_certificate_timestamps = nil
        }
        marshal_certificate(b, certificate)
    })
    return b.bytes()
}

function marshal_certificate(mutable b: &cryptobyte::Builder, certificate: Certificate) {
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        for (i, cert) in certificate.certificate {
            b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                b.add_bytes(cert)
            })
            b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                if i > 0 {
                    return
                }
                if certificate.ocsp_staple != nil {
                    b.add_uint16(EXTENSION_STATUS_REQUEST)
                    b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                        b.add_uint8(STATUS_TYPE_OCSP)
                        b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                            b.add_bytes(certificate.ocsp_staple)
                        })
                    })
                }
                if certificate.signed_certificate_timestamps != nil {
                    b.add_uint16(EXTENSION_SCT)
                    b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                            for sct in certificate.signed_certificate_timestamps {
                                b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                                    b.add_bytes(sct)
                                })
                            }
                        })
                    })
                }
            })
        }
    })
}

function (mutable m: &CertificateMsgTLS13).unmarshal(data: [byte]) -> boolean {
    *m = CertificateMsgTLS13 {}
    let mutable s = data as cryptobyte::StringValue
    let mutable context: cryptobyte::StringValue = nil
    if not s.skip(4) or not s.read_uint8_length_prefixed(&context) or not context.empty() or not unmarshal_certificate(&s, &m.certificate) or not s.empty() {
        return false
    }
    m.scts = m.certificate.signed_certificate_timestamps != nil
    m.ocsp_stapling = m.certificate.ocsp_staple != nil
    return true
}

function unmarshal_certificate(mutable s: &cryptobyte::StringValue, mutable certificate: &Certificate) -> boolean {
    let mutable cert_list: cryptobyte::StringValue = nil
    if not s.read_uint24_length_prefixed(&cert_list) {
        return false
    }
    while not cert_list.empty() {
        let mutable cert: [byte] = nil
        let mutable extensions: cryptobyte::StringValue = nil
        if not read_uint24_length_prefixed(&cert_list, &cert) or not cert_list.read_uint16_length_prefixed(&extensions) {
            return false
        }
        certificate.certificate = certificate.certificate.appending(cert)
        while not extensions.empty() {
            let mutable extension: uint16 = 0
            let mutable ext_data: cryptobyte::StringValue = nil
            if not extensions.read_uint16(&extension) or not extensions.read_uint16_length_prefixed(&ext_data) {
                return false
            }
            if certificate.certificate.length() > 1 {
                continue
            }
            when extension is {
                EXTENSION_STATUS_REQUEST => {
                    let mutable status_type: uint8 = 0
                    if not ext_data.read_uint8(&status_type) or status_type != STATUS_TYPE_OCSP or not read_uint24_length_prefixed(&ext_data, &certificate.ocsp_staple) or certificate.ocsp_staple.length() == 0 {
                        return false
                    }
                }
                EXTENSION_SCT => {
                    let mutable sct_list: cryptobyte::StringValue = nil
                    if not ext_data.read_uint16_length_prefixed(&sct_list) or sct_list.empty() {
                        return false
                    }
                    while not sct_list.empty() {
                        let mutable sct: [byte] = nil
                        if not read_uint16_length_prefixed(&sct_list, &sct) or sct.length() == 0 {
                            return false
                        }
                        certificate.signed_certificate_timestamps = certificate.signed_certificate_timestamps.appending(sct)
                    }
                }
                _ => {
                    continue
                }
            }
            if not ext_data.empty() {
                return false
            }
        }
    }
    return true
}

struct ServerKeyExchangeMsg {
    key: [byte],
}

function (m: &ServerKeyExchangeMsg).marshal() -> ([byte], Error) {
    let length = m.key.length()
    let mutable x = ([byte])::with_length(length + 4)
    x[0] = TYPE_SERVER_KEY_EXCHANGE
    x[1] = (length >> 16) as uint8
    x[2] = (length >> 8) as uint8
    x[3] = length as uint8
    x[4..].copy_from(m.key)
    return (x, nil)
}

function (mutable m: &ServerKeyExchangeMsg).unmarshal(data: [byte]) -> boolean {
    if data.length() < 4 {
        return false
    }
    m.key = data[4..]
    return true
}

struct CertificateStatusMsg {
    response: [byte],
}

function (m: &CertificateStatusMsg).marshal() -> ([byte], Error) {
    let mutable b = cryptobyte::Builder {}
    b.add_uint8(TYPE_CERTIFICATE_STATUS)
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_uint8(STATUS_TYPE_OCSP)
        b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_bytes(m.response)
        })
    })
    return b.bytes()
}

function (mutable m: &CertificateStatusMsg).unmarshal(data: [byte]) -> boolean {
    let mutable s = data as cryptobyte::StringValue
    let mutable status_type: uint8 = 0
    if not s.skip(4) or not s.read_uint8(&status_type) or status_type != STATUS_TYPE_OCSP or not read_uint24_length_prefixed(&s, &m.response) or m.response.length() == 0 or not s.empty() {
        return false
    }
    return true
}

struct ServerHelloDoneMsg {}

function (m: &ServerHelloDoneMsg).marshal() -> ([byte], Error) {
    let mutable x = ([byte])::with_length(4)
    x[0] = TYPE_SERVER_HELLO_DONE
    return (x, nil)
}

function (m: &ServerHelloDoneMsg).unmarshal(data: [byte]) -> boolean {
    return data.length() == 4
}

struct ClientKeyExchangeMsg {
    ciphertext: [byte],
}

function (m: &ClientKeyExchangeMsg).marshal() -> ([byte], Error) {
    let length = m.ciphertext.length()
    let mutable x = ([byte])::with_length(length + 4)
    x[0] = TYPE_CLIENT_KEY_EXCHANGE
    x[1] = (length >> 16) as uint8
    x[2] = (length >> 8) as uint8
    x[3] = length as uint8
    x[4..].copy_from(m.ciphertext)
    return (x, nil)
}

function (mutable m: &ClientKeyExchangeMsg).unmarshal(data: [byte]) -> boolean {
    if data.length() < 4 {
        return false
    }
    let l = ((data[1] as integer) << 16) | ((data[2] as integer) << 8) | (data[3] as integer)
    if l != data.length() - 4 {
        return false
    }
    m.ciphertext = data[4..]
    return true
}

struct FinishedMsg {
    verify_data: [byte],
}

function (m: &FinishedMsg).marshal() -> ([byte], Error) {
    let mutable b = cryptobyte::Builder {}
    b.add_uint8(TYPE_FINISHED)
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_bytes(m.verify_data)
    })
    return b.bytes()
}

function (mutable m: &FinishedMsg).unmarshal(data: [byte]) -> boolean {
    let mutable s = data as cryptobyte::StringValue
    return s.skip(1) and read_uint24_length_prefixed(&s, &m.verify_data) and s.empty()
}

struct CertificateRequestMsg {
    has_signature_algorithm: boolean,
    certificate_types: [byte],
    supported_signature_algorithms: [SignatureScheme],
    certificate_authorities: [[byte]],
}

function (m: &CertificateRequestMsg).marshal() -> ([byte], Error) {
    let mutable length = 1 + m.certificate_types.length() + 2
    let mutable cas_length = 0
    for ca in m.certificate_authorities {
        cas_length += 2 + ca.length()
    }
    length += cas_length
    if m.has_signature_algorithm {
        length += 2 + 2 * m.supported_signature_algorithms.length()
    }
    let mutable x = ([byte])::with_length(4 + length)
    x[0] = TYPE_CERTIFICATE_REQUEST
    x[1] = (length >> 16) as uint8
    x[2] = (length >> 8) as uint8
    x[3] = length as uint8
    x[4] = m.certificate_types.length() as uint8
    x[5..].copy_from(m.certificate_types)
    let mutable y = x[5 + m.certificate_types.length()..]
    if m.has_signature_algorithm {
        let n = m.supported_signature_algorithms.length() * 2
        y[0] = (n >> 8) as uint8
        y[1] = n as uint8
        y = y[2..]
        for sig_algo in m.supported_signature_algorithms {
            y[0] = (sig_algo >> 8) as uint8
            y[1] = sig_algo as uint8
            y = y[2..]
        }
    }
    y[0] = (cas_length >> 8) as uint8
    y[1] = cas_length as uint8
    y = y[2..]
    for ca in m.certificate_authorities {
        y[0] = (ca.length() >> 8) as uint8
        y[1] = ca.length() as uint8
        y = y[2..]
        y.copy_from(ca)
        y = y[ca.length()..]
    }
    return (x, nil)
}

function (mutable m: &CertificateRequestMsg).unmarshal(mutable data: [byte]) -> boolean {
    if data.length() < 5 {
        return false
    }
    let length = ((data[1] as uint32) << 16) | ((data[2] as uint32) << 8) | (data[3] as uint32)
    if (data.length() as uint32) - 4 != length {
        return false
    }
    let num_cert_types = data[4] as integer
    data = data[5..]
    if num_cert_types == 0 or data.length() <= num_cert_types {
        return false
    }
    m.certificate_types = ([byte])::with_length(num_cert_types)
    if m.certificate_types.copy_from(data) != num_cert_types {
        return false
    }
    data = data[num_cert_types..]
    if m.has_signature_algorithm {
        if data.length() < 2 {
            return false
        }
        let sig_and_hash_len = ((data[0] as uint16) << 8) | (data[1] as uint16)
        data = data[2..]
        if sig_and_hash_len & 1 != 0 or sig_and_hash_len == 0 {
            return false
        }
        if data.length() < sig_and_hash_len as integer {
            return false
        }
        let num_sig_algos = sig_and_hash_len / 2
        m.supported_signature_algorithms = ([SignatureScheme])::with_length(num_sig_algos)
        for i in 0..<m.supported_signature_algorithms.length() {
            m.supported_signature_algorithms[i] = ((data[0] as SignatureScheme) << 8) | (data[1] as SignatureScheme)
            data = data[2..]
        }
    }
    if data.length() < 2 {
        return false
    }
    let cas_length = ((data[0] as uint16) << 8) | (data[1] as uint16)
    data = data[2..]
    if data.length() < cas_length as integer {
        return false
    }
    let mutable cas = ([byte])::with_length(cas_length)
    cas.copy_from(data)
    data = data[cas_length..]
    m.certificate_authorities = nil
    while cas.length() > 0 {
        if cas.length() < 2 {
            return false
        }
        let ca_len = ((cas[0] as uint16) << 8) | (cas[1] as uint16)
        cas = cas[2..]
        if cas.length() < ca_len as integer {
            return false
        }
        m.certificate_authorities = m.certificate_authorities.appending(cas[..<ca_len])
        cas = cas[ca_len..]
    }
    return data.length() == 0
}

struct CertificateVerifyMsg {
    has_signature_algorithm: boolean,
    signature_algorithm: SignatureScheme,
    signature: [byte],
}

function (m: &CertificateVerifyMsg).marshal() -> ([byte], Error) {
    let mutable b = cryptobyte::Builder {}
    b.add_uint8(TYPE_CERTIFICATE_VERIFY)
    b.add_uint24_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        if m.has_signature_algorithm {
            b.add_uint16(m.signature_algorithm as uint16)
        }
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_bytes(m.signature)
        })
    })
    return b.bytes()
}

function (mutable m: &CertificateVerifyMsg).unmarshal(data: [byte]) -> boolean {
    let mutable s = data as cryptobyte::StringValue
    if not s.skip(4) {
        return false
    }
    if m.has_signature_algorithm {
        if not s.read_uint16((&m.signature_algorithm) as &uint16) {
            return false
        }
    }
    return read_uint16_length_prefixed(&s, &m.signature) and s.empty()
}

struct NewSessionTicketMsg {
    ticket: [byte],
}

function (m: &NewSessionTicketMsg).marshal() -> ([byte], Error) {
    let ticket_len = m.ticket.length()
    let length = 2 + 4 + ticket_len
    let mutable x = ([byte])::with_length(4 + length)
    x[0] = TYPE_NEW_SESSION_TICKET
    x[1] = (length >> 16) as uint8
    x[2] = (length >> 8) as uint8
    x[3] = length as uint8
    x[8] = (ticket_len >> 8) as uint8
    x[9] = ticket_len as uint8
    x[10..].copy_from(m.ticket)
    return (x, nil)
}

function (mutable m: &NewSessionTicketMsg).unmarshal(data: [byte]) -> boolean {
    if data.length() < 10 {
        return false
    }
    let length = ((data[1] as uint32) << 16) | ((data[2] as uint32) << 8) | (data[3] as uint32)
    if (data.length() as uint32) - 4 != length {
        return false
    }
    let ticket_len = ((data[8] as integer) << 8) + (data[9] as integer)
    if data.length() - 10 != ticket_len {
        return false
    }
    m.ticket = data[10..]
    return true
}

struct HelloRequestMsg {}

function (&HelloRequestMsg).marshal() -> ([byte], Error) {
    return ([TYPE_HELLO_REQUEST, 0, 0, 0], nil)
}

function (&HelloRequestMsg).unmarshal(data: [byte]) -> boolean {
    return data.length() == 4
}

interface TranscriptHash {
    function write(_: [byte]) -> (integer, Error)
}

// transcript_msg is a helper used to hash messages which are not hashed when
// they are read from, or written to, the wire. This is typically the case for
// messages which are either not sent, or need to be hashed out of order from
// when they are read/written.
// For most messages, the message is marshalled using their marshal method,
// since their wire representation is idempotent. For clientHelloMsg and
// serverHelloMsg, we store the original wire representation of the message and
// use that for hashing, since unmarshal/marshal are not idempotent due to
// extension ordering and other malleable fields, which may cause differences
// between what was received and what we marshal.
function transcript_msg(msg: HandshakeMessage, h: TranscriptHash) -> Error {
    {
        let (msg_with_orig, ok) = try_as<HandshakeMessageWithOriginalBytes>(msg)
        if ok {
            {
                let orig = msg_with_orig.original_bytes()
                if orig != nil {
                    h.write(msg_with_orig.original_bytes())
                    return nil
                }
            }
        }
    }
    let (data, err) = msg.marshal()
    if err != nil {
        return err
    }
    h.write(data)
    return nil
}
