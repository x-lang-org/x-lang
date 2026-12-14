// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/handshake_client_tls13.go
module tls

import bytes
import context
import crypto
import crypto.hkdf
import crypto.hmac
import crypto.internal.fips140.tls13
import crypto.rsa
import crypto.subtle
import errors
import hash
import slices
import time

struct ClientHandshakeStateTLS13 {
    c: &Conn,
    ctx: context::Context,
    server_hello: &ServerHelloMsg,
    hello: &ClientHelloMsg,
    key_share_keys: {CurveID: &KeySharePrivateKeys},
    session: &SessionState,
    early_secret: &tls13::EarlySecret,
    binder_key: [byte],
    cert_req: &CertificateRequestMsgTLS13,
    using_psk: boolean,
    sent_dummy_ccs: boolean,
    suite: &CipherSuiteTLS13,
    transcript: hash::Hash,
    master_secret: &tls13::MasterSecret,
    traffic_secret: [byte],
    ech_context: &EchClientContext,
}

// ClientHandshakeStateTLS13.handshake requires hs.c, hs.hello, hs.serverHello, hs.keyShareKeys, and,
// optionally, hs.session, hs.earlySecret and hs.binderKey to be set.
function (mutable hs: &ClientHandshakeStateTLS13).handshake() -> Error {
    let mutable c = hs.c
    if c.handshakes > 0 {
        c.send_alert(ALERT_PROTOCOL_VERSION)
        return errors::new("tls: server selected TLS 1.3 in a renegotiation")
    }
    if hs.key_share_keys.length() == 0 or hs.key_share_keys.length() != hs.hello.key_shares.length() {
        return c.send_alert(ALERT_INTERNAL_ERROR)
    }
    {
        let err = hs.check_server_hello_or_hrr()
        if err != nil {
            return err
        }
    }
    hs.transcript = hs.suite.hash.new()
    {
        let err = transcript_msg(hs.hello, hs.transcript)
        if err != nil {
            return err
        }
    }
    if hs.ech_context != nil {
        hs.ech_context.inner_transcript = hs.suite.hash.new()
        {
            let err = transcript_msg(hs.ech_context.inner_hello, hs.ech_context.inner_transcript)
            if err != nil {
                return err
            }
        }
    }
    if bytes::equal(hs.server_hello.random, hello_retry_request_random) {
        {
            let err = hs.send_dummy_change_cipher_spec()
            if err != nil {
                return err
            }
        }
        {
            let err = hs.process_hello_retry_request()
            if err != nil {
                return err
            }
        }
    }
    if hs.ech_context != nil {
        let conf_transcript = clone_hash(hs.ech_context.inner_transcript, hs.suite.hash)
        conf_transcript.write(hs.server_hello.original[..<30])
        conf_transcript.write(([byte])::with_length(8))
        conf_transcript.write(hs.server_hello.original[38..])
        let h = hs.suite.hash.new
        let (prk, err) = hkdf::extract(h, hs.ech_context.inner_hello.random, nil)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return err
        }
        let accept_confirmation = tls13::expand_label(h, prk, "ech accept confirmation", conf_transcript.sum(nil), 8)
        if subtle::constant_time_compare(accept_confirmation, hs.server_hello.random[hs.server_hello.random.length() - 8..]) == 1 {
            hs.hello = hs.ech_context.inner_hello
            c.server_name = c.config.server_name
            hs.transcript = hs.ech_context.inner_transcript
            c.ech_accepted = true
            if hs.server_hello.encrypted_client_hello != nil {
                c.send_alert(ALERT_UNSUPPORTED_EXTENSION)
                return errors::new("tls: unexpected encrypted client hello extension in server hello despite ECH being accepted")
            }
            if hs.hello.server_name == "" and hs.server_hello.server_name_ack {
                c.send_alert(ALERT_UNSUPPORTED_EXTENSION)
                return errors::new("tls: unexpected server_name extension in server hello")
            }
        } else {
            hs.ech_context.ech_rejected = true
        }
    }
    {
        let err = transcript_msg(hs.server_hello, hs.transcript)
        if err != nil {
            return err
        }
    }
    c.buffering = true
    {
        let err = hs.process_server_hello()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.send_dummy_change_cipher_spec()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.establish_handshake_keys()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.read_server_parameters()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.read_server_certificate()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.read_server_finished()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.send_client_certificate()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.send_client_finished()
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = c.flush()
        if err != nil {
            return err
        }
    }
    if hs.ech_context != nil and hs.ech_context.ech_rejected {
        c.send_alert(ALERT_ECH_REQUIRED)
        return &ECHRejectionError { retry_config_list: hs.ech_context.retry_configs }
    }
    c.is_handshake_complete.store(true)
    return nil
}

// ClientHandshakeStateTLS13.check_server_hello_or_hrr does validity checks that apply to both ServerHello and
// HelloRetryRequest messages. It sets hs.suite.
function (mutable hs: &ClientHandshakeStateTLS13).check_server_hello_or_hrr() -> Error {
    let mutable c = hs.c
    if hs.server_hello.supported_version == 0 {
        c.send_alert(ALERT_MISSING_EXTENSION)
        return errors::new("tls: server selected TLS 1.3 using the legacy version field")
    }
    if hs.server_hello.supported_version != VERSION_TLS13 {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server selected an invalid version after a HelloRetryRequest")
    }
    if hs.server_hello.vers != VERSION_TLS12 {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server sent an incorrect legacy version")
    }
    if hs.server_hello.ocsp_stapling or hs.server_hello.ticket_supported or hs.server_hello.extended_master_secret or hs.server_hello.secure_renegotiation_supported or hs.server_hello.secure_renegotiation.length() != 0 or hs.server_hello.alpn_protocol.length() != 0 or hs.server_hello.scts.length() != 0 {
        c.send_alert(ALERT_UNSUPPORTED_EXTENSION)
        return errors::new("tls: server sent a ServerHello extension forbidden in TLS 1.3")
    }
    if not bytes::equal(hs.hello.session_id, hs.server_hello.session_id) {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server did not echo the legacy session ID")
    }
    if hs.server_hello.compression_method != COMPRESSION_NONE {
        c.send_alert(ALERT_DECODE_ERROR)
        return errors::new("tls: server sent non-zero legacy TLS compression method")
    }
    let selected_suite = mutual_cipher_suite_tls13(hs.hello.cipher_suites, hs.server_hello.cipher_suite)
    if hs.suite != nil and selected_suite != hs.suite {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server changed cipher suite after a HelloRetryRequest")
    }
    if selected_suite == nil {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server chose an unconfigured cipher suite")
    }
    hs.suite = selected_suite
    c.cipher_suite = hs.suite.id
    return nil
}

// ClientHandshakeStateTLS13.send_dummy_change_cipher_spec sends a ChangeCipherSpec record for compatibility
// with middleboxes that didn't implement TLS correctly. See RFC 8446, Appendix D.4.
function (mutable hs: &ClientHandshakeStateTLS13).send_dummy_change_cipher_spec() -> Error {
    if hs.c.quic != nil {
        return nil
    }
    if hs.sent_dummy_ccs {
        return nil
    }
    hs.sent_dummy_ccs = true
    return hs.c.write_change_cipher_record()
}

// ClientHandshakeStateTLS13.process_hello_retry_request handles the HRR in hs.serverHello, modifies and
// resends hs.hello, and reads the new ServerHello into hs.serverHello.
function (mutable hs: &ClientHandshakeStateTLS13).process_hello_retry_request() -> Error {
    let mutable c = hs.c
    let mutable ch_hash = hs.transcript.sum(nil)
    hs.transcript.reset()
    hs.transcript.write([TYPE_MESSAGE_HASH, 0, 0, ch_hash.length() as uint8])
    hs.transcript.write(ch_hash)
    {
        let err = transcript_msg(hs.server_hello, hs.transcript)
        if err != nil {
            return err
        }
    }
    let mutable is_inner_hello: boolean = false
    let mutable hello = hs.hello
    if hs.ech_context != nil {
        ch_hash = hs.ech_context.inner_transcript.sum(nil)
        hs.ech_context.inner_transcript.reset()
        hs.ech_context.inner_transcript.write([TYPE_MESSAGE_HASH, 0, 0, ch_hash.length() as uint8])
        hs.ech_context.inner_transcript.write(ch_hash)
        if hs.server_hello.encrypted_client_hello != nil {
            if hs.server_hello.encrypted_client_hello.length() != 8 {
                hs.c.send_alert(ALERT_DECODE_ERROR)
                return errors::new("tls: malformed encrypted client hello extension")
            }
            let conf_transcript = clone_hash(hs.ech_context.inner_transcript, hs.suite.hash)
            let mutable hrr_hello = ([byte])::with_length(hs.server_hello.original.length())
            hrr_hello.copy_from(hs.server_hello.original)
            hrr_hello = bytes::replace(hrr_hello, hs.server_hello.encrypted_client_hello, ([byte])::with_length(8), 1)
            conf_transcript.write(hrr_hello)
            let h = hs.suite.hash.new
            let (prk, err) = hkdf::extract(h, hs.ech_context.inner_hello.random, nil)
            if err != nil {
                c.send_alert(ALERT_INTERNAL_ERROR)
                return err
            }
            let accept_confirmation = tls13::expand_label(h, prk, "hrr ech accept confirmation", conf_transcript.sum(nil), 8)
            if subtle::constant_time_compare(accept_confirmation, hs.server_hello.encrypted_client_hello) == 1 {
                hello = hs.ech_context.inner_hello
                c.server_name = c.config.server_name
                is_inner_hello = true
                c.ech_accepted = true
            }
        }
        {
            let err = transcript_msg(hs.server_hello, hs.ech_context.inner_transcript)
            if err != nil {
                return err
            }
        }
    } else if hs.server_hello.encrypted_client_hello != nil {
        c.send_alert(ALERT_UNSUPPORTED_EXTENSION)
        return errors::new("tls: unexpected encrypted client hello extension in serverHello")
    }
    if hs.server_hello.selected_group == 0 and hs.server_hello.cookie == nil {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server sent an unnecessary HelloRetryRequest message")
    }
    if hs.server_hello.cookie != nil {
        hello.cookie = hs.server_hello.cookie
    }
    if hs.server_hello.server_share.group != 0 {
        c.send_alert(ALERT_DECODE_ERROR)
        return errors::new("tls: received malformed key_share extension")
    }
    {
        let curve_id = hs.server_hello.selected_group
        if curve_id != 0 {
            if not slices::contains(hello.supported_curves, curve_id) {
                c.send_alert(ALERT_ILLEGAL_PARAMETER)
                return errors::new("tls: server selected unsupported group")
            }
            if hs.key_share_keys[curve_id] != nil {
                c.send_alert(ALERT_ILLEGAL_PARAMETER)
                return errors::new("tls: server sent an unnecessary HelloRetryRequest key_share")
            }
            let (ke, mutable err) = key_exchange_for_curve_id(curve_id)
            if err != nil {
                c.send_alert(ALERT_INTERNAL_ERROR)
                return errors::new("tls: internal error: supportsCurve accepted unimplemented curve")
            }
            let mutable priv: &KeySharePrivateKeys = nil
            let mutable shares: [KeyShare] = nil
            (priv, shares, err) = ke.key_shares(c.config.rand_inner())
            if err != nil {
                c.send_alert(ALERT_INTERNAL_ERROR)
                return err
            }
            hello.key_shares = shares[..<1]
            hs.key_share_keys = { curve_id: priv }
        }
    }
    if hello.psk_identities.length() > 0 {
        let psk_suite = cipher_suite_tls13_by_id(hs.session.cipher_suite)
        if psk_suite == nil {
            return c.send_alert(ALERT_INTERNAL_ERROR)
        }
        if psk_suite.hash == hs.suite.hash {
            let ticket_age = c.config.time_inner().sub(time::unix(hs.session.created_at as int64, 0))
            hello.psk_identities[0].obfuscated_ticket_age = ((ticket_age / time::MILLISECOND) as uint32) + hs.session.age_add
            let transcript = hs.suite.hash.new()
            transcript.write([TYPE_MESSAGE_HASH, 0, 0, ch_hash.length() as uint8])
            transcript.write(ch_hash)
            {
                let err = transcript_msg(hs.server_hello, transcript)
                if err != nil {
                    return err
                }
            }
            {
                let err = compute_and_update_psk(hello, hs.binder_key, transcript, hs.suite.finished_hash)
                if err != nil {
                    return err
                }
            }
        } else {
            hello.psk_identities = nil
            hello.psk_binders = nil
        }
    }
    if hello.early_data {
        hello.early_data = false
        c.quic_rejected_early_data()
    }
    if is_inner_hello {
        hs.hello.key_shares = hello.key_shares
        hs.ech_context.inner_hello = hello
        {
            let err = transcript_msg(hs.ech_context.inner_hello, hs.ech_context.inner_transcript)
            if err != nil {
                return err
            }
        }
        {
            let err = compute_and_update_outer_ech_extension(hs.hello, hs.ech_context.inner_hello, hs.ech_context, false)
            if err != nil {
                return err
            }
        }
    } else {
        hs.hello = hello
    }
    {
        let (_, err) = hs.c.write_handshake_record(hs.hello, hs.transcript)
        if err != nil {
            return err
        }
    }
    let (msg, err) = c.read_handshake(nil)
    if err != nil {
        return err
    }
    let (server_hello, ok) = try_as<&ServerHelloMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(server_hello, msg)
    }
    hs.server_hello = server_hello
    {
        let err = hs.check_server_hello_or_hrr()
        if err != nil {
            return err
        }
    }
    c.did_hrr = true
    return nil
}

function (mutable hs: &ClientHandshakeStateTLS13).process_server_hello() -> Error {
    let mutable c = hs.c
    if bytes::equal(hs.server_hello.random, hello_retry_request_random) {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return errors::new("tls: server sent two HelloRetryRequest messages")
    }
    if hs.server_hello.cookie.length() != 0 {
        c.send_alert(ALERT_UNSUPPORTED_EXTENSION)
        return errors::new("tls: server sent a cookie in a normal ServerHello")
    }
    if hs.server_hello.selected_group != 0 {
        c.send_alert(ALERT_DECODE_ERROR)
        return errors::new("tls: malformed key_share extension")
    }
    if hs.server_hello.server_share.group == 0 {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server did not send a key share")
    }
    if hs.key_share_keys[hs.server_hello.server_share.group] == nil {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server selected unsupported group")
    }
    if not hs.server_hello.selected_identity_present {
        return nil
    }
    if hs.server_hello.selected_identity as integer >= hs.hello.psk_identities.length() {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server selected an invalid PSK")
    }
    if hs.hello.psk_identities.length() != 1 or hs.session == nil {
        return c.send_alert(ALERT_INTERNAL_ERROR)
    }
    let psk_suite = cipher_suite_tls13_by_id(hs.session.cipher_suite)
    if psk_suite == nil {
        return c.send_alert(ALERT_INTERNAL_ERROR)
    }
    if psk_suite.hash != hs.suite.hash {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server selected an invalid PSK and cipher suite pair")
    }
    hs.using_psk = true
    c.did_resume = true
    c.peer_certificates = hs.session.peer_certificates
    c.verified_chains = hs.session.verified_chains
    c.ocsp_response_field = hs.session.ocsp_response
    c.scts = hs.session.scts
    return nil
}

function (mutable hs: &ClientHandshakeStateTLS13).establish_handshake_keys() -> Error {
    let mutable c = hs.c
    let server_share = hs.server_hello.server_share
    let (ke, mutable err) = key_exchange_for_curve_id(server_share.group)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return err
    }
    let mutable shared_key: [byte] = nil
    (shared_key, err) = ke.client_shared_secret(hs.key_share_keys[server_share.group], server_share.data)
    if err != nil {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: invalid server key share")
    }
    c.curve_id = server_share.group
    let mutable early_secret = hs.early_secret
    if not hs.using_psk {
        early_secret = tls13::new_early_secret(hs.suite.hash.new, nil)
    }
    let mutable handshake_secret = early_secret.handshake_secret(shared_key)
    let client_secret = handshake_secret.client_handshake_traffic_secret(hs.transcript)
    c.set_write_traffic_secret(hs.suite, QUIC_ENCRYPTION_LEVEL_HANDSHAKE, client_secret)
    let server_secret = handshake_secret.server_handshake_traffic_secret(hs.transcript)
    {
        let err = c.set_read_traffic_secret(hs.suite, QUIC_ENCRYPTION_LEVEL_HANDSHAKE, server_secret, false)
        if err != nil {
            return err
        }
    }
    if c.quic != nil {
        c.quic_set_write_secret(QUIC_ENCRYPTION_LEVEL_HANDSHAKE, hs.suite.id, client_secret)
        {
            let err = c.quic_set_read_secret(QUIC_ENCRYPTION_LEVEL_HANDSHAKE, hs.suite.id, server_secret)
            if err != nil {
                return err
            }
        }
    }
    err = c.config.write_key_log(KEY_LOG_LABEL_CLIENT_HANDSHAKE, hs.hello.random, client_secret)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return err
    }
    err = c.config.write_key_log(KEY_LOG_LABEL_SERVER_HANDSHAKE, hs.hello.random, server_secret)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return err
    }
    hs.master_secret = handshake_secret.master_secret()
    return nil
}

function (mutable hs: &ClientHandshakeStateTLS13).read_server_parameters() -> Error {
    let mutable c = hs.c
    let (msg, err) = c.read_handshake(hs.transcript)
    if err != nil {
        return err
    }
    let (encrypted_extensions, ok) = try_as<&EncryptedExtensionsMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(encrypted_extensions, msg)
    }
    {
        let err = check_alpn(hs.hello.alpn_protocols, encrypted_extensions.alpn_protocol, c.quic != nil)
        if err != nil {
            c.send_alert(ALERT_NO_APPLICATION_PROTOCOL)
            return err
        }
    }
    c.client_protocol = encrypted_extensions.alpn_protocol
    if c.quic != nil {
        if encrypted_extensions.quic_transport_parameters == nil {
            c.send_alert(ALERT_MISSING_EXTENSION)
            return errors::new("tls: server did not send a quic_transport_parameters extension")
        }
        c.quic_set_transport_parameters(encrypted_extensions.quic_transport_parameters)
    } else {
        if encrypted_extensions.quic_transport_parameters != nil {
            c.send_alert(ALERT_UNSUPPORTED_EXTENSION)
            return errors::new("tls: server sent an unexpected quic_transport_parameters extension")
        }
    }
    if not hs.hello.early_data and encrypted_extensions.early_data {
        c.send_alert(ALERT_UNSUPPORTED_EXTENSION)
        return errors::new("tls: server sent an unexpected early_data extension")
    }
    if hs.hello.early_data and not encrypted_extensions.early_data {
        c.quic_rejected_early_data()
    }
    if encrypted_extensions.early_data {
        if hs.session.cipher_suite != c.cipher_suite {
            c.send_alert(ALERT_HANDSHAKE_FAILURE)
            return errors::new("tls: server accepted 0-RTT with the wrong cipher suite")
        }
        if hs.session.alpn_protocol != c.client_protocol {
            c.send_alert(ALERT_HANDSHAKE_FAILURE)
            return errors::new("tls: server accepted 0-RTT with the wrong ALPN")
        }
    }
    if hs.ech_context != nil {
        if hs.ech_context.ech_rejected {
            hs.ech_context.retry_configs = encrypted_extensions.ech_retry_configs
        } else if encrypted_extensions.ech_retry_configs != nil {
            c.send_alert(ALERT_UNSUPPORTED_EXTENSION)
            return errors::new("tls: server sent encrypted client hello retry configs after accepting encrypted client hello")
        }
    }
    return nil
}

function (mutable hs: &ClientHandshakeStateTLS13).read_server_certificate() -> Error {
    let mutable c = hs.c
    if hs.using_psk {
        if c.config.verify_connection != nil {
            {
                let err = c.config.verify_connection(c.connection_state_locked())
                if err != nil {
                    c.send_alert(ALERT_BAD_CERTIFICATE)
                    return err
                }
            }
        }
        return nil
    }
    let (mutable msg, mutable err) = c.read_handshake(hs.transcript)
    if err != nil {
        return err
    }
    let (cert_req, mutable ok) = try_as<&CertificateRequestMsgTLS13>(msg)
    if ok {
        hs.cert_req = cert_req
        (msg, err) = c.read_handshake(hs.transcript)
        if err != nil {
            return err
        }
    }
    let mutable cert_msg: &CertificateMsgTLS13 = nil
    (cert_msg, ok) = try_as<&CertificateMsgTLS13>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(cert_msg, msg)
    }
    if cert_msg.certificate.certificate.length() == 0 {
        c.send_alert(ALERT_DECODE_ERROR)
        return errors::new("tls: received empty certificates message")
    }
    c.scts = cert_msg.certificate.signed_certificate_timestamps
    c.ocsp_response_field = cert_msg.certificate.ocsp_staple
    {
        let err = c.verify_server_certificate(cert_msg.certificate.certificate)
        if err != nil {
            return err
        }
    }
    (msg, err) = c.read_handshake(nil)
    if err != nil {
        return err
    }
    let mutable cert_verify: &CertificateVerifyMsg = nil
    (cert_verify, ok) = try_as<&CertificateVerifyMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(cert_verify, msg)
    }
    if not is_supported_signature_algorithm(cert_verify.signature_algorithm, supported_signature_algorithms(c.vers, c.vers)) or not is_supported_signature_algorithm(cert_verify.signature_algorithm, signature_schemes_for_public_key(c.vers, c.peer_certificates[0].public_key)) {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: certificate used with invalid signature algorithm")
    }
    let mutable sig_type: byte = 0
    let mutable sig_hash: crypto::Hash = 0
    (sig_type, sig_hash, err) = type_and_hash_from_signature_scheme(cert_verify.signature_algorithm)
    if err != nil {
        return c.send_alert(ALERT_INTERNAL_ERROR)
    }
    if sig_type == SIGNATURE_PKCS1V15 or sig_hash == crypto::SHA1 {
        return c.send_alert(ALERT_INTERNAL_ERROR)
    }
    let signed = signed_message(SERVER_SIGNATURE_CONTEXT, hs.transcript)
    {
        let err = verify_handshake_signature(sig_type, c.peer_certificates[0].public_key, sig_hash, signed, cert_verify.signature)
        if err != nil {
            c.send_alert(ALERT_DECRYPT_ERROR)
            return errors::new("tls: invalid signature by the server certificate: " + err.error())
        }
    }
    c.peer_sig_alg = cert_verify.signature_algorithm
    {
        let err = transcript_msg(cert_verify, hs.transcript)
        if err != nil {
            return err
        }
    }
    return nil
}

function (mutable hs: &ClientHandshakeStateTLS13).read_server_finished() -> Error {
    let mutable c = hs.c
    let (msg, mutable err) = c.read_handshake(nil)
    if err != nil {
        return err
    }
    let (finished, ok) = try_as<&FinishedMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(finished, msg)
    }
    let expected_mac = hs.suite.finished_hash(c.in.traffic_secret, hs.transcript)
    if not hmac::equal(expected_mac, finished.verify_data) {
        c.send_alert(ALERT_DECRYPT_ERROR)
        return errors::new("tls: invalid server finished hash")
    }
    {
        let err = transcript_msg(finished, hs.transcript)
        if err != nil {
            return err
        }
    }
    hs.traffic_secret = hs.master_secret.client_application_traffic_secret(hs.transcript)
    let server_secret = hs.master_secret.server_application_traffic_secret(hs.transcript)
    {
        let err = c.set_read_traffic_secret(hs.suite, QUIC_ENCRYPTION_LEVEL_APPLICATION, server_secret, false)
        if err != nil {
            return err
        }
    }
    err = c.config.write_key_log(KEY_LOG_LABEL_CLIENT_TRAFFIC, hs.hello.random, hs.traffic_secret)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return err
    }
    err = c.config.write_key_log(KEY_LOG_LABEL_SERVER_TRAFFIC, hs.hello.random, server_secret)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return err
    }
    c.ekm = hs.suite.export_keying_material(hs.master_secret, hs.transcript)
    return nil
}

function (mutable hs: &ClientHandshakeStateTLS13).send_client_certificate() -> Error {
    let mutable c = hs.c
    if hs.cert_req == nil {
        return nil
    }
    if hs.ech_context != nil and hs.ech_context.ech_rejected {
        {
            let (_, err) = hs.c.write_handshake_record(&CertificateMsgTLS13 {}, hs.transcript)
            if err != nil {
                return err
            }
        }
        return nil
    }
    let (cert, mutable err) = c.get_client_certificate(&CertificateRequestInfo {
        acceptable_c_as: hs.cert_req.certificate_authorities,
        signature_schemes: hs.cert_req.supported_signature_algorithms,
        version: c.vers,
        ctx: hs.ctx,
    })
    if err != nil {
        return err
    }
    if cert != nil {
        hs.c.local_certificate = cert.certificate
    }
    let mutable cert_msg = &CertificateMsgTLS13 {}
    cert_msg.certificate = *cert
    cert_msg.scts = hs.cert_req.scts and cert.signed_certificate_timestamps.length() > 0
    cert_msg.ocsp_stapling = hs.cert_req.ocsp_stapling and cert.ocsp_staple.length() > 0
    {
        let (_, err) = hs.c.write_handshake_record(cert_msg, hs.transcript)
        if err != nil {
            return err
        }
    }
    if cert.certificate.length() == 0 {
        return nil
    }
    let mutable cert_verify_msg = &CertificateVerifyMsg {}
    cert_verify_msg.has_signature_algorithm = true
    (cert_verify_msg.signature_algorithm, err) = select_signature_scheme(c.vers, cert, hs.cert_req.supported_signature_algorithms)
    if err != nil {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return err
    }
    let mutable sig_type: byte = 0
    let mutable sig_hash: crypto::Hash = 0
    (sig_type, sig_hash, err) = type_and_hash_from_signature_scheme(cert_verify_msg.signature_algorithm)
    if err != nil {
        return c.send_alert(ALERT_INTERNAL_ERROR)
    }
    let signed = signed_message(CLIENT_SIGNATURE_CONTEXT, hs.transcript)
    let mutable sign_opts = sig_hash as crypto::SignerOpts
    if sig_type == SIGNATURE_RSAPSS {
        sign_opts = &rsa::PSSOptions { salt_length: rsa::PSS_SALT_LENGTH_EQUALS_HASH, hash: sig_hash }
    }
    let mutable sig: [byte] = nil
    (sig, err) = crypto::sign_message(assert_as<crypto::Signer>(cert.private_key), c.config.rand_inner(), signed, sign_opts)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return errors::new("tls: failed to sign handshake: " + err.error())
    }
    cert_verify_msg.signature = sig
    {
        let (_, err) = hs.c.write_handshake_record(cert_verify_msg, hs.transcript)
        if err != nil {
            return err
        }
    }
    return nil
}

function (mutable hs: &ClientHandshakeStateTLS13).send_client_finished() -> Error {
    let mutable c = hs.c
    let finished = &FinishedMsg { verify_data: hs.suite.finished_hash(c.out.traffic_secret, hs.transcript) }
    {
        let (_, err) = hs.c.write_handshake_record(finished, hs.transcript)
        if err != nil {
            return err
        }
    }
    c.set_write_traffic_secret(hs.suite, QUIC_ENCRYPTION_LEVEL_APPLICATION, hs.traffic_secret)
    if not c.config.session_tickets_disabled and c.config.client_session_cache != nil {
        c.resumption_secret = hs.master_secret.resumption_master_secret(hs.transcript)
    }
    if c.quic != nil {
        c.quic_set_write_secret(QUIC_ENCRYPTION_LEVEL_APPLICATION, hs.suite.id, hs.traffic_secret)
    }
    return nil
}

function (mutable c: &Conn).handle_new_session_ticket(msg: &NewSessionTicketMsgTLS13) -> Error {
    if not c.is_client {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return errors::new("tls: received new session ticket from a client")
    }
    if c.config.session_tickets_disabled or c.config.client_session_cache == nil {
        return nil
    }
    if msg.lifetime == 0 {
        return nil
    }
    let lifetime = (msg.lifetime as time::Duration) * time::SECOND
    if lifetime > MAX_SESSION_TICKET_LIFETIME {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: received a session ticket with invalid lifetime")
    }
    if msg.label.length() == 0 {
        c.send_alert(ALERT_DECODE_ERROR)
        return errors::new("tls: received a session ticket with empty opaque ticket label")
    }
    if c.quic != nil and msg.max_early_data != 0 and msg.max_early_data != 0xffffffff {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: invalid early data for QUIC connection")
    }
    let cipher_suite = cipher_suite_tls13_by_id(c.cipher_suite)
    if cipher_suite == nil or c.resumption_secret == nil {
        return c.send_alert(ALERT_INTERNAL_ERROR)
    }
    let psk = tls13::expand_label(cipher_suite.hash.new, c.resumption_secret, "resumption", msg.nonce, cipher_suite.hash.size())
    let mutable session = c.session_state()
    session.secret = psk
    session.use_by = c.config.time_inner().add(lifetime).unix() as uint64
    session.age_add = msg.age_add
    session.early_data = c.quic != nil and msg.max_early_data == 0xffffffff
    session.ticket = msg.label
    if c.quic != nil and c.quic.enable_session_events {
        c.quic_store_session(session)
        return nil
    }
    let cs = &ClientSessionState { session: session }
    {
        let cache_key = c.client_session_cache_key()
        if cache_key != "" {
            c.config.client_session_cache.put(cache_key, cs)
        }
    }
    return nil
}
