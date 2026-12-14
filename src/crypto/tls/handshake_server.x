// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/handshake_server.go
module tls

import context
import crypto
import crypto.ecdsa
import crypto.ed25519
import crypto.mldsa
import crypto.rsa
import crypto.subtle
import crypto.tls.internal.fips140tls
import crypto.x509
import errors
import fmt
import hash
import io
import time

// ServerHandshakeState contains details of a server handshake in progress.
// It's discarded once the handshake has completed.
struct ServerHandshakeState {
    c: &Conn,
    ctx: context::Context,
    client_hello: &ClientHelloMsg,
    hello: &ServerHelloMsg,
    suite: &CipherSuite_inner,
    ecdhe_ok: boolean,
    ec_sign_ok: boolean,
    rsa_decrypt_ok: boolean,
    rsa_sign_ok: boolean,
    session_state: &SessionState,
    finished_hash: FinishedHash,
    master_secret: [byte],
    cert: &Certificate,
}

// Conn.server_handshake performs a TLS handshake as a server.
function (mutable c: &Conn).server_handshake(ctx: context::Context) -> Error {
    let (client_hello, ech, err) = c.read_client_hello(ctx)
    if err != nil {
        return err
    }
    if c.vers == VERSION_TLS13 {
        let mutable hs = ServerHandshakeStateTLS13 { c: c, ctx: ctx, client_hello: client_hello, ech_context: ech }
        return hs.handshake()
    }
    let mutable hs = ServerHandshakeState { c: c, ctx: ctx, client_hello: client_hello }
    return hs.handshake()
}

function (mutable hs: &ServerHandshakeState).handshake() -> Error {
    let mutable c = hs.c
    {
        let err = hs.process_client_hello()
        if err != nil {
            return err
        }
    }
    c.buffering = true
    {
        let err = hs.check_for_resumption()
        if err != nil {
            return err
        }
    }
    if hs.session_state != nil {
        {
            let err = hs.do_resume_handshake()
            if err != nil {
                return err
            }
        }
        {
            let err = hs.establish_keys()
            if err != nil {
                return err
            }
        }
        {
            let err = hs.send_session_ticket()
            if err != nil {
                return err
            }
        }
        {
            let err = hs.send_finished(c.server_finished[..])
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
        c.client_finished_is_first = false
        {
            let err = hs.read_finished(nil)
            if err != nil {
                return err
            }
        }
    } else {
        {
            let err = hs.pick_cipher_suite()
            if err != nil {
                return err
            }
        }
        {
            let err = hs.do_full_handshake()
            if err != nil {
                return err
            }
        }
        {
            let err = hs.establish_keys()
            if err != nil {
                return err
            }
        }
        {
            let err = hs.read_finished(c.client_finished[..])
            if err != nil {
                return err
            }
        }
        c.client_finished_is_first = true
        c.buffering = true
        {
            let err = hs.send_session_ticket()
            if err != nil {
                return err
            }
        }
        {
            let err = hs.send_finished(nil)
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
    }
    c.ekm = ekm_from_master_secret(c.vers, hs.suite, hs.master_secret, hs.client_hello.random, hs.hello.random)
    c.is_handshake_complete.store(true)
    return nil
}

// Conn.read_client_hello reads a ClientHello message and selects the protocol version.
function (mutable c: &Conn).read_client_hello(ctx: context::Context) -> (&ClientHelloMsg, &EchServerContext, Error) {
    let (msg, mutable err) = c.read_handshake(nil)
    if err != nil {
        return (nil, nil, err)
    }
    let (mutable client_hello, mutable ok) = try_as<&ClientHelloMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return (nil, nil, unexpected_message_error(client_hello, msg))
    }
    let mutable ech: &EchServerContext = nil
    if client_hello.encrypted_client_hello.length() != 0 {
        let mutable ech_keys = c.config.encrypted_client_hello_keys
        if c.config.get_encrypted_client_hello_keys != nil {
            (ech_keys, err) = c.config.get_encrypted_client_hello_keys(client_hello_info(ctx, c, client_hello))
            if err != nil {
                c.send_alert(ALERT_INTERNAL_ERROR)
                return (nil, nil, err)
            }
        }
        (client_hello, ech, err) = c.process_ech_client_hello(client_hello, ech_keys)
        if err != nil {
            return (nil, nil, err)
        }
    }
    let mutable config_for_client: &Config = nil
    let mutable original_config = c.config
    if c.config.get_config_for_client != nil {
        let chi = client_hello_info(ctx, c, client_hello)
        {
            (config_for_client, err) = c.config.get_config_for_client(chi)
            if err != nil {
                c.send_alert(ALERT_INTERNAL_ERROR)
                return (nil, nil, err)
            } else if config_for_client != nil {
                c.config = config_for_client
            }
        }
    }
    c.ticket_keys = original_config.ticket_keys(config_for_client)
    let mutable client_versions = client_hello.supported_versions
    if client_hello.vers >= VERSION_TLS13 and client_versions.length() == 0 {
        client_versions = supported_versions_from_max(VERSION_TLS12)
    } else if client_versions.length() == 0 {
        client_versions = supported_versions_from_max(client_hello.vers)
    }
    (c.vers, ok) = c.config.mutual_version(ROLE_SERVER, c.quic != nil, client_versions)
    if not ok {
        c.send_alert(ALERT_PROTOCOL_VERSION)
        return (nil, nil, fmt::errorf("tls: client offered only unsupported versions: %x", client_versions))
    }
    c.have_vers = true
    c.in.version = c.vers
    c.out.version = c.vers
    if c.vers != VERSION_TLS13 and ech != nil and not ech.inner {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return (nil, nil, errors::new("tls: Encrypted Client Hello cannot be used pre-TLS 1.3"))
    }
    return (client_hello, ech, nil)
}

function (mutable hs: &ServerHandshakeState).process_client_hello() -> Error {
    let mutable c = hs.c
    hs.hello = &ServerHelloMsg {}
    hs.hello.vers = c.vers
    let mutable found_compression = false
    for compression in hs.client_hello.compression_methods {
        if compression == COMPRESSION_NONE {
            found_compression = true
            break
        }
    }
    if not found_compression {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: client does not support uncompressed connections")
    }
    hs.hello.random = ([byte])::with_length(32)
    let mutable server_random = hs.hello.random
    let max_vers = c.config.max_supported_version(ROLE_SERVER, c.quic != nil)
    if (max_vers >= VERSION_TLS12 and c.vers < max_vers) or testing_only_force_downgrade_canary {
        if c.vers == VERSION_TLS12 {
            server_random[24..].copy_from(DOWNGRADE_CANARY_TLS12)
        } else {
            server_random[24..].copy_from(DOWNGRADE_CANARY_TLS11)
        }
        server_random = server_random[..<24]
    }
    let (_, mutable err) = io::read_full(c.config.rand_inner(), server_random)
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return err
    }
    if hs.client_hello.secure_renegotiation.length() != 0 {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return errors::new("tls: initial handshake had non-empty renegotiation extension")
    }
    hs.hello.extended_master_secret = hs.client_hello.extended_master_secret
    hs.hello.secure_renegotiation_supported = hs.client_hello.secure_renegotiation_supported
    hs.hello.compression_method = COMPRESSION_NONE
    if hs.client_hello.server_name.length() > 0 {
        c.server_name = hs.client_hello.server_name
    }
    let mutable selected_proto: string = ""
    (selected_proto, err) = negotiate_alpn(c.config.next_protos, hs.client_hello.alpn_protocols, false)
    if err != nil {
        c.send_alert(ALERT_NO_APPLICATION_PROTOCOL)
        return err
    }
    hs.hello.alpn_protocol = selected_proto
    c.client_protocol = selected_proto
    (hs.cert, err) = c.config.get_certificate_inner(client_hello_info(hs.ctx, c, hs.client_hello))
    if err != nil {
        if err == err_no_certificates {
            c.send_alert(ALERT_UNRECOGNIZED_NAME)
        } else {
            c.send_alert(ALERT_INTERNAL_ERROR)
        }
        return err
    }
    if hs.client_hello.scts {
        hs.hello.scts = hs.cert.signed_certificate_timestamps
    }
    (hs.ecdhe_ok, err) = supports_ecdhe(c.config, c.vers, hs.client_hello.supported_curves, hs.client_hello.supported_points)
    if err != nil {
        c.send_alert(ALERT_MISSING_EXTENSION)
        return err
    }
    if hs.ecdhe_ok and hs.client_hello.supported_points.length() > 0 {
        hs.hello.supported_points = [POINT_FORMAT_UNCOMPRESSED]
    }
    {
        let (priv, ok) = try_as<crypto::Signer>(hs.cert.private_key)
        if ok {
            when priv.public() is {
                &ecdsa::PublicKey => {
                    hs.ec_sign_ok = true
                }
                ed25519::PublicKey => {
                    hs.ec_sign_ok = true
                }
                &rsa::PublicKey => {
                    hs.rsa_sign_ok = true
                }
                &mldsa::PublicKey => {
                    c.send_alert(ALERT_INTERNAL_ERROR)
                    return fmt::errorf("tls: ML-DSA certificates require TLS 1.3, but client negotiated %s", version_name(c.vers))
                }
                _ => {
                    c.send_alert(ALERT_INTERNAL_ERROR)
                    return fmt::errorf("tls: unsupported signing key type (%T)", priv.public())
                }
            }
        }
    }
    {
        let (priv, ok) = try_as<crypto::Decrypter>(hs.cert.private_key)
        if ok {
            when priv.public() is {
                &rsa::PublicKey => {
                    hs.rsa_decrypt_ok = true
                }
                _ => {
                    c.send_alert(ALERT_INTERNAL_ERROR)
                    return fmt::errorf("tls: unsupported decryption key type (%T)", priv.public())
                }
            }
        }
    }
    return nil
}

// negotiate_alpn picks a shared ALPN protocol that both sides support in server
// preference order. If ALPN is not configured or the peer doesn't support it,
// it returns "" and no error.
function negotiate_alpn(server_protos: [string], client_protos: [string], quic: boolean) -> (string, Error) {
    if server_protos.length() == 0 or client_protos.length() == 0 {
        if quic and server_protos.length() != 0 {
            return ("", fmt::errorf("tls: client did not request an application protocol"))
        }
        return ("", nil)
    }
    let mutable http11fallback: boolean = false
    for s in server_protos {
        for c in client_protos {
            if s == c {
                return (s, nil)
            }
            if s == "h2" and c == "http/1.1" {
                http11fallback = true
            }
        }
    }
    if http11fallback {
        return ("", nil)
    }
    return ("", fmt::errorf("tls: client requested unsupported application protocols (%q)", client_protos))
}

// supports_ecdhe returns whether ECDHE key exchanges can be used with this
// pre-TLS 1.3 client.
function supports_ecdhe(mutable c: &Config, version: uint16, supported_curves: [CurveID], supported_points: [uint8]) -> (boolean, Error) {
    let mutable supports_curve = false
    for curve in supported_curves {
        if c.supports_curve(version, curve) {
            supports_curve = true
            break
        }
    }
    let mutable supports_point_format = false
    let mutable offered_non_compressed_format = false
    for point_format in supported_points {
        if point_format == POINT_FORMAT_UNCOMPRESSED {
            supports_point_format = true
        } else {
            offered_non_compressed_format = true
        }
    }
    if supported_points.length() == 0 {
        supports_point_format = true
    } else if offered_non_compressed_format and not supports_point_format {
        return (false, errors::new("tls: client offered only incompatible point formats"))
    }
    return (supports_curve and supports_point_format, nil)
}

function (mutable hs: &ServerHandshakeState).pick_cipher_suite() -> Error {
    let mutable c = hs.c
    let preference_list = c.config.cipher_suites_inner(is_aesgcm_preferred(hs.client_hello.cipher_suites))
    hs.suite = select_cipher_suite(preference_list, hs.client_hello.cipher_suites, hs.cipher_suite_ok)
    if hs.suite == nil {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return fmt::errorf("tls: no cipher suite supported by both client and server; client offered: %x", hs.client_hello.cipher_suites)
    }
    c.cipher_suite = hs.suite.id
    for id in hs.client_hello.cipher_suites {
        if id == TLS_FALLBACK_SCSV {
            if hs.client_hello.vers < c.config.max_supported_version(ROLE_SERVER, c.quic != nil) {
                c.send_alert(ALERT_INAPPROPRIATE_FALLBACK)
                return errors::new("tls: client using inappropriate protocol fallback")
            }
            break
        }
    }
    return nil
}

function (hs: &ServerHandshakeState).cipher_suite_ok(c: &CipherSuite_inner) -> boolean {
    if c.flags & SUITE_ECDHE != 0 {
        if not hs.ecdhe_ok {
            return false
        }
        if c.flags & SUITE_EC_SIGN != 0 {
            if not hs.ec_sign_ok {
                return false
            }
        } else if not hs.rsa_sign_ok {
            return false
        }
    } else if not hs.rsa_decrypt_ok {
        return false
    }
    if hs.c.vers < VERSION_TLS12 and c.flags & SUITE_TLS12 != 0 {
        return false
    }
    return true
}

// ServerHandshakeState.check_for_resumption reports whether we should perform resumption on this connection.
function (mutable hs: &ServerHandshakeState).check_for_resumption() -> Error {
    let mutable c = hs.c
    if c.config.session_tickets_disabled {
        return nil
    }
    let mutable session_state: &SessionState = nil
    if c.config.unwrap_session != nil {
        let (ss, err) = c.config.unwrap_session(hs.client_hello.session_ticket, c.connection_state_locked())
        if err != nil {
            return err
        }
        if ss == nil {
            return nil
        }
        session_state = ss
    } else {
        let plaintext = c.config.decrypt_ticket_inner(hs.client_hello.session_ticket, c.ticket_keys)
        if plaintext == nil {
            return nil
        }
        let (ss, err) = parse_session_state(plaintext)
        if err != nil {
            return nil
        }
        session_state = ss
    }
    let created_at = time::unix(session_state.created_at as int64, 0)
    if c.config.time_inner().sub(created_at) > MAX_SESSION_TICKET_LIFETIME {
        return nil
    }
    if c.vers != session_state.version {
        return nil
    }
    let mutable cipher_suite_ok = false
    for id in hs.client_hello.cipher_suites {
        if id == session_state.cipher_suite {
            cipher_suite_ok = true
            break
        }
    }
    if not cipher_suite_ok {
        return nil
    }
    let suite = select_cipher_suite([session_state.cipher_suite], c.config.supported_cipher_suites(), hs.cipher_suite_ok)
    if suite == nil {
        return nil
    }
    let session_has_client_certs = session_state.peer_certificates.length() != 0
    let need_client_certs = requires_client_cert(c.config.client_auth)
    if need_client_certs and not session_has_client_certs {
        return nil
    }
    if session_has_client_certs and c.config.client_auth == NO_CLIENT_CERT {
        return nil
    }
    if session_has_client_certs and c.config.time_inner().after(session_state.peer_certificates[0].not_after) {
        return nil
    }
    session_state = auth_policy_session(session_state)
    if session_state == nil {
        return nil
    }
    let opts = x509::VerifyOptions { current_time: c.config.time_inner(), roots: c.config.client_c_as, key_usages: [x509::EXT_KEY_USAGE_CLIENT_AUTH] }
    if session_has_client_certs and c.config.client_auth >= VERIFY_CLIENT_CERT_IF_GIVEN and not any_valid_verified_chain(session_state.verified_chains, opts) {
        return nil
    }
    if not kex_policy_allows_session(session_state.version, session_state.curve_id) {
        return nil
    }
    if not session_state.ext_master_secret and hs.client_hello.extended_master_secret {
        return nil
    }
    if session_state.ext_master_secret and not hs.client_hello.extended_master_secret {
        return errors::new("tls: session supported extended_master_secret but client does not")
    }
    if not session_state.ext_master_secret and fips140tls::required() {
        if fips140ems.value() != "0" {
            return nil
        }
        fips140ems.inc_non_default()
    }
    c.peer_certificates = session_state.peer_certificates
    c.ocsp_response_field = session_state.ocsp_response
    c.scts = session_state.scts
    c.verified_chains = session_state.verified_chains
    c.ext_master_secret = session_state.ext_master_secret
    hs.session_state = session_state
    hs.suite = suite
    c.curve_id = session_state.curve_id
    c.did_resume = true
    return nil
}

function (mutable hs: &ServerHandshakeState).do_resume_handshake() -> Error {
    let mutable c = hs.c
    hs.hello.cipher_suite = hs.suite.id
    c.cipher_suite = hs.suite.id
    hs.hello.session_id = hs.client_hello.session_id
    hs.hello.ticket_supported = true
    hs.finished_hash = new_finished_hash(c.vers, hs.suite)
    hs.finished_hash.discard_handshake_buffer()
    {
        let err = transcript_msg(hs.client_hello, &hs.finished_hash)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = hs.c.write_handshake_record(hs.hello, &hs.finished_hash)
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
    hs.master_secret = hs.session_state.secret
    return nil
}

function (mutable hs: &ServerHandshakeState).do_full_handshake() -> Error {
    let mutable c = hs.c
    if hs.client_hello.ocsp_stapling and hs.cert.ocsp_staple.length() > 0 {
        hs.hello.ocsp_stapling = true
    }
    if hs.client_hello.server_name != "" {
        hs.hello.server_name_ack = true
    }
    hs.hello.ticket_supported = hs.client_hello.ticket_supported and not c.config.session_tickets_disabled
    hs.hello.cipher_suite = hs.suite.id
    hs.finished_hash = new_finished_hash(hs.c.vers, hs.suite)
    if c.config.client_auth == NO_CLIENT_CERT {
        hs.finished_hash.discard_handshake_buffer()
    }
    {
        let err = transcript_msg(hs.client_hello, &hs.finished_hash)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = hs.c.write_handshake_record(hs.hello, &hs.finished_hash)
        if err != nil {
            return err
        }
    }
    let mutable cert_msg = &CertificateMsg {}
    cert_msg.certificates = hs.cert.certificate
    c.local_certificate = hs.cert.certificate
    {
        let (_, err) = hs.c.write_handshake_record(cert_msg, &hs.finished_hash)
        if err != nil {
            return err
        }
    }
    if hs.hello.ocsp_stapling {
        let mutable cert_status = &CertificateStatusMsg {}
        cert_status.response = hs.cert.ocsp_staple
        {
            let (_, err) = hs.c.write_handshake_record(cert_status, &hs.finished_hash)
            if err != nil {
                return err
            }
        }
    }
    let key_agreement = hs.suite.ka(c.vers)
    let (skx, mutable err) = key_agreement.generate_server_key_exchange(c.config, hs.cert, hs.client_hello, hs.hello)
    if err != nil {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return err
    }
    if skx != nil {
        {
            let (key_agreement, ok) = try_as<&EcdheKeyAgreement>(key_agreement)
            if ok {
                c.curve_id = key_agreement.curve_id
                c.peer_sig_alg = key_agreement.signature_algorithm
            }
        }
        {
            let (_, err) = hs.c.write_handshake_record(skx, &hs.finished_hash)
            if err != nil {
                return err
            }
        }
    }
    let mutable cert_req: &CertificateRequestMsg = nil
    if c.config.client_auth >= REQUEST_CLIENT_CERT {
        cert_req = &CertificateRequestMsg {}
        cert_req.certificate_types = [CERT_TYPE_RSA_SIGN as byte, CERT_TYPE_ECDSA_SIGN as byte]
        if c.vers >= VERSION_TLS12 {
            cert_req.has_signature_algorithm = true
            cert_req.supported_signature_algorithms = supported_signature_algorithms(c.vers, c.vers)
        }
        if c.config.client_c_as != nil {
            cert_req.certificate_authorities = c.config.client_c_as.subjects()
        }
        {
            let (_, err) = hs.c.write_handshake_record(cert_req, &hs.finished_hash)
            if err != nil {
                return err
            }
        }
    }
    let hello_done = &ServerHelloDoneMsg {}
    {
        let (_, err) = hs.c.write_handshake_record(hello_done, &hs.finished_hash)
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
    let mutable pub: crypto::PublicKey = nil
    let mutable msg: any = nil
    (msg, err) = c.read_handshake(&hs.finished_hash)
    if err != nil {
        return err
    }
    if c.config.client_auth >= REQUEST_CLIENT_CERT {
        let (cert_msg, ok) = try_as<&CertificateMsg>(msg)
        if not ok {
            c.send_alert(ALERT_UNEXPECTED_MESSAGE)
            return unexpected_message_error(cert_msg, msg)
        }
        {
            let err = c.process_certs_from_client(Certificate { certificate: cert_msg.certificates })
            if err != nil {
                return err
            }
        }
        if cert_msg.certificates.length() != 0 {
            pub = c.peer_certificates[0].public_key
        }
        (msg, err) = c.read_handshake(&hs.finished_hash)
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
    let (ckx, ok) = try_as<&ClientKeyExchangeMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(ckx, msg)
    }
    let mutable pre_master_secret: [byte] = nil
    (pre_master_secret, err) = key_agreement.process_client_key_exchange(c.config, hs.cert, ckx, c.vers)
    if err != nil {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return err
    }
    if hs.hello.extended_master_secret {
        c.ext_master_secret = true
        hs.master_secret = ext_master_from_pre_master_secret(c.vers, hs.suite, pre_master_secret, hs.finished_hash.sum())
    } else {
        if fips140tls::required() {
            if fips140ems.value() != "0" {
                c.send_alert(ALERT_HANDSHAKE_FAILURE)
                return errors::new("tls: FIPS 140-3 requires the use of Extended Master Secret")
            }
            fips140ems.inc_non_default()
        }
        hs.master_secret = master_from_pre_master_secret(c.vers, hs.suite, pre_master_secret, hs.client_hello.random, hs.hello.random)
    }
    {
        let err = c.config.write_key_log(KEY_LOG_LABEL_TLS12, hs.client_hello.random, hs.master_secret)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return err
        }
    }
    if c.peer_certificates.length() > 0 {
        (msg, err) = c.read_handshake(nil)
        if err != nil {
            return err
        }
        let (cert_verify, ok) = try_as<&CertificateVerifyMsg>(msg)
        if not ok {
            c.send_alert(ALERT_UNEXPECTED_MESSAGE)
            return unexpected_message_error(cert_verify, msg)
        }
        let mutable sig_type: uint8 = 0
        let mutable sig_hash: crypto::Hash = 0
        if c.vers >= VERSION_TLS12 {
            if not is_supported_signature_algorithm(cert_verify.signature_algorithm, cert_req.supported_signature_algorithms) {
                c.send_alert(ALERT_ILLEGAL_PARAMETER)
                return errors::new("tls: client certificate used with invalid signature algorithm")
            }
            (sig_type, sig_hash, err) = type_and_hash_from_signature_scheme(cert_verify.signature_algorithm)
            if err != nil {
                return c.send_alert(ALERT_INTERNAL_ERROR)
            }
            if sig_hash == crypto::SHA1 {
                tlssha1.value()
                tlssha1.inc_non_default()
            }
            if hs.finished_hash.buffer == nil {
                c.send_alert(ALERT_INTERNAL_ERROR)
                return errors::new("tls: internal error: did not keep handshake transcript for TLS 1.2")
            }
            {
                let err = verify_handshake_signature(sig_type, pub, sig_hash, hs.finished_hash.buffer, cert_verify.signature)
                if err != nil {
                    c.send_alert(ALERT_DECRYPT_ERROR)
                    return errors::new("tls: invalid signature by the client certificate: " + err.error())
                }
            }
        } else {
            (sig_type, sig_hash, err) = legacy_type_and_hash_from_public_key(pub)
            if err != nil {
                c.send_alert(ALERT_ILLEGAL_PARAMETER)
                return err
            }
            let signed = hs.finished_hash.hash_for_client_certificate(sig_type)
            {
                let err = verify_legacy_handshake_signature(sig_type, pub, sig_hash, signed, cert_verify.signature)
                if err != nil {
                    c.send_alert(ALERT_DECRYPT_ERROR)
                    return errors::new("tls: invalid signature by the client certificate: " + err.error())
                }
            }
        }
        c.peer_sig_alg = cert_verify.signature_algorithm
        {
            let err = transcript_msg(cert_verify, &hs.finished_hash)
            if err != nil {
                return err
            }
        }
    }
    hs.finished_hash.discard_handshake_buffer()
    return nil
}

function (hs: &ServerHandshakeState).establish_keys() -> Error {
    let mutable c = hs.c
    let (client_mac, server_mac, client_key, server_key, client_iv, server_iv) = keys_from_master_secret(c.vers, hs.suite, hs.master_secret, hs.client_hello.random, hs.hello.random, hs.suite.mac_len, hs.suite.key_len, hs.suite.iv_len)
    let mutable client_cipher: any = nil
    let mutable server_cipher: any = nil
    let mutable client_hash: hash::Hash = nil
    let mutable server_hash: hash::Hash = nil
    if hs.suite.aead == nil {
        client_cipher = hs.suite.cipher(client_key, client_iv, true)
        client_hash = hs.suite.mac(client_mac)
        server_cipher = hs.suite.cipher(server_key, server_iv, false)
        server_hash = hs.suite.mac(server_mac)
    } else {
        client_cipher = hs.suite.aead(client_key, client_iv)
        server_cipher = hs.suite.aead(server_key, server_iv)
    }
    c.in.prepare_cipher_spec(c.vers, client_cipher, client_hash)
    c.out.prepare_cipher_spec(c.vers, server_cipher, server_hash)
    return nil
}

function (mutable hs: &ServerHandshakeState).read_finished(out: [byte]) -> Error {
    let mutable c = hs.c
    {
        let err = c.read_change_cipher_spec()
        if err != nil {
            return err
        }
    }
    let (msg, err) = c.read_handshake(nil)
    if err != nil {
        return err
    }
    let (client_finished, ok) = try_as<&FinishedMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(client_finished, msg)
    }
    let verify = hs.finished_hash.client_sum(hs.master_secret)
    if verify.length() != client_finished.verify_data.length() or subtle::constant_time_compare(verify, client_finished.verify_data) != 1 {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return errors::new("tls: client's Finished message is incorrect")
    }
    {
        let err = transcript_msg(client_finished, &hs.finished_hash)
        if err != nil {
            return err
        }
    }
    out.copy_from(verify)
    return nil
}

function (mutable hs: &ServerHandshakeState).send_session_ticket() -> Error {
    if not hs.hello.ticket_supported {
        return nil
    }
    let mutable c = hs.c
    let mutable m = &NewSessionTicketMsg {}
    let mutable state = c.session_state()
    state.secret = hs.master_secret
    if hs.session_state != nil {
        state.created_at = hs.session_state.created_at
    }
    if c.config.wrap_session != nil {
        let mutable err: Error = nil
        (m.ticket, err) = c.config.wrap_session(c.connection_state_locked(), state)
        if err != nil {
            return err
        }
    } else {
        let (state_bytes, mutable err) = state.bytes()
        if err != nil {
            return err
        }
        (m.ticket, err) = c.config.encrypt_ticket_inner(state_bytes, c.ticket_keys)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = hs.c.write_handshake_record(m, &hs.finished_hash)
        if err != nil {
            return err
        }
    }
    return nil
}

function (mutable hs: &ServerHandshakeState).send_finished(out: [byte]) -> Error {
    let mutable c = hs.c
    {
        let err = c.write_change_cipher_record()
        if err != nil {
            return err
        }
    }
    let mutable finished = &FinishedMsg {}
    finished.verify_data = hs.finished_hash.server_sum(hs.master_secret)
    {
        let (_, err) = hs.c.write_handshake_record(finished, &hs.finished_hash)
        if err != nil {
            return err
        }
    }
    out.copy_from(finished.verify_data)
    return nil
}

// Conn.process_certs_from_client takes a chain of client certificates either from a
// certificateMsg message or a certificateMsgTLS13 message and verifies them.
function (mutable c: &Conn).process_certs_from_client(certificate: Certificate) -> Error {
    let certificates = certificate.certificate
    let mutable certs = ([&x509::Certificate])::with_length(certificates.length())
    let mutable err: Error = nil
    for (i, asn1_data) in certificates {
        {
            (certs[i], err) = x509::parse_certificate(asn1_data)
            if err != nil {
                c.send_alert(ALERT_DECODE_ERROR)
                return errors::new("tls: failed to parse client certificate: " + err.error())
            }
        }
        if certs[i].public_key_algorithm == x509::RSA {
            let n = (assert_as<&rsa::PublicKey>(certs[i].public_key)).n.bit_len()
            {
                let (max, ok) = check_key_size(n)
                if not ok {
                    c.send_alert(ALERT_BAD_CERTIFICATE)
                    return fmt::errorf("tls: client sent certificate containing RSA key larger than %d bits", max)
                }
            }
        }
    }
    if certs.length() == 0 and requires_client_cert(c.config.client_auth) {
        if c.vers == VERSION_TLS13 {
            c.send_alert(ALERT_CERTIFICATE_REQUIRED)
        } else {
            c.send_alert(ALERT_HANDSHAKE_FAILURE)
        }
        return errors::new("tls: client didn't provide a certificate")
    }
    if c.config.client_auth >= VERIFY_CLIENT_CERT_IF_GIVEN and certs.length() > 0 {
        let mutable opts = x509::VerifyOptions {
            roots: c.config.client_c_as,
            current_time: c.config.time_inner(),
            intermediates: x509::new_cert_pool(),
            key_usages: [x509::EXT_KEY_USAGE_CLIENT_AUTH],
        }
        for cert in certs[1..] {
            opts.intermediates.add_cert(cert)
        }
        let (chains, mutable err) = certs[0].verify(opts)
        if err != nil {
            {
                let (_, ok) = errors::as_type<x509::UnknownAuthorityError>(err)
                if ok {
                    c.send_alert(ALERT_UNKNOWN_CA)
                } else {
                    {
                        let (err_certificate_invalid, ok) = errors::as_type<x509::CertificateInvalidError>(err)
                        if ok and err_certificate_invalid.reason == x509::EXPIRED {
                            c.send_alert(ALERT_CERTIFICATE_EXPIRED)
                        } else {
                            c.send_alert(ALERT_BAD_CERTIFICATE)
                        }
                    }
                }
            }
            return &CertificateVerificationError { unverified_certificates: certs, err: err }
        }
        (c.verified_chains, err) = allowed_chains(chains)
        if err != nil {
            c.send_alert(ALERT_BAD_CERTIFICATE)
            return &CertificateVerificationError { unverified_certificates: certs, err: err }
        }
    }
    c.peer_certificates = certs
    c.ocsp_response_field = certificate.ocsp_staple
    c.scts = certificate.signed_certificate_timestamps
    if certs.length() > 0 {
        if not auth_policy_allows_public_key(certs[0].public_key) {
            c.send_alert(ALERT_BAD_CERTIFICATE)
            let err = &PolicyError { setting: "tlsauth", value: auth_policy, msg: "client's certificate" }
            return &CertificateVerificationError { unverified_certificates: certs, err: err }
        }
        when certs[0].public_key is {
            &ecdsa::PublicKey | &rsa::PublicKey | ed25519::PublicKey => {
            }
            &mldsa::PublicKey => {
                if c.vers < VERSION_TLS13 {
                    c.send_alert(ALERT_ILLEGAL_PARAMETER)
                    return errors::new("tls: client certificate uses ML-DSA, which requires TLS 1.3")
                }
            }
            _ => {
                c.send_alert(ALERT_UNSUPPORTED_CERTIFICATE)
                return fmt::errorf("tls: client certificate contains an unsupported public key of type %T", certs[0].public_key)
            }
        }
    }
    if c.config.verify_peer_certificate != nil {
        {
            let err = c.config.verify_peer_certificate(certificates, c.verified_chains)
            if err != nil {
                c.send_alert(ALERT_BAD_CERTIFICATE)
                return err
            }
        }
    }
    return nil
}

function client_hello_info(ctx: context::Context, c: &Conn, client_hello: &ClientHelloMsg) -> &ClientHelloInfo {
    let mutable supported_versions = client_hello.supported_versions
    if client_hello.supported_versions.length() == 0 {
        supported_versions = supported_versions_from_max(client_hello.vers)
    }
    let mutable conn = c.conn
    if c.quic != nil {
        conn = c.quic.client_hello_info_conn
    }
    return &ClientHelloInfo {
        cipher_suites: client_hello.cipher_suites,
        server_name: client_hello.server_name,
        supported_curves: client_hello.supported_curves,
        supported_points: client_hello.supported_points,
        signature_schemes: client_hello.supported_signature_algorithms,
        supported_protos: client_hello.alpn_protocols,
        supported_versions: supported_versions,
        extensions: client_hello.extensions,
        conn: conn,
        hello_retry_request: c.did_hrr,
        config: c.config,
        is_quic: c.quic != nil,
        ctx: ctx,
    }
}
