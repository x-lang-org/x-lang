// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/handshake_server_tls13.go
module tls

import bytes
import context
import crypto
import crypto.hkdf
import crypto.hmac
import crypto.hpke
import crypto.internal.fips140.tls13
import crypto.rsa
import crypto.tls.internal.fips140tls
import crypto.x509
import errors
import fmt
import hash
import internal.byteorder
import io
import slices
import sort
import time

// MAX_CLIENT_PSK_IDENTITIES is the number of client PSK identities the server will
// attempt to validate. It will ignore the rest not to let cheap ClientHello
// messages cause too much work in session ticket decryption attempts.
const MAX_CLIENT_PSK_IDENTITIES = 5

struct EchServerContext {
    hpke_context: &hpke::Recipient,
    config_id: uint8,
    ciphersuite: EchCipher,
    transcript: hash::Hash,
    inner: boolean,
}

struct ServerHandshakeStateTLS13 {
    c: &Conn,
    ctx: context::Context,
    client_hello: &ClientHelloMsg,
    hello: &ServerHelloMsg,
    sent_dummy_ccs: boolean,
    using_psk: boolean,
    early_data: boolean,
    suite: &CipherSuiteTLS13,
    cert: &Certificate,
    sig_alg: SignatureScheme,
    early_secret: &tls13::EarlySecret,
    shared_key: [byte],
    handshake_secret: &tls13::HandshakeSecret,
    master_secret: &tls13::MasterSecret,
    traffic_secret: [byte],
    transcript: hash::Hash,
    client_finished: [byte],
    ech_context: &EchServerContext,
}

function (mutable hs: &ServerHandshakeStateTLS13).handshake() -> Error {
    let mutable c = hs.c
    {
        let err = hs.process_client_hello()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.check_for_resumption()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.pick_certificate()
        if err != nil {
            return err
        }
    }
    c.buffering = true
    {
        let err = hs.send_server_parameters()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.send_server_certificate()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.send_server_finished()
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
    {
        let err = hs.read_client_certificate()
        if err != nil {
            return err
        }
    }
    {
        let err = hs.read_client_finished()
        if err != nil {
            return err
        }
    }
    c.is_handshake_complete.store(true)
    return nil
}

function (mutable hs: &ServerHandshakeStateTLS13).process_client_hello() -> Error {
    let mutable c = hs.c
    hs.hello = &ServerHelloMsg {}
    hs.hello.vers = VERSION_TLS12
    hs.hello.supported_version = c.vers
    if hs.client_hello.supported_versions.length() == 0 {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: client used the legacy version field to negotiate TLS 1.3")
    }
    for id in hs.client_hello.cipher_suites {
        if id == TLS_FALLBACK_SCSV {
            if c.vers < c.config.max_supported_version(ROLE_SERVER, c.quic != nil) {
                c.send_alert(ALERT_INAPPROPRIATE_FALLBACK)
                return errors::new("tls: client using inappropriate protocol fallback")
            }
            break
        }
    }
    if hs.client_hello.compression_methods.length() != 1 or hs.client_hello.compression_methods[0] != COMPRESSION_NONE {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: TLS 1.3 client supports illegal compression methods")
    }
    hs.hello.random = ([byte])::with_length(32)
    {
        let (_, err) = io::read_full(c.config.rand_inner(), hs.hello.random)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return err
        }
    }
    if hs.client_hello.secure_renegotiation.length() != 0 {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return errors::new("tls: initial handshake had non-empty renegotiation extension")
    }
    if hs.client_hello.early_data and c.quic != nil {
        if hs.client_hello.psk_identities.length() == 0 {
            c.send_alert(ALERT_ILLEGAL_PARAMETER)
            return errors::new("tls: early_data without pre_shared_key")
        }
    } else if hs.client_hello.early_data {
        c.send_alert(ALERT_UNSUPPORTED_EXTENSION)
        return errors::new("tls: client sent unexpected early data")
    }
    hs.hello.session_id = hs.client_hello.session_id
    hs.hello.compression_method = COMPRESSION_NONE
    let mutable preference_list = default_cipher_suites_tls13
    if not has_aesgcm_hardware_support or not is_aesgcm_preferred(hs.client_hello.cipher_suites) {
        preference_list = default_cipher_suites_tls13_no_aes
    }
    if fips140tls::required() {
        preference_list = allowed_cipher_suites_tls13_fips
    }
    for suite_id in preference_list {
        hs.suite = mutual_cipher_suite_tls13(hs.client_hello.cipher_suites, suite_id)
        if hs.suite != nil {
            break
        }
    }
    if hs.suite == nil {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return fmt::errorf("tls: no cipher suite supported by both client and server; client offered: %x", hs.client_hello.cipher_suites)
    }
    c.cipher_suite = hs.suite.id
    hs.hello.cipher_suite = hs.suite.id
    hs.transcript = hs.suite.hash.new()
    let mutable preferred_groups = c.config.curve_preferences_inner(c.vers)
    preferred_groups = slices::delete_func(preferred_groups, function(group: CurveID) -> boolean {
        return not slices::contains(hs.client_hello.supported_curves, group)
    })
    if preferred_groups.length() == 0 {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return errors::new("tls: no key exchanges supported by both client and server")
    }
    let has_key_share = function(group: CurveID) -> boolean {
        for ks in hs.client_hello.key_shares {
            if ks.group == group {
                return true
            }
        }
        return false
    }
    sort::slice_stable(preferred_groups, function(i: integer, j: integer) -> boolean {
        return has_key_share(preferred_groups[i]) and not has_key_share(preferred_groups[j])
    })
    sort::slice_stable(preferred_groups, function(i: integer, j: integer) -> boolean {
        return is_pq_key_exchange(preferred_groups[i]) and not is_pq_key_exchange(preferred_groups[j])
    })
    let selected_group = preferred_groups[0]
    let mutable client_key_share: &KeyShare = nil
    for ks in hs.client_hello.key_shares {
        if ks.group == selected_group {
            client_key_share = &ks
            break
        }
    }
    if client_key_share == nil {
        let (ks, err) = hs.do_hello_retry_request(selected_group)
        if err != nil {
            return err
        }
        client_key_share = ks
    }
    c.curve_id = selected_group
    let (ke, mutable err) = key_exchange_for_curve_id(selected_group)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return errors::new("tls: internal error: supportsCurve accepted unimplemented curve")
    }
    (hs.shared_key, hs.hello.server_share, err) = ke.server_shared_secret(c.config.rand_inner(), client_key_share.data)
    if err != nil {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: invalid client key share")
    }
    let mutable selected_proto: string = ""
    (selected_proto, err) = negotiate_alpn(c.config.next_protos, hs.client_hello.alpn_protocols, c.quic != nil)
    if err != nil {
        c.send_alert(ALERT_NO_APPLICATION_PROTOCOL)
        return err
    }
    c.client_protocol = selected_proto
    if c.quic != nil {
        for v in hs.client_hello.supported_versions {
            if v < VERSION_TLS13 {
                c.send_alert(ALERT_PROTOCOL_VERSION)
                return errors::new("tls: client offered TLS version older than TLS 1.3")
            }
        }
        if hs.client_hello.quic_transport_parameters == nil {
            c.send_alert(ALERT_MISSING_EXTENSION)
            return errors::new("tls: client did not send a quic_transport_parameters extension")
        }
        c.quic_set_transport_parameters(hs.client_hello.quic_transport_parameters)
    } else {
        if hs.client_hello.quic_transport_parameters != nil {
            c.send_alert(ALERT_UNSUPPORTED_EXTENSION)
            return errors::new("tls: client sent an unexpected quic_transport_parameters extension")
        }
    }
    c.server_name = hs.client_hello.server_name
    return nil
}

function (mutable hs: &ServerHandshakeStateTLS13).check_for_resumption() -> Error {
    let mutable c = hs.c
    if c.config.session_tickets_disabled {
        return nil
    }
    let mutable mode_ok = false
    for mode in hs.client_hello.psk_modes {
        if mode == PSK_MODE_DHE {
            mode_ok = true
            break
        }
    }
    if not mode_ok {
        return nil
    }
    if hs.client_hello.psk_identities.length() != hs.client_hello.psk_binders.length() {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: invalid or missing PSK binders")
    }
    if hs.client_hello.psk_identities.length() == 0 {
        return nil
    }
    for (i, identity) in hs.client_hello.psk_identities {
        if i >= MAX_CLIENT_PSK_IDENTITIES {
            break
        }
        let mutable session_state: &SessionState = nil
        if c.config.unwrap_session != nil {
            let mutable err: Error = nil
            (session_state, err) = c.config.unwrap_session(identity.label, c.connection_state_locked())
            if err != nil {
                return err
            }
            if session_state == nil {
                continue
            }
        } else {
            let plaintext = c.config.decrypt_ticket_inner(identity.label, c.ticket_keys)
            if plaintext == nil {
                continue
            }
            let mutable err: Error = nil
            (session_state, err) = parse_session_state(plaintext)
            if err != nil {
                continue
            }
        }
        if session_state.version != VERSION_TLS13 {
            continue
        }
        let created_at = time::unix(session_state.created_at as int64, 0)
        if c.config.time_inner().sub(created_at) > MAX_SESSION_TICKET_LIFETIME {
            continue
        }
        let psk_suite = cipher_suite_tls13_by_id(session_state.cipher_suite)
        if psk_suite == nil or psk_suite.hash != hs.suite.hash {
            continue
        }
        let session_has_client_certs = session_state.peer_certificates.length() != 0
        let need_client_certs = requires_client_cert(c.config.client_auth)
        if need_client_certs and not session_has_client_certs {
            continue
        }
        if session_has_client_certs and c.config.client_auth == NO_CLIENT_CERT {
            continue
        }
        if session_has_client_certs and c.config.time_inner().after(session_state.peer_certificates[0].not_after) {
            continue
        }
        session_state = auth_policy_session(session_state)
        if session_state == nil {
            continue
        }
        let opts = x509::VerifyOptions { current_time: c.config.time_inner(), roots: c.config.client_c_as, key_usages: [x509::EXT_KEY_USAGE_CLIENT_AUTH] }
        if session_has_client_certs and c.config.client_auth >= VERIFY_CLIENT_CERT_IF_GIVEN and not any_valid_verified_chain(session_state.verified_chains, opts) {
            continue
        }
        if c.quic != nil and c.quic.enable_session_events {
            {
                let err = c.quic_resume_session(session_state)
                if err != nil {
                    return err
                }
            }
        }
        hs.early_secret = tls13::new_early_secret(hs.suite.hash.new, session_state.secret)
        let binder_key = hs.early_secret.resumption_binder_key()
        let transcript = clone_hash(hs.transcript, hs.suite.hash)
        if transcript == nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return errors::new("tls: internal error: failed to clone hash")
        }
        let (client_hello_bytes, err) = hs.client_hello.marshal_without_binders()
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return err
        }
        transcript.write(client_hello_bytes)
        let psk_binder = hs.suite.finished_hash(binder_key, transcript)
        if not hmac::equal(hs.client_hello.psk_binders[i], psk_binder) {
            c.send_alert(ALERT_DECRYPT_ERROR)
            return errors::new("tls: invalid PSK binder")
        }
        if c.quic != nil and hs.client_hello.early_data and i == 0 and session_state.early_data and session_state.cipher_suite == hs.suite.id and session_state.alpn_protocol == c.client_protocol {
            hs.early_data = true
            let transcript = hs.suite.hash.new()
            {
                let err = transcript_msg(hs.client_hello, transcript)
                if err != nil {
                    return err
                }
            }
            let early_traffic_secret = hs.early_secret.client_early_traffic_secret(transcript)
            {
                let err = c.quic_set_read_secret(QUIC_ENCRYPTION_LEVEL_EARLY, hs.suite.id, early_traffic_secret)
                if err != nil {
                    return err
                }
            }
        }
        c.did_resume = true
        c.peer_certificates = session_state.peer_certificates
        c.ocsp_response_field = session_state.ocsp_response
        c.scts = session_state.scts
        c.verified_chains = session_state.verified_chains
        hs.hello.selected_identity_present = true
        hs.hello.selected_identity = i as uint16
        hs.using_psk = true
        return nil
    }
    return nil
}

// clone_hash uses `hash::Cloner` to clone in. If `hash::Cloner`
// is not implemented or not supported, then it falls back to the
// [encoding.BinaryMarshaler] and [encoding.BinaryUnmarshaler]
// interfaces implemented by standard library hashes to clone the state of in
// to a new instance of h. It returns nil if the operation fails.
function clone_hash(in: hash::Hash, h: crypto::Hash) -> hash::Hash {
    {
        let (cloner, ok) = try_as<hash::Cloner>(in)
        if ok {
            {
                let (out, err) = cloner.clone()
                if err == nil {
                    return out
                }
            }
        }
    }
    // Recreate the interface to avoid importing encoding.
    interface BinaryMarshaler {
        function marshal_binary() -> ([byte], Error)
        function unmarshal_binary(data: [byte]) -> Error
    }
    let (marshaler, mutable ok) = try_as<BinaryMarshaler>(in)
    if not ok {
        return nil
    }
    let (state, err) = marshaler.marshal_binary()
    if err != nil {
        return nil
    }
    let out = h.new()
    let mutable unmarshaler: BinaryMarshaler = nil
    (unmarshaler, ok) = try_as<BinaryMarshaler>(out)
    if not ok {
        return nil
    }
    {
        let err = unmarshaler.unmarshal_binary(state)
        if err != nil {
            return nil
        }
    }
    return out
}

function (mutable hs: &ServerHandshakeStateTLS13).pick_certificate() -> Error {
    let mutable c = hs.c
    if hs.using_psk {
        return nil
    }
    if hs.client_hello.supported_signature_algorithms.length() == 0 {
        return c.send_alert(ALERT_MISSING_EXTENSION)
    }
    let (certificate, mutable err) = c.config.get_certificate_inner(client_hello_info(hs.ctx, c, hs.client_hello))
    if err != nil {
        if err == err_no_certificates {
            c.send_alert(ALERT_UNRECOGNIZED_NAME)
        } else {
            c.send_alert(ALERT_INTERNAL_ERROR)
        }
        return err
    }
    if certificate != nil {
        hs.c.local_certificate = certificate.certificate
    }
    (hs.sig_alg, err) = select_signature_scheme(c.vers, certificate, hs.client_hello.supported_signature_algorithms)
    if err != nil {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return err
    }
    hs.cert = certificate
    return nil
}

// ServerHandshakeStateTLS13.send_dummy_change_cipher_spec sends a ChangeCipherSpec record for compatibility
// with middleboxes that didn't implement TLS correctly. See RFC 8446, Appendix D.4.
function (mutable hs: &ServerHandshakeStateTLS13).send_dummy_change_cipher_spec() -> Error {
    if hs.c.quic != nil {
        return nil
    }
    if hs.sent_dummy_ccs {
        return nil
    }
    hs.sent_dummy_ccs = true
    return hs.c.write_change_cipher_record()
}

function (mutable hs: &ServerHandshakeStateTLS13).do_hello_retry_request(selected_group: CurveID) -> (&KeyShare, Error) {
    let mutable c = hs.c
    if c.hand.len() != 0 {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return (nil, errors::new("tls: handshake buffer not empty before HelloRetryRequest"))
    }
    {
        let err = transcript_msg(hs.client_hello, hs.transcript)
        if err != nil {
            return (nil, err)
        }
    }
    let ch_hash = hs.transcript.sum(nil)
    hs.transcript.reset()
    hs.transcript.write([TYPE_MESSAGE_HASH, 0, 0, ch_hash.length() as uint8])
    hs.transcript.write(ch_hash)
    let mutable hello_retry_request = &ServerHelloMsg {
        vers: hs.hello.vers,
        random: hello_retry_request_random,
        session_id: hs.hello.session_id,
        cipher_suite: hs.hello.cipher_suite,
        compression_method: hs.hello.compression_method,
        supported_version: hs.hello.supported_version,
        selected_group: selected_group,
    }
    if hs.ech_context != nil {
        hello_retry_request.encrypted_client_hello = ([byte])::with_length(8)
        let conf_transcript = clone_hash(hs.transcript, hs.suite.hash)
        {
            let err = transcript_msg(hello_retry_request, conf_transcript)
            if err != nil {
                return (nil, err)
            }
        }
        let h = hs.suite.hash.new
        let (prf, err) = hkdf::extract(h, hs.client_hello.random, nil)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return (nil, err)
        }
        let accept_confirmation = tls13::expand_label(h, prf, "hrr ech accept confirmation", conf_transcript.sum(nil), 8)
        hello_retry_request.encrypted_client_hello = accept_confirmation
    }
    {
        let (_, err) = hs.c.write_handshake_record(hello_retry_request, hs.transcript)
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err = hs.send_dummy_change_cipher_spec()
        if err != nil {
            return (nil, err)
        }
    }
    let (msg, err) = c.read_handshake(nil)
    if err != nil {
        return (nil, err)
    }
    let (mutable client_hello, ok) = try_as<&ClientHelloMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return (nil, unexpected_message_error(client_hello, msg))
    }
    if hs.ech_context != nil {
        if client_hello.encrypted_client_hello.length() == 0 {
            c.send_alert(ALERT_MISSING_EXTENSION)
            return (nil, errors::new("tls: second client hello missing encrypted client hello extension"))
        }
        let (ech_type, ech_ciphersuite, config_id, encap, payload, err) = parse_ech_ext(client_hello.encrypted_client_hello)
        if err != nil {
            c.send_alert(ALERT_DECODE_ERROR)
            return (nil, errors::new("tls: client sent invalid encrypted client hello extension"))
        }
        if (ech_type == OUTER_ECH_EXT and hs.ech_context.inner) or (ech_type == INNER_ECH_EXT and not hs.ech_context.inner) {
            c.send_alert(ALERT_DECODE_ERROR)
            return (nil, errors::new("tls: unexpected switch in encrypted client hello extension type"))
        }
        if ech_type == OUTER_ECH_EXT {
            if ech_ciphersuite != hs.ech_context.ciphersuite or config_id != hs.ech_context.config_id or encap.length() != 0 {
                c.send_alert(ALERT_ILLEGAL_PARAMETER)
                return (nil, errors::new("tls: second client hello encrypted client hello extension does not match"))
            }
            let (encoded_inner, mutable err) = decrypt_ech_payload(hs.ech_context.hpke_context, client_hello.original, payload)
            if err != nil {
                c.send_alert(ALERT_DECRYPT_ERROR)
                return (nil, errors::new("tls: failed to decrypt second client hello encrypted client hello extension payload"))
            }
            let mutable ech_inner: &ClientHelloMsg = nil
            (ech_inner, err) = decode_inner_client_hello(client_hello, encoded_inner)
            if err != nil {
                c.send_alert(ALERT_ILLEGAL_PARAMETER)
                return (nil, errors::new("tls: client sent invalid encrypted client hello extension"))
            }
            client_hello = ech_inner
        }
    }
    if client_hello.key_shares.length() != 1 {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return (nil, errors::new("tls: client didn't send one key share in second ClientHello"))
    }
    let ks = &client_hello.key_shares[0]
    if ks.group != selected_group {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return (nil, errors::new("tls: client sent unexpected key share in second ClientHello"))
    }
    if client_hello.early_data {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return (nil, errors::new("tls: client indicated early data in second ClientHello"))
    }
    if illegal_client_hello_change(client_hello, hs.client_hello) {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return (nil, errors::new("tls: client illegally modified second ClientHello"))
    }
    c.did_hrr = true
    hs.client_hello = client_hello
    return (ks, nil)
}

// illegal_client_hello_change reports whether the two ClientHello messages are
// different, with the exception of the changes allowed before and after a
// HelloRetryRequest. See RFC 8446, Section 4.1.2.
function illegal_client_hello_change(ch: &ClientHelloMsg, ch1: &ClientHelloMsg) -> boolean {
    if ch.supported_versions.length() != ch1.supported_versions.length() or ch.cipher_suites.length() != ch1.cipher_suites.length() or ch.supported_curves.length() != ch1.supported_curves.length() or ch.supported_signature_algorithms.length() != ch1.supported_signature_algorithms.length() or ch.supported_signature_algorithms_cert.length() != ch1.supported_signature_algorithms_cert.length() or ch.alpn_protocols.length() != ch1.alpn_protocols.length() {
        return true
    }
    for i in 0..<ch.supported_versions.length() {
        if ch.supported_versions[i] != ch1.supported_versions[i] {
            return true
        }
    }
    for i in 0..<ch.cipher_suites.length() {
        if ch.cipher_suites[i] != ch1.cipher_suites[i] {
            return true
        }
    }
    for i in 0..<ch.supported_curves.length() {
        if ch.supported_curves[i] != ch1.supported_curves[i] {
            return true
        }
    }
    for i in 0..<ch.supported_signature_algorithms.length() {
        if ch.supported_signature_algorithms[i] != ch1.supported_signature_algorithms[i] {
            return true
        }
    }
    for i in 0..<ch.supported_signature_algorithms_cert.length() {
        if ch.supported_signature_algorithms_cert[i] != ch1.supported_signature_algorithms_cert[i] {
            return true
        }
    }
    for i in 0..<ch.alpn_protocols.length() {
        if ch.alpn_protocols[i] != ch1.alpn_protocols[i] {
            return true
        }
    }
    return ch.vers != ch1.vers or not bytes::equal(ch.random, ch1.random) or not bytes::equal(ch.session_id, ch1.session_id) or not bytes::equal(ch.compression_methods, ch1.compression_methods) or ch.server_name != ch1.server_name or ch.ocsp_stapling != ch1.ocsp_stapling or not bytes::equal(ch.supported_points, ch1.supported_points) or ch.ticket_supported != ch1.ticket_supported or not bytes::equal(ch.session_ticket, ch1.session_ticket) or ch.secure_renegotiation_supported != ch1.secure_renegotiation_supported or not bytes::equal(ch.secure_renegotiation, ch1.secure_renegotiation) or ch.scts != ch1.scts or not bytes::equal(ch.cookie, ch1.cookie) or not bytes::equal(ch.psk_modes, ch1.psk_modes)
}

function (mutable hs: &ServerHandshakeStateTLS13).send_server_parameters() -> Error {
    let mutable c = hs.c
    if hs.ech_context != nil {
        hs.hello.random[32 - 8..].copy_from(([byte])::with_length(8))
        let ech_transcript = clone_hash(hs.transcript, hs.suite.hash)
        ech_transcript.write(hs.client_hello.original)
        {
            let err = transcript_msg(hs.hello, ech_transcript)
            if err != nil {
                return err
            }
        }
        let h = hs.suite.hash.new
        let (prk, err) = hkdf::extract(h, hs.client_hello.random, nil)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return err
        }
        let accept_confirmation = tls13::expand_label(h, prk, "ech accept confirmation", ech_transcript.sum(nil), 8)
        hs.hello.random[32 - 8..].copy_from(accept_confirmation)
    }
    {
        let err = transcript_msg(hs.client_hello, hs.transcript)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = hs.c.write_handshake_record(hs.hello, hs.transcript)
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
    let mutable early_secret = hs.early_secret
    if early_secret == nil {
        early_secret = tls13::new_early_secret(hs.suite.hash.new, nil)
    }
    hs.handshake_secret = early_secret.handshake_secret(hs.shared_key)
    let server_secret = hs.handshake_secret.server_handshake_traffic_secret(hs.transcript)
    c.set_write_traffic_secret(hs.suite, QUIC_ENCRYPTION_LEVEL_HANDSHAKE, server_secret)
    let client_secret = hs.handshake_secret.client_handshake_traffic_secret(hs.transcript)
    {
        let err = c.set_read_traffic_secret(hs.suite, QUIC_ENCRYPTION_LEVEL_HANDSHAKE, client_secret, false)
        if err != nil {
            return err
        }
    }
    if c.quic != nil {
        c.quic_set_write_secret(QUIC_ENCRYPTION_LEVEL_HANDSHAKE, hs.suite.id, server_secret)
        {
            let err = c.quic_set_read_secret(QUIC_ENCRYPTION_LEVEL_HANDSHAKE, hs.suite.id, client_secret)
            if err != nil {
                return err
            }
        }
    }
    let mutable err = c.config.write_key_log(KEY_LOG_LABEL_CLIENT_HANDSHAKE, hs.client_hello.random, client_secret)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return err
    }
    err = c.config.write_key_log(KEY_LOG_LABEL_SERVER_HANDSHAKE, hs.client_hello.random, server_secret)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return err
    }
    let mutable encrypted_extensions = &EncryptedExtensionsMsg {}
    encrypted_extensions.alpn_protocol = c.client_protocol
    if c.quic != nil {
        let (p, err) = c.quic_get_transport_parameters()
        if err != nil {
            return err
        }
        encrypted_extensions.quic_transport_parameters = p
        encrypted_extensions.early_data = hs.early_data
    }
    if not hs.c.did_resume and hs.client_hello.server_name != "" {
        encrypted_extensions.server_name_ack = true
    }
    let mutable ech_keys = hs.c.config.encrypted_client_hello_keys
    if hs.c.config.get_encrypted_client_hello_keys != nil {
        (ech_keys, err) = hs.c.config.get_encrypted_client_hello_keys(client_hello_info(hs.ctx, c, hs.client_hello))
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return err
        }
    }
    if ech_keys.length() > 0 and hs.client_hello.encrypted_client_hello.length() > 0 and hs.ech_context == nil {
        (encrypted_extensions.ech_retry_configs, err) = build_retry_config_list(ech_keys)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return err
        }
    }
    {
        let (_, err) = hs.c.write_handshake_record(encrypted_extensions, hs.transcript)
        if err != nil {
            return err
        }
    }
    return nil
}

function (hs: &ServerHandshakeStateTLS13).request_client_cert() -> boolean {
    return hs.c.config.client_auth >= REQUEST_CLIENT_CERT and not hs.using_psk
}

function (mutable hs: &ServerHandshakeStateTLS13).send_server_certificate() -> Error {
    let mutable c = hs.c
    if hs.using_psk {
        return nil
    }
    if hs.request_client_cert() {
        let mutable cert_req = &CertificateRequestMsgTLS13 {}
        cert_req.ocsp_stapling = true
        cert_req.scts = true
        cert_req.supported_signature_algorithms = supported_signature_algorithms(c.vers, c.vers)
        cert_req.supported_signature_algorithms_cert = supported_signature_algorithms_cert(c.vers, c.vers)
        if c.config.client_c_as != nil {
            cert_req.certificate_authorities = c.config.client_c_as.subjects()
        }
        {
            let (_, err) = hs.c.write_handshake_record(cert_req, hs.transcript)
            if err != nil {
                return err
            }
        }
    }
    let mutable cert_msg = &CertificateMsgTLS13 {}
    cert_msg.certificate = *hs.cert
    cert_msg.scts = hs.client_hello.scts and hs.cert.signed_certificate_timestamps.length() > 0
    cert_msg.ocsp_stapling = hs.client_hello.ocsp_stapling and hs.cert.ocsp_staple.length() > 0
    {
        let (_, err) = hs.c.write_handshake_record(cert_msg, hs.transcript)
        if err != nil {
            return err
        }
    }
    let mutable cert_verify_msg = &CertificateVerifyMsg {}
    cert_verify_msg.has_signature_algorithm = true
    cert_verify_msg.signature_algorithm = hs.sig_alg
    let (sig_type, sig_hash, mutable err) = type_and_hash_from_signature_scheme(hs.sig_alg)
    if err != nil {
        return c.send_alert(ALERT_INTERNAL_ERROR)
    }
    let signed = signed_message(SERVER_SIGNATURE_CONTEXT, hs.transcript)
    let mutable sign_opts = sig_hash as crypto::SignerOpts
    if sig_type == SIGNATURE_RSAPSS {
        sign_opts = &rsa::PSSOptions { salt_length: rsa::PSS_SALT_LENGTH_EQUALS_HASH, hash: sig_hash }
    }
    let mutable sig: [byte] = nil
    (sig, err) = crypto::sign_message(assert_as<crypto::Signer>(hs.cert.private_key), c.config.rand_inner(), signed, sign_opts)
    if err != nil {
        let public = (assert_as<crypto::Signer>(hs.cert.private_key)).public()
        {
            let (mutable rsa_key, ok) = try_as<&rsa::PublicKey>(public)
            if ok and sig_type == SIGNATURE_RSAPSS and rsa_key.n.bit_len() / 8 < sig_hash.size() * 2 + 2 {
                c.send_alert(ALERT_HANDSHAKE_FAILURE)
            } else {
                c.send_alert(ALERT_INTERNAL_ERROR)
            }
        }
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

function (mutable hs: &ServerHandshakeStateTLS13).send_server_finished() -> Error {
    let mutable c = hs.c
    let finished = &FinishedMsg { verify_data: hs.suite.finished_hash(c.out.traffic_secret, hs.transcript) }
    {
        let (_, err) = hs.c.write_handshake_record(finished, hs.transcript)
        if err != nil {
            return err
        }
    }
    hs.master_secret = hs.handshake_secret.master_secret()
    hs.traffic_secret = hs.master_secret.client_application_traffic_secret(hs.transcript)
    let server_secret = hs.master_secret.server_application_traffic_secret(hs.transcript)
    c.set_write_traffic_secret(hs.suite, QUIC_ENCRYPTION_LEVEL_APPLICATION, server_secret)
    if c.quic != nil {
        c.quic_set_write_secret(QUIC_ENCRYPTION_LEVEL_APPLICATION, hs.suite.id, server_secret)
    }
    let mutable err = c.config.write_key_log(KEY_LOG_LABEL_CLIENT_TRAFFIC, hs.client_hello.random, hs.traffic_secret)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return err
    }
    err = c.config.write_key_log(KEY_LOG_LABEL_SERVER_TRAFFIC, hs.client_hello.random, server_secret)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return err
    }
    c.ekm = hs.suite.export_keying_material(hs.master_secret, hs.transcript)
    if not hs.request_client_cert() {
        {
            let err = hs.send_session_tickets()
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function (hs: &ServerHandshakeStateTLS13).should_send_session_tickets() -> boolean {
    if hs.c.config.session_tickets_disabled {
        return false
    }
    if hs.c.quic != nil {
        return false
    }
    return slices::contains(hs.client_hello.psk_modes, PSK_MODE_DHE)
}

function (mutable hs: &ServerHandshakeStateTLS13).send_session_tickets() -> Error {
    let mutable c = hs.c
    hs.client_finished = hs.suite.finished_hash(c.in.traffic_secret, hs.transcript)
    let finished_msg = &FinishedMsg { verify_data: hs.client_finished }
    {
        let err = transcript_msg(finished_msg, hs.transcript)
        if err != nil {
            return err
        }
    }
    c.resumption_secret = hs.master_secret.resumption_master_secret(hs.transcript)
    if not hs.should_send_session_tickets() {
        return nil
    }
    return c.send_session_ticket(false, nil)
}

function (mutable c: &Conn).send_session_ticket(early_data: boolean, extra: [[byte]]) -> Error {
    let suite = cipher_suite_tls13_by_id(c.cipher_suite)
    if suite == nil {
        return errors::new("tls: internal error: unknown cipher suite")
    }
    let psk = tls13::expand_label(suite.hash.new, c.resumption_secret, "resumption", nil, suite.hash.size())
    let mutable m = &NewSessionTicketMsgTLS13 {}
    let mutable state = c.session_state()
    state.secret = psk
    state.early_data = early_data
    state.extra = extra
    if c.config.wrap_session != nil {
        let mutable err: Error = nil
        (m.label, err) = c.config.wrap_session(c.connection_state_locked(), state)
        if err != nil {
            return err
        }
    } else {
        let (state_bytes, mutable err) = state.bytes()
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return err
        }
        (m.label, err) = c.config.encrypt_ticket_inner(state_bytes, c.ticket_keys)
        if err != nil {
            return err
        }
    }
    m.lifetime = (MAX_SESSION_TICKET_LIFETIME / time::SECOND) as uint32
    let age_add = ([byte])::with_length(4)
    {
        let (_, err) = c.config.rand_inner().read(age_add)
        if err != nil {
            return err
        }
    }
    m.age_add = byteorder::le_uint32(age_add)
    if early_data {
        m.max_early_data = 0xffffffff
    }
    {
        let (_, err) = c.write_handshake_record(m, nil)
        if err != nil {
            return err
        }
    }
    return nil
}

function (mutable hs: &ServerHandshakeStateTLS13).read_client_certificate() -> Error {
    let mutable c = hs.c
    if not hs.request_client_cert() {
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
    let (cert_msg, ok) = try_as<&CertificateMsgTLS13>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(cert_msg, msg)
    }
    {
        let err = c.process_certs_from_client(cert_msg.certificate)
        if err != nil {
            return err
        }
    }
    if c.config.verify_connection != nil {
        {
            let err = c.config.verify_connection(c.connection_state_locked())
            if err != nil {
                c.send_alert(ALERT_BAD_CERTIFICATE)
                return err
            }
        }
    }
    if cert_msg.certificate.certificate.length() != 0 {
        (msg, err) = c.read_handshake(nil)
        if err != nil {
            return err
        }
        let (cert_verify, ok) = try_as<&CertificateVerifyMsg>(msg)
        if not ok {
            c.send_alert(ALERT_UNEXPECTED_MESSAGE)
            return unexpected_message_error(cert_verify, msg)
        }
        if not is_supported_signature_algorithm(cert_verify.signature_algorithm, supported_signature_algorithms(c.vers, c.vers)) or not is_supported_signature_algorithm(cert_verify.signature_algorithm, signature_schemes_for_public_key(c.vers, c.peer_certificates[0].public_key)) {
            c.send_alert(ALERT_ILLEGAL_PARAMETER)
            return errors::new("tls: client certificate used with invalid signature algorithm")
        }
        let (sig_type, sig_hash, err) = type_and_hash_from_signature_scheme(cert_verify.signature_algorithm)
        if err != nil {
            return c.send_alert(ALERT_INTERNAL_ERROR)
        }
        if sig_type == SIGNATURE_PKCS1V15 or sig_hash == crypto::SHA1 {
            return c.send_alert(ALERT_INTERNAL_ERROR)
        }
        let signed = signed_message(CLIENT_SIGNATURE_CONTEXT, hs.transcript)
        {
            let err = verify_handshake_signature(sig_type, c.peer_certificates[0].public_key, sig_hash, signed, cert_verify.signature)
            if err != nil {
                c.send_alert(ALERT_DECRYPT_ERROR)
                return errors::new("tls: invalid signature by the client certificate: " + err.error())
            }
        }
        c.peer_sig_alg = cert_verify.signature_algorithm
        {
            let err = transcript_msg(cert_verify, hs.transcript)
            if err != nil {
                return err
            }
        }
    }
    {
        let err = hs.send_session_tickets()
        if err != nil {
            return err
        }
    }
    return nil
}

function (hs: &ServerHandshakeStateTLS13).read_client_finished() -> Error {
    let mutable c = hs.c
    let (msg, err) = c.read_handshake(nil)
    if err != nil {
        return err
    }
    let (finished, ok) = try_as<&FinishedMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(finished, msg)
    }
    if not hmac::equal(hs.client_finished, finished.verify_data) {
        c.send_alert(ALERT_DECRYPT_ERROR)
        return errors::new("tls: invalid client finished hash")
    }
    {
        let err = c.set_read_traffic_secret(hs.suite, QUIC_ENCRYPTION_LEVEL_APPLICATION, hs.traffic_secret, false)
        if err != nil {
            return err
        }
    }
    return nil
}
