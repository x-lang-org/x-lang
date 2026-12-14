// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/ech.go
module tls

import bytes
import crypto.hpke
import errors
import fmt
import strings
import "golang.org/x/crypto/cryptobyte"

struct EchCipher {
    export kdfid: uint16,
    export aeadid: uint16,
}

struct EchExtension {
    export type: uint16,
    export data: [byte],
}

struct EchConfig {
    raw: [byte],
    export version: uint16,
    export length: uint16,
    export config_id: uint8,
    export kem_id: uint16,
    export public_key: [byte],
    export symmetric_cipher_suite: [EchCipher],
    export max_name_length: uint8,
    export public_name: [byte],
    export extensions: [EchExtension],
}

let err_malformed_ech_config_list = errors::new("tls: malformed ECHConfigList")

struct EchConfigErr {
    field: string,
}

export function (e: &EchConfigErr).error() -> string {
    if e.field == "" {
        return "tls: malformed ECHConfig"
    }
    return fmt::sprintf("tls: malformed ECHConfig, invalid %s field", e.field)
}

function parse_ech_config(enc: [byte]) -> (boolean, EchConfig, Error) {
    let mutable ec = EchConfig {}
    let mutable s = enc as cryptobyte::StringValue
    ec.raw = enc
    if not s.read_uint16(&ec.version) {
        return (false, EchConfig {}, &EchConfigErr { field: "version" })
    }
    if not s.read_uint16(&ec.length) {
        return (false, EchConfig {}, &EchConfigErr { field: "length" })
    }
    if ec.raw.length() < (ec.length as integer) + 4 {
        return (false, EchConfig {}, &EchConfigErr { field: "length" })
    }
    ec.raw = ec.raw[..<ec.length + 4]
    if ec.version != EXTENSION_ENCRYPTED_CLIENT_HELLO {
        s.skip(ec.length as integer)
        return (true, EchConfig {}, nil)
    }
    if not s.read_uint8(&ec.config_id) {
        return (false, EchConfig {}, &EchConfigErr { field: "config_id" })
    }
    if not s.read_uint16(&ec.kem_id) {
        return (false, EchConfig {}, &EchConfigErr { field: "kem_id" })
    }
    if not read_uint16_length_prefixed(&s, &ec.public_key) {
        return (false, EchConfig {}, &EchConfigErr { field: "public_key" })
    }
    let mutable cipher_suites: cryptobyte::StringValue = nil
    if not s.read_uint16_length_prefixed(&cipher_suites) {
        return (false, EchConfig {}, &EchConfigErr { field: "cipher_suites" })
    }
    while not cipher_suites.empty() {
        let mutable c = EchCipher {}
        if not cipher_suites.read_uint16(&c.kdfid) {
            return (false, EchConfig {}, &EchConfigErr { field: "cipher_suites kdf_id" })
        }
        if not cipher_suites.read_uint16(&c.aeadid) {
            return (false, EchConfig {}, &EchConfigErr { field: "cipher_suites aead_id" })
        }
        ec.symmetric_cipher_suite = ec.symmetric_cipher_suite.appending(c)
    }
    if not s.read_uint8(&ec.max_name_length) {
        return (false, EchConfig {}, &EchConfigErr { field: "maximum_name_length" })
    }
    let mutable public_name: cryptobyte::StringValue = nil
    if not s.read_uint8_length_prefixed(&public_name) {
        return (false, EchConfig {}, &EchConfigErr { field: "public_name" })
    }
    ec.public_name = public_name
    let mutable extensions: cryptobyte::StringValue = nil
    if not s.read_uint16_length_prefixed(&extensions) {
        return (false, EchConfig {}, &EchConfigErr { field: "extensions" })
    }
    while not extensions.empty() {
        let mutable e = EchExtension {}
        if not extensions.read_uint16(&e.type) {
            return (false, EchConfig {}, &EchConfigErr { field: "extensions type" })
        }
        if not extensions.read_uint16_length_prefixed((&e.data) as &cryptobyte::StringValue) {
            return (false, EchConfig {}, &EchConfigErr { field: "extensions data" })
        }
        ec.extensions = ec.extensions.appending(e)
    }
    return (false, ec, nil)
}

// parse_ech_config_list parses a RFC 9849 ECHConfigList, returning a
// slice of parsed ECHConfigs, in the same order they were parsed, or an error
// if the list is malformed.
function parse_ech_config_list(data: [byte]) -> ([EchConfig], Error) {
    let mutable s = data as cryptobyte::StringValue
    let mutable length: uint16 = 0
    if not s.read_uint16(&length) {
        return (nil, err_malformed_ech_config_list)
    }
    if length != (data.length() - 2) as uint16 {
        return (nil, err_malformed_ech_config_list)
    }
    let mutable configs: [EchConfig] = nil
    while s.length() > 0 {
        if s.length() < 4 {
            return (nil, errors::new("tls: malformed ECHConfig"))
        }
        let config_len = ((s[2] as uint16) << 8) | (s[3] as uint16)
        let (skip, ec, err) = parse_ech_config(s)
        if err != nil {
            return (nil, err)
        }
        s = s[config_len + 4..]
        if not skip {
            configs = configs.appending(ec)
        }
    }
    return (configs, nil)
}

function pick_ech_config(list: [EchConfig]) -> (&EchConfig, hpke::PublicKey, hpke::KDF, hpke::AEAD) {
    for ec in list {
        if not valid_dns_name(ec.public_name as string) {
            continue
        }
        let mutable unsupported_ext: boolean = false
        for ext in ec.extensions {
            if ext.type & ((1 << 15) as uint16) != 0 {
                unsupported_ext = true
            }
        }
        if unsupported_ext {
            continue
        }
        if not kex_policy_allows_kem(ec.kem_id) {
            continue
        }
        let (kem, mutable err) = hpke::new_kem(ec.kem_id)
        if err != nil {
            continue
        }
        let mutable pub: hpke::PublicKey = nil
        (pub, err) = kem.new_public_key(ec.public_key)
        if err != nil {
            continue
        }
        for cs in ec.symmetric_cipher_suite {
            let (kdf, mutable err) = hpke::new_kdf(cs.kdfid)
            if err != nil {
                continue
            }
            if cs.aeadid == 0xFFFF {
                continue
            }
            let mutable aead: hpke::AEAD = nil
            (aead, err) = hpke::new_aead(cs.aeadid)
            if err != nil {
                continue
            }
            return (&ec, pub, kdf, aead)
        }
    }
    return (nil, nil, nil, nil)
}

function encode_inner_client_hello(mutable inner: &ClientHelloMsg, max_name_length: integer) -> ([byte], Error) {
    let (mutable h, err) = inner.marshal_msg(true)
    if err != nil {
        return (nil, err)
    }
    h = h[4..]
    let mutable padding_len: integer = 0
    if inner.server_name != "" {
        padding_len = max(0, max_name_length - inner.server_name.length())
    } else {
        padding_len = max_name_length + 9
    }
    padding_len += 31 - (h.length() + padding_len - 1) % 32
    return (h.extend(([byte])::with_length(padding_len)), nil)
}

function skip_uint8_length_prefixed(mutable s: &cryptobyte::StringValue) -> boolean {
    let mutable skip: uint8 = 0
    if not s.read_uint8(&skip) {
        return false
    }
    return s.skip(skip as integer)
}

function skip_uint16_length_prefixed(mutable s: &cryptobyte::StringValue) -> boolean {
    let mutable skip: uint16 = 0
    if not s.read_uint16(&skip) {
        return false
    }
    return s.skip(skip as integer)
}

struct RawExtension {
    ext_type: uint16,
    data: [byte],
}

function extract_raw_extensions(hello: &ClientHelloMsg) -> ([RawExtension], Error) {
    let mutable s = hello.original as cryptobyte::StringValue
    if not s.skip(4 + 2 + 32) or not skip_uint8_length_prefixed(&s) or not skip_uint16_length_prefixed(&s) or not skip_uint8_length_prefixed(&s) {
        return (nil, errors::new("tls: malformed outer client hello"))
    }
    let mutable raw_extensions: [RawExtension] = nil
    let mutable extensions: cryptobyte::StringValue = nil
    if not s.read_uint16_length_prefixed(&extensions) {
        return (nil, errors::new("tls: malformed outer client hello"))
    }
    while not extensions.empty() {
        let mutable extension: uint16 = 0
        let mutable ext_data: cryptobyte::StringValue = nil
        if not extensions.read_uint16(&extension) or not extensions.read_uint16_length_prefixed(&ext_data) {
            return (nil, errors::new("tls: invalid inner client hello"))
        }
        raw_extensions = raw_extensions.appending(RawExtension { ext_type: extension, data: ext_data })
    }
    return (raw_extensions, nil)
}

function decode_inner_client_hello(outer: &ClientHelloMsg, encoded: [byte]) -> (&ClientHelloMsg, Error) {
    let mutable inner_reader = encoded as cryptobyte::StringValue
    let mutable version_and_random: [byte] = nil
    let mutable session_id: [byte] = nil
    let mutable cipher_suites: [byte] = nil
    let mutable compression_methods: [byte] = nil
    let mutable extensions: cryptobyte::StringValue = nil
    if not inner_reader.read_bytes(&version_and_random, 2 + 32) or not read_uint8_length_prefixed(&inner_reader, &session_id) or session_id.length() != 0 or not read_uint16_length_prefixed(&inner_reader, &cipher_suites) or not read_uint8_length_prefixed(&inner_reader, &compression_methods) or not inner_reader.read_uint16_length_prefixed(&extensions) {
        return (nil, errors::new("tls: invalid inner client hello"))
    }
    for p in inner_reader {
        if p != 0 {
            return (nil, errors::new("tls: invalid inner client hello"))
        }
    }
    let (raw_outer_exts, mutable err) = extract_raw_extensions(outer)
    if err != nil {
        return (nil, err)
    }
    let mutable recon = cryptobyte::new_builder(nil)
    recon.add_uint8(TYPE_CLIENT_HELLO)
    recon.add_uint24_length_prefixed(function(mutable recon: &cryptobyte::Builder) {
        recon.add_bytes(version_and_random)
        recon.add_uint8_length_prefixed(function(mutable recon: &cryptobyte::Builder) {
            recon.add_bytes(outer.session_id)
        })
        recon.add_uint16_length_prefixed(function(mutable recon: &cryptobyte::Builder) {
            recon.add_bytes(cipher_suites)
        })
        recon.add_uint8_length_prefixed(function(mutable recon: &cryptobyte::Builder) {
            recon.add_bytes(compression_methods)
        })
        recon.add_uint16_length_prefixed(function(mutable recon: &cryptobyte::Builder) {
            let mutable outer_extensions_seen: boolean = false
            while not extensions.empty() {
                let mutable extension: uint16 = 0
                let mutable ext_data: cryptobyte::StringValue = nil
                if not extensions.read_uint16(&extension) or not extensions.read_uint16_length_prefixed(&ext_data) {
                    recon.set_error(errors::new("tls: invalid inner client hello"))
                    return
                }
                if extension == EXTENSION_ECH_OUTER_EXTENSIONS {
                    if outer_extensions_seen {
                        recon.set_error(errors::new("tls: invalid outer extensions"))
                        return
                    }
                    outer_extensions_seen = true
                    let mutable outer_extensions: cryptobyte::StringValue = nil
                    if not ext_data.read_uint8_length_prefixed(&outer_extensions) or not ext_data.empty() or outer_extensions.empty() {
                        recon.set_error(errors::new("tls: invalid inner client hello"))
                        return
                    }
                    let mutable i: integer = 0
                    while not outer_extensions.empty() {
                        let mutable ext_type: uint16 = 0
                        if not outer_extensions.read_uint16(&ext_type) {
                            recon.set_error(errors::new("tls: invalid inner client hello"))
                            return
                        }
                        if ext_type == EXTENSION_ENCRYPTED_CLIENT_HELLO or ext_type == EXTENSION_ECH_OUTER_EXTENSIONS {
                            recon.set_error(errors::new("tls: invalid outer extensions"))
                            return
                        }
                        while i <= raw_outer_exts.length() {
                            if i == raw_outer_exts.length() {
                                recon.set_error(errors::new("tls: invalid outer extensions"))
                                return
                            }
                            if raw_outer_exts[i].ext_type == ext_type {
                                break
                            }
                            i += 1
                        }
                        recon.add_uint16(raw_outer_exts[i].ext_type)
                        recon.add_uint16_length_prefixed(function(mutable recon: &cryptobyte::Builder) {
                            recon.add_bytes(raw_outer_exts[i].data)
                        })
                        i += 1
                    }
                } else {
                    recon.add_uint16(extension)
                    recon.add_uint16_length_prefixed(function(mutable recon: &cryptobyte::Builder) {
                        recon.add_bytes(ext_data)
                    })
                }
            }
        })
    })
    let mutable recon_bytes: [byte] = nil
    (recon_bytes, err) = recon.bytes()
    if err != nil {
        return (nil, err)
    }
    let mutable inner = &ClientHelloMsg {}
    if not inner.unmarshal(recon_bytes) {
        return (nil, errors::new("tls: invalid reconstructed inner client hello"))
    }
    if not bytes::equal(inner.encrypted_client_hello, [INNER_ECH_EXT as uint8]) {
        return (nil, err_invalid_ech_ext)
    }
    let mutable has_tls13 = false
    for v in inner.supported_versions {
        if v & 0x0F0F == 0x0A0A and v & 0xff == v >> 8 {
            continue
        }
        if v == VERSION_TLS13 {
            has_tls13 = true
        } else if v < VERSION_TLS13 {
            return (nil, errors::new("tls: client sent encrypted_client_hello extension with unsupported versions"))
        }
    }
    if not has_tls13 {
        return (nil, errors::new("tls: client sent encrypted_client_hello extension but did not offer TLS 1.3"))
    }
    return (inner, nil)
}

function decrypt_ech_payload(mutable context: &hpke::Recipient, hello: [byte], payload: [byte]) -> ([byte], Error) {
    let outer_aad = bytes::replace(hello[4..], payload, ([byte])::with_length(payload.length()), 1)
    return context.open(outer_aad, payload)
}

function generate_outer_ech_ext(id: uint8, kdf_id: uint16, aead_id: uint16, encoded_key: [byte], payload: [byte]) -> ([byte], Error) {
    let mutable b = cryptobyte::Builder {}
    b.add_uint8(0)
    b.add_uint16(kdf_id)
    b.add_uint16(aead_id)
    b.add_uint8(id)
    b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_bytes(encoded_key)
    })
    b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        b.add_bytes(payload)
    })
    return b.bytes()
}

function compute_and_update_outer_ech_extension(mutable outer: &ClientHelloMsg, inner: &ClientHelloMsg, mutable ech: &EchClientContext, use_key: boolean) -> Error {
    let mutable encap_key: [byte] = nil
    if use_key {
        encap_key = ech.encapsulated_key
    }
    let (encoded_inner, mutable err) = encode_inner_client_hello(inner, ech.config.max_name_length as integer)
    if err != nil {
        return err
    }
    let encrypted_len = encoded_inner.length() + 16
    (outer.encrypted_client_hello, err) = generate_outer_ech_ext(ech.config.config_id, ech.kdf_id, ech.aead_id, encap_key, ([byte])::with_length(encrypted_len))
    if err != nil {
        return err
    }
    let mutable serialized_outer: [byte] = nil
    (serialized_outer, err) = outer.marshal()
    if err != nil {
        return err
    }
    serialized_outer = serialized_outer[4..]
    let mutable encrypted_inner: [byte] = nil
    (encrypted_inner, err) = ech.hpke_context.seal(serialized_outer, encoded_inner)
    if err != nil {
        return err
    }
    (outer.encrypted_client_hello, err) = generate_outer_ech_ext(ech.config.config_id, ech.kdf_id, ech.aead_id, encap_key, encrypted_inner)
    if err != nil {
        return err
    }
    return nil
}

// valid_dns_name is a rather rudimentary check for the validity of a DNS name.
// This is used to check if the public_name in a ECHConfig is valid when we are
// picking a config. This can be somewhat lax because even if we pick a
// valid-looking name, the DNS layer will later reject it anyway.
function valid_dns_name(name: string) -> boolean {
    if name.length() > 253 {
        return false
    }
    let labels = strings::split(name, ".")
    if labels.length() <= 1 {
        return false
    }
    for l in labels {
        let label_len = l.length()
        if label_len == 0 {
            return false
        }
        for (i, r) in l {
            if r == '-' and (i == 0 or i == label_len - 1) {
                return false
            }
            if (r < '0' or r > '9') and (r < 'a' or r > 'z') and (r < 'A' or r > 'Z') and r != '-' {
                return false
            }
        }
    }
    return true
}

// ECHRejectionError is the error type returned when ECH is rejected by a remote
// server. If the server offered a ECHConfigList to use for retries, the
// RetryConfigList field will contain this list.
// The client may treat an ECHRejectionError with an empty set of RetryConfigs
// as a secure signal from the server.
export struct ECHRejectionError {
    export retry_config_list: [byte],
}

export function (e: &ECHRejectionError).error() -> string {
    return "tls: server rejected ECH"
}

let err_malformed_ech_ext = errors::new("tls: malformed encrypted_client_hello extension")

let err_invalid_ech_ext = errors::new("tls: client sent invalid encrypted_client_hello extension")

type EchExtType = uint8

const INNER_ECH_EXT: EchExtType = 1

const OUTER_ECH_EXT: EchExtType = 0

function parse_ech_ext(ext: [byte]) -> (EchExtType, EchCipher, uint8, [byte], [byte], Error) {
    let mutable ech_type: EchExtType = 0
    let mutable cs = EchCipher {}
    let mutable config_id: uint8 = 0
    let mutable encap: [byte] = nil
    let mutable payload: [byte] = nil
    let mutable err: Error = nil
    let data = ([byte])::with_length(ext.length())
    data.copy_from(ext)
    let mutable s = data as cryptobyte::StringValue
    let mutable ech_int: uint8 = 0
    if not s.read_uint8(&ech_int) {
        err = err_malformed_ech_ext
        return (ech_type, cs, config_id, encap, payload, err)
    }
    ech_type = ech_int as EchExtType
    if ech_type == INNER_ECH_EXT {
        if not s.empty() {
            err = err_malformed_ech_ext
            return (ech_type, cs, config_id, encap, payload, err)
        }
        return (ech_type, cs, 0, nil, nil, nil)
    }
    if ech_type != OUTER_ECH_EXT {
        err = err_invalid_ech_ext
        return (ech_type, cs, config_id, encap, payload, err)
    }
    if not s.read_uint16(&cs.kdfid) {
        err = err_malformed_ech_ext
        return (ech_type, cs, config_id, encap, payload, err)
    }
    if not s.read_uint16(&cs.aeadid) {
        err = err_malformed_ech_ext
        return (ech_type, cs, config_id, encap, payload, err)
    }
    if not s.read_uint8(&config_id) {
        err = err_malformed_ech_ext
        return (ech_type, cs, config_id, encap, payload, err)
    }
    if not read_uint16_length_prefixed(&s, &encap) {
        err = err_malformed_ech_ext
        return (ech_type, cs, config_id, encap, payload, err)
    }
    if not read_uint16_length_prefixed(&s, &payload) {
        err = err_malformed_ech_ext
        return (ech_type, cs, config_id, encap, payload, err)
    }
    return (ech_type, cs, config_id, bytes::clone(encap), bytes::clone(payload), nil)
}

function (mutable c: &Conn).process_ech_client_hello(outer: &ClientHelloMsg, ech_keys: [EncryptedClientHelloKey]) -> (&ClientHelloMsg, &EchServerContext, Error) {
    let (ech_type, ech_ciphersuite, config_id, encap, payload, err) = parse_ech_ext(outer.encrypted_client_hello)
    if err != nil {
        if errors::is(err, err_invalid_ech_ext) {
            c.send_alert(ALERT_ILLEGAL_PARAMETER)
        } else {
            c.send_alert(ALERT_DECODE_ERROR)
        }
        return (nil, nil, err_invalid_ech_ext)
    }
    if ech_type == INNER_ECH_EXT {
        return (outer, &EchServerContext { inner: true }, nil)
    }
    if ech_keys.length() == 0 {
        return (outer, nil, nil)
    }
    for ech_key in ech_keys {
        let (skip, config, mutable err) = parse_ech_config(ech_key.config)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return (nil, nil, fmt::errorf("tls: invalid EncryptedClientHelloKey Config: %s", err))
        }
        if skip {
            continue
        }
        if not kex_policy_allows_kem(config.kem_id) {
            continue
        }
        let mutable kem: hpke::KEM = nil
        (kem, err) = hpke::new_kem(config.kem_id)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return (nil, nil, fmt::errorf("tls: invalid EncryptedClientHelloKey Config KEM: %s", err))
        }
        let mutable ech_priv: hpke::PrivateKey = nil
        (ech_priv, err) = kem.new_private_key(ech_key.private_key)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return (nil, nil, fmt::errorf("tls: invalid EncryptedClientHelloKey PrivateKey: %s", err))
        }
        let mutable kdf: hpke::KDF = nil
        (kdf, err) = hpke::new_kdf(ech_ciphersuite.kdfid)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return (nil, nil, fmt::errorf("tls: invalid EncryptedClientHelloKey Config KDF: %s", err))
        }
        let mutable aead: hpke::AEAD = nil
        (aead, err) = hpke::new_aead(ech_ciphersuite.aeadid)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return (nil, nil, fmt::errorf("tls: invalid EncryptedClientHelloKey Config AEAD: %s", err))
        }
        let info = ("tls ech\x00" as [byte]).extend(ech_key.config)
        let mutable hpke_context: &hpke::Recipient = nil
        (hpke_context, err) = hpke::new_recipient(encap, ech_priv, kdf, aead, info)
        if err != nil {
            continue
        }
        let mutable encoded_inner: [byte] = nil
        (encoded_inner, err) = decrypt_ech_payload(hpke_context, outer.original, payload)
        if err != nil {
            continue
        }
        let mutable ech_inner: &ClientHelloMsg = nil
        (ech_inner, err) = decode_inner_client_hello(outer, encoded_inner)
        if err != nil {
            c.send_alert(ALERT_ILLEGAL_PARAMETER)
            return (nil, nil, err_invalid_ech_ext)
        }
        c.ech_accepted = true
        return (ech_inner, &EchServerContext { hpke_context: hpke_context, config_id: config_id, ciphersuite: ech_ciphersuite }, nil)
    }
    return (outer, nil, nil)
}

function build_retry_config_list(keys: [EncryptedClientHelloKey]) -> ([byte], Error) {
    let mutable at_least_one_retry_config: boolean = false
    let mutable retry_builder = cryptobyte::Builder {}
    retry_builder.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
        for c in keys {
            if not c.send_as_retry {
                continue
            }
            if kex_policy != "all" {
                let (skip, config, err) = parse_ech_config(c.config)
                if err != nil or (not skip and not kex_policy_allows_kem(config.kem_id)) {
                    continue
                }
            }
            at_least_one_retry_config = true
            b.add_bytes(c.config)
        }
    })
    if not at_least_one_retry_config {
        return (nil, nil)
    }
    return retry_builder.bytes()
}
