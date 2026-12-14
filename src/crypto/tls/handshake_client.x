// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/handshake_client.go
module tls

import bytes
import context
import crypto
import crypto.ecdsa
import crypto.ed25519
import crypto.hpke
import crypto.internal.fips140.tls13
import crypto.mldsa
import crypto.rsa
import crypto.subtle
import crypto.tls.internal.fips140tls
import crypto.x509
import errors
import fmt
import hash
import internal.godebug
import io
import net
import slices
import strconv
import strings
import time

struct ClientHandshakeState {
    c: &Conn,
    ctx: context::Context,
    server_hello: &ServerHelloMsg,
    hello: &ClientHelloMsg,
    suite: &CipherSuite_inner,
    finished_hash: FinishedHash,
    master_secret: [byte],
    session: &SessionState,
    ticket: [byte],
}

function (mutable c: &Conn).make_client_hello() -> (&ClientHelloMsg, {CurveID: &KeySharePrivateKeys}, &EchClientContext, Error) {
    let mutable config = c.config
    if config.server_name.length() == 0 and not config.insecure_skip_verify {
        return (nil, nil, nil, errors::new("tls: either ServerName or InsecureSkipVerify must be specified in the tls.Config"))
    }
    let mutable next_protos_length = 0
    for proto in config.next_protos {
        {
            let l = proto.length()
            if l == 0 or l > 255 {
                return (nil, nil, nil, errors::new("tls: invalid NextProtos value"))
            } else {
                next_protos_length += 1 + l
            }
        }
    }
    if next_protos_length > 0xffff {
        return (nil, nil, nil, errors::new("tls: NextProtos values too large"))
    }
    let supported_versions = config.supported_versions(ROLE_CLIENT, c.quic != nil)
    if supported_versions.length() == 0 {
        const MSG = "tls: no supported versions satisfy MinVersion and MaxVersion"
        when {
            kex_policy == "pq" => {
                return (nil, nil, nil, &PolicyError { setting: "tlskex", value: kex_policy, msg: MSG, tls13: true })
            }
            auth_policy == "pq" => {
                return (nil, nil, nil, &PolicyError { setting: "tlsauth", value: auth_policy, msg: MSG, tls13: true })
            }
        }
        return (nil, nil, nil, errors::new(MSG))
    }
    let max_version = supported_versions[0]
    let min_version = supported_versions[supported_versions.length() - 1]
    let mutable hello = &ClientHelloMsg {
        vers: max_version,
        compression_methods: [COMPRESSION_NONE],
        random: ([byte])::with_length(32),
        extended_master_secret: true,
        ocsp_stapling: true,
        scts: true,
        server_name: hostname_in_sni(config.server_name),
        supported_curves: config.curve_preferences_inner(max_version),
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        secure_renegotiation_supported: true,
        alpn_protocols: config.next_protos,
        supported_versions: supported_versions,
    }
    if hello.vers > VERSION_TLS12 {
        hello.vers = VERSION_TLS12
    }
    if c.handshakes > 0 {
        hello.secure_renegotiation = c.client_finished[..]
    }
    hello.cipher_suites = config.cipher_suites_inner(has_aesgcm_hardware_support)
    if max_version < VERSION_TLS12 {
        hello.cipher_suites = slices::delete_func(hello.cipher_suites, function(id: uint16) -> boolean {
            return cipher_suite_by_id(id).flags & SUITE_TLS12 != 0
        })
    }
    let (_, mutable err) = io::read_full(config.rand_inner(), hello.random)
    if err != nil {
        return (nil, nil, nil, errors::new("tls: short read from Rand: " + err.error()))
    }
    if c.quic == nil {
        hello.session_id = ([byte])::with_length(32)
        {
            let (_, err) = io::read_full(config.rand_inner(), hello.session_id)
            if err != nil {
                return (nil, nil, nil, errors::new("tls: short read from Rand: " + err.error()))
            }
        }
    }
    if max_version >= VERSION_TLS12 {
        hello.supported_signature_algorithms = supported_signature_algorithms(min_version, max_version)
        hello.supported_signature_algorithms_cert = supported_signature_algorithms_cert(min_version, max_version)
    }
    let mutable key_share_keys: {CurveID: &KeySharePrivateKeys} = nil
    if max_version >= VERSION_TLS13 {
        if min_version >= VERSION_TLS13 {
            hello.cipher_suites = nil
        }
        if fips140tls::required() {
            hello.cipher_suites = hello.cipher_suites.extend(allowed_cipher_suites_tls13_fips)
        } else if has_aesgcm_hardware_support {
            hello.cipher_suites = hello.cipher_suites.extend(default_cipher_suites_tls13)
        } else {
            hello.cipher_suites = hello.cipher_suites.extend(default_cipher_suites_tls13_no_aes)
        }
        (key_share_keys, hello.key_shares, err) = config.client_key_shares(hello.supported_curves)
        if err != nil {
            return (nil, nil, nil, err)
        }
    }
    if c.quic != nil {
        let (mutable p, err) = c.quic_get_transport_parameters()
        if err != nil {
            return (nil, nil, nil, err)
        }
        if p == nil {
            p = []
        }
        hello.quic_transport_parameters = p
    }
    let mutable ech: &EchClientContext = nil
    if c.config.encrypted_client_hello_config_list != nil {
        if c.config.min_version != 0 and c.config.min_version < VERSION_TLS13 {
            return (nil, nil, nil, errors::new("tls: MinVersion must be >= VersionTLS13 if EncryptedClientHelloConfigList is populated"))
        }
        if c.config.max_version != 0 and c.config.max_version <= VERSION_TLS12 {
            return (nil, nil, nil, errors::new("tls: MaxVersion must be >= VersionTLS13 if EncryptedClientHelloConfigList is populated"))
        }
        let (ech_configs, mutable err) = parse_ech_config_list(c.config.encrypted_client_hello_config_list)
        if err != nil {
            return (nil, nil, nil, err)
        }
        let (ech_config, ech_pk, kdf, aead) = pick_ech_config(ech_configs)
        if ech_config == nil {
            return (nil, nil, nil, errors::new("tls: EncryptedClientHelloConfigList contains no valid configs"))
        }
        ech = &EchClientContext { config: ech_config, kdf_id: kdf.id(), aead_id: aead.id() }
        hello.encrypted_client_hello = [1]
        hello.supported_points = nil
        hello.ticket_supported = false
        hello.secure_renegotiation_supported = false
        hello.extended_master_secret = false
        let info = ("tls ech\x00" as [byte]).extend(ech.config.raw)
        (ech.encapsulated_key, ech.hpke_context, err) = hpke::new_sender(ech_pk, kdf, aead, info)
        if err != nil {
            return (nil, nil, nil, err)
        }
    }
    return (hello, key_share_keys, ech, nil)
}

function (mutable c: &Config).client_key_shares(curves: [CurveID]) -> ({CurveID: &KeySharePrivateKeys}, [KeyShare], Error) {
    if curves.length() == 0 {
        return (nil, nil, errors::new("tls: no supported key exchange methods (CurveIDs)"))
    }
    let mutable groups = curves[..<1]
    let p384_fallback = c.curve_preferences.length() == 0 and curves[0] == X25519_MLKEM768 and slices::contains(curves, CURVE_P384) and tlsdemote256ecc.value() != "0"
    if p384_fallback {
        groups = [X25519_MLKEM768, CURVE_P384]
    }
    let mutable keys = ({CurveID: &KeySharePrivateKeys})::new()
    let mutable shares: [KeyShare] = nil
    for group in groups {
        let (ke, mutable err) = key_exchange_for_curve_id(group)
        if err != nil {
            return (nil, nil, errors::new("tls: internal error: supportsCurve accepted unimplemented curve"))
        }
        let mutable priv: &KeySharePrivateKeys = nil
        let mutable group_shares: [KeyShare] = nil
        (priv, group_shares, err) = ke.key_shares(c.rand_inner())
        if err != nil {
            return (nil, nil, err)
        }
        if group_shares.length() == 2 and (p384_fallback or not slices::contains(curves, group_shares[1].group)) {
            group_shares = group_shares[..<1]
        }
        for share in group_shares {
            keys[share.group] = priv
        }
        shares = shares.extend(group_shares)
    }
    return (keys, shares, nil)
}

struct EchClientContext {
    config: &EchConfig,
    hpke_context: &hpke::Sender,
    encapsulated_key: [byte],
    inner_hello: &ClientHelloMsg,
    inner_transcript: hash::Hash,
    kdf_id: uint16,
    aead_id: uint16,
    ech_rejected: boolean,
    retry_configs: [byte],
}

function (mutable c: &Conn).client_handshake(ctx: context::Context) -> Error {
    let mutable err: Error = nil
    if c.config == nil {
        c.config = default_config()
    }
    c.did_resume = false
    c.curve_id = 0
    let mutable hello: &ClientHelloMsg = nil
    let mutable key_share_keys: {CurveID: &KeySharePrivateKeys} = nil
    let mutable ech: &EchClientContext = nil
    (hello, key_share_keys, ech, err) = c.make_client_hello()
    if err != nil {
        return err
    }
    let mutable session: &SessionState = nil
    let mutable early_secret: &tls13::EarlySecret = nil
    let mutable binder_key: [byte] = nil
    (session, early_secret, binder_key, err) = c.load_session(hello)
    if err != nil {
        return err
    }
    if session != nil {
        defer function() {
            if err != nil {
                {
                    let cache_key = c.client_session_cache_key()
                    if cache_key != "" {
                        c.config.client_session_cache.put(cache_key, nil)
                    }
                }
            }
        }()
    }
    if ech != nil {
        ech.inner_hello = hello.clone()
        hello.server_name = ech.config.public_name as string
        hello.random = ([byte])::with_length(32)
        (_, err) = io::read_full(c.config.rand_inner(), hello.random)
        if err != nil {
            return errors::new("tls: short read from Rand: " + err.error())
        }
        {
            let err = compute_and_update_outer_ech_extension(hello, ech.inner_hello, ech, true)
            if err != nil {
                return err
            }
        }
    }
    c.server_name = hello.server_name
    {
        let (_, err) = c.write_handshake_record(hello, nil)
        if err != nil {
            return err
        }
    }
    if hello.early_data {
        let suite = cipher_suite_tls13_by_id(session.cipher_suite)
        let transcript = suite.hash.new()
        let mutable transcript_hello = hello
        if ech != nil {
            transcript_hello = ech.inner_hello
        }
        {
            let err = transcript_msg(transcript_hello, transcript)
            if err != nil {
                return err
            }
        }
        let early_traffic_secret = early_secret.client_early_traffic_secret(transcript)
        c.quic_set_write_secret(QUIC_ENCRYPTION_LEVEL_EARLY, suite.id, early_traffic_secret)
    }
    let mutable msg: any = nil
    (msg, err) = c.read_handshake(nil)
    if err != nil {
        return err
    }
    let (server_hello, ok) = try_as<&ServerHelloMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(server_hello, msg)
    }
    {
        let err = c.pick_tls_version(server_hello)
        if err != nil {
            return err
        }
    }
    let max_vers = c.config.max_supported_version(ROLE_CLIENT, c.quic != nil)
    let tls12_downgrade = server_hello.random[24..] as string == DOWNGRADE_CANARY_TLS12
    let tls11_downgrade = server_hello.random[24..] as string == DOWNGRADE_CANARY_TLS11
    if (max_vers == VERSION_TLS13 and c.vers <= VERSION_TLS12 and (tls12_downgrade or tls11_downgrade)) or (max_vers == VERSION_TLS12 and c.vers <= VERSION_TLS11 and tls11_downgrade) {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: downgrade attempt detected, possibly due to a MitM attack or a broken middlebox")
    }
    if c.vers == VERSION_TLS13 {
        let mutable hs = &ClientHandshakeStateTLS13 {
            c: c,
            ctx: ctx,
            server_hello: server_hello,
            hello: hello,
            key_share_keys: key_share_keys,
            session: session,
            early_secret: early_secret,
            binder_key: binder_key,
            ech_context: ech,
        }
        return hs.handshake()
    }
    let mutable hs = &ClientHandshakeState { c: c, ctx: ctx, server_hello: server_hello, hello: hello, session: session }
    return hs.handshake()
}

// fips140ems is a GODEBUG variable that can be set to 0 to disable the
// enforcement of Extended Master Secret in FIPS 140-3 mode.
let mutable fips140ems = godebug::new("fips140ems")

function (mutable c: &Conn).load_session(mutable hello: &ClientHelloMsg) -> (&SessionState, &tls13::EarlySecret, [byte], Error) {
    let mutable session: &SessionState = nil
    let mutable early_secret: &tls13::EarlySecret = nil
    let mutable binder_key: [byte] = nil
    let err: Error = nil
    if c.config.session_tickets_disabled or c.config.client_session_cache == nil {
        return (nil, nil, nil, nil)
    }
    let ech_inner = bytes::equal(hello.encrypted_client_hello, [1])
    hello.ticket_supported = true and not ech_inner
    if hello.supported_versions[0] == VERSION_TLS13 {
        hello.psk_modes = [PSK_MODE_DHE]
    }
    if c.handshakes != 0 {
        return (nil, nil, nil, nil)
    }
    let cache_key = c.client_session_cache_key()
    if cache_key == "" {
        return (nil, nil, nil, nil)
    }
    let (cs, ok) = c.config.client_session_cache.get(cache_key)
    if not ok or cs == nil {
        return (nil, nil, nil, nil)
    }
    session = auth_policy_session(cs.session)
    if session == nil {
        return (nil, nil, nil, nil)
    }
    let mutable vers_ok = false
    for v in hello.supported_versions {
        if v == session.version {
            vers_ok = true
            break
        }
    }
    if not vers_ok {
        return (nil, nil, nil, nil)
    }
    if c.config.time_inner().after(session.peer_certificates[0].not_after) {
        c.config.client_session_cache.put(cache_key, nil)
        return (nil, nil, nil, nil)
    }
    if not c.config.insecure_skip_verify {
        if session.verified_chains.length() == 0 {
            return (nil, nil, nil, nil)
        }
        {
            let err = session.peer_certificates[0].verify_hostname(c.config.server_name)
            if err != nil {
                return (nil, nil, nil, nil)
            }
        }
        let opts = x509::VerifyOptions { current_time: c.config.time_inner(), roots: c.config.root_c_as, key_usages: [x509::EXT_KEY_USAGE_SERVER_AUTH] }
        if not any_valid_verified_chain(session.verified_chains, opts) {
            c.config.client_session_cache.put(cache_key, nil)
            return (nil, nil, nil, nil)
        }
    }
    if not kex_policy_allows_session(session.version, session.curve_id) {
        return (nil, nil, nil, nil)
    }
    if session.version != VERSION_TLS13 {
        if mutual_cipher_suite(hello.cipher_suites, session.cipher_suite) == nil {
            return (nil, nil, nil, nil)
        }
        if not session.ext_master_secret and fips140tls::required() {
            if fips140ems.value() != "0" {
                return (nil, nil, nil, nil)
            }
            fips140ems.inc_non_default()
        }
        hello.session_ticket = session.ticket
        return (session, early_secret, binder_key, err)
    }
    if c.config.time_inner().after(time::unix(session.use_by as int64, 0)) {
        c.config.client_session_cache.put(cache_key, nil)
        return (nil, nil, nil, nil)
    }
    let cipher_suite = cipher_suite_tls13_by_id(session.cipher_suite)
    if cipher_suite == nil {
        return (nil, nil, nil, nil)
    }
    let mutable cipher_suite_ok = false
    for offered_id in hello.cipher_suites {
        let offered_suite = cipher_suite_tls13_by_id(offered_id)
        if offered_suite != nil and offered_suite.hash == cipher_suite.hash {
            cipher_suite_ok = true
            break
        }
    }
    if not cipher_suite_ok {
        return (nil, nil, nil, nil)
    }
    if c.quic != nil {
        if c.quic.enable_session_events {
            c.quic_resume_session(session)
        }
        if session.early_data and mutual_cipher_suite_tls13(hello.cipher_suites, session.cipher_suite) != nil {
            for alpn in hello.alpn_protocols {
                if alpn == session.alpn_protocol {
                    hello.early_data = true
                    break
                }
            }
        }
    }
    let ticket_age = c.config.time_inner().sub(time::unix(session.created_at as int64, 0))
    let identity = PskIdentity { label: session.ticket, obfuscated_ticket_age: ((ticket_age / time::MILLISECOND) as uint32) + session.age_add }
    hello.psk_identities = [identity]
    hello.psk_binders = [([byte])::with_length(cipher_suite.hash.size())]
    early_secret = tls13::new_early_secret(cipher_suite.hash.new, session.secret)
    binder_key = early_secret.resumption_binder_key()
    let transcript = cipher_suite.hash.new()
    {
        let err = compute_and_update_psk(hello, binder_key, transcript, cipher_suite.finished_hash)
        if err != nil {
            return (nil, nil, nil, err)
        }
    }
    return (session, early_secret, binder_key, err)
}

function (mutable c: &Conn).pick_tls_version(server_hello: &ServerHelloMsg) -> Error {
    let mutable peer_version = server_hello.vers
    if server_hello.supported_version != 0 {
        peer_version = server_hello.supported_version
    }
    let (vers, ok) = c.config.mutual_version(ROLE_CLIENT, c.quic != nil, [peer_version])
    if not ok {
        c.send_alert(ALERT_PROTOCOL_VERSION)
        return fmt::errorf("tls: server selected unsupported protocol version %x", peer_version)
    }
    c.vers = vers
    c.have_vers = true
    c.in.version = vers
    c.out.version = vers
    return nil
}

// Does the handshake, either a full one or resumes old session. Requires hs.c,
// hs.hello, hs.serverHello, and, optionally, hs.session to be set.
function (mutable hs: &ClientHandshakeState).handshake() -> Error {
    let mutable c = hs.c
    if hs.session == nil and hs.hello.session_id != nil and bytes::equal(hs.hello.session_id, hs.server_hello.session_id) {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server echoed TLS 1.3 compatibility session ID in TLS 1.2")
    }
    let (is_resume, err) = hs.process_server_hello()
    if err != nil {
        return err
    }
    hs.finished_hash = new_finished_hash(c.vers, hs.suite)
    if is_resume or (c.config.certificates.length() == 0 and c.config.get_client_certificate == nil) {
        hs.finished_hash.discard_handshake_buffer()
    }
    {
        let err = transcript_msg(hs.hello, &hs.finished_hash)
        if err != nil {
            return err
        }
    }
    {
        let err = transcript_msg(hs.server_hello, &hs.finished_hash)
        if err != nil {
            return err
        }
    }
    c.buffering = true
    c.did_resume = is_resume
    if is_resume {
        {
            let err = hs.establish_keys()
            if err != nil {
                return err
            }
        }
        {
            let err = hs.read_session_ticket()
            if err != nil {
                return err
            }
        }
        {
            let err = hs.read_finished(c.server_finished[..])
            if err != nil {
                return err
            }
        }
        c.client_finished_is_first = false
        if c.config.verify_connection != nil {
            {
                let err = c.config.verify_connection(c.connection_state_locked())
                if err != nil {
                    c.send_alert(ALERT_BAD_CERTIFICATE)
                    return err
                }
            }
        }
        {
            let err = hs.send_finished(c.client_finished[..])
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
    } else {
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
            let err = hs.send_finished(c.client_finished[..])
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
        c.client_finished_is_first = true
        {
            let err = hs.read_session_ticket()
            if err != nil {
                return err
            }
        }
        {
            let err = hs.read_finished(c.server_finished[..])
            if err != nil {
                return err
            }
        }
    }
    {
        let err = hs.save_session_ticket()
        if err != nil {
            return err
        }
    }
    c.ekm = ekm_from_master_secret(c.vers, hs.suite, hs.master_secret, hs.hello.random, hs.server_hello.random)
    c.is_handshake_complete.store(true)
    return nil
}

function (mutable hs: &ClientHandshakeState).pick_cipher_suite() -> Error {
    {
        hs.suite = mutual_cipher_suite(hs.hello.cipher_suites, hs.server_hello.cipher_suite)
        if hs.suite == nil {
            hs.c.send_alert(ALERT_HANDSHAKE_FAILURE)
            return errors::new("tls: server chose an unconfigured cipher suite")
        }
    }
    hs.c.cipher_suite = hs.suite.id
    return nil
}

function (mutable hs: &ClientHandshakeState).do_full_handshake() -> Error {
    let mutable c = hs.c
    let (mutable msg, mutable err) = c.read_handshake(&hs.finished_hash)
    if err != nil {
        return err
    }
    let (mutable cert_msg, mutable ok) = try_as<&CertificateMsg>(msg)
    if not ok or cert_msg.certificates.length() == 0 {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(cert_msg, msg)
    }
    (msg, err) = c.read_handshake(&hs.finished_hash)
    if err != nil {
        return err
    }
    let mutable cs: &CertificateStatusMsg = nil
    (cs, ok) = try_as<&CertificateStatusMsg>(msg)
    if ok {
        if not hs.server_hello.ocsp_stapling {
            c.send_alert(ALERT_UNEXPECTED_MESSAGE)
            return errors::new("tls: received unexpected CertificateStatus message")
        }
        c.ocsp_response_field = cs.response
        (msg, err) = c.read_handshake(&hs.finished_hash)
        if err != nil {
            return err
        }
    }
    if c.handshakes == 0 {
        {
            let err = c.verify_server_certificate(cert_msg.certificates)
            if err != nil {
                return err
            }
        }
    } else {
        if not bytes::equal(c.peer_certificates[0].raw, cert_msg.certificates[0]) {
            c.send_alert(ALERT_BAD_CERTIFICATE)
            return errors::new("tls: server's identity changed during renegotiation")
        }
    }
    let key_agreement = hs.suite.ka(c.vers)
    let mutable skx: &ServerKeyExchangeMsg = nil
    (skx, ok) = try_as<&ServerKeyExchangeMsg>(msg)
    if ok {
        err = key_agreement.process_server_key_exchange(c.config, hs.hello, hs.server_hello, c.peer_certificates[0], skx)
        if err != nil {
            c.send_alert(ALERT_ILLEGAL_PARAMETER)
            return err
        }
        {
            let (key_agreement, ok) = try_as<&EcdheKeyAgreement>(key_agreement)
            if ok {
                c.curve_id = key_agreement.curve_id
                c.peer_sig_alg = key_agreement.signature_algorithm
            }
        }
        (msg, err) = c.read_handshake(&hs.finished_hash)
        if err != nil {
            return err
        }
    }
    let mutable chain_to_send: &Certificate = nil
    let mutable cert_requested: boolean = false
    let mutable cert_req: &CertificateRequestMsg = nil
    (cert_req, ok) = try_as<&CertificateRequestMsg>(msg)
    if ok {
        cert_requested = true
        let cri = certificate_request_info_from_msg(hs.ctx, c.vers, cert_req)
        {
            (chain_to_send, err) = c.get_client_certificate(cri)
            if err != nil {
                c.send_alert(ALERT_INTERNAL_ERROR)
                return err
            }
        }
        (msg, err) = c.read_handshake(&hs.finished_hash)
        if err != nil {
            return err
        }
    }
    if chain_to_send != nil {
        hs.c.local_certificate = chain_to_send.certificate
    }
    let mutable shd: &ServerHelloDoneMsg = nil
    (shd, ok) = try_as<&ServerHelloDoneMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(shd, msg)
    }
    if cert_requested {
        cert_msg = &CertificateMsg {}
        cert_msg.certificates = chain_to_send.certificate
        {
            let (_, err) = hs.c.write_handshake_record(cert_msg, &hs.finished_hash)
            if err != nil {
                return err
            }
        }
    }
    let mutable pre_master_secret: [byte] = nil
    let mutable ckx: &ClientKeyExchangeMsg = nil
    (pre_master_secret, ckx, err) = key_agreement.generate_client_key_exchange(c.config, hs.hello, c.peer_certificates[0])
    if err != nil {
        c.send_alert(ALERT_INTERNAL_ERROR)
        return err
    }
    if ckx != nil {
        {
            let (_, err) = hs.c.write_handshake_record(ckx, &hs.finished_hash)
            if err != nil {
                return err
            }
        }
    }
    if hs.server_hello.extended_master_secret {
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
        hs.master_secret = master_from_pre_master_secret(c.vers, hs.suite, pre_master_secret, hs.hello.random, hs.server_hello.random)
    }
    {
        let err = c.config.write_key_log(KEY_LOG_LABEL_TLS12, hs.hello.random, hs.master_secret)
        if err != nil {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return errors::new("tls: failed to write to key log: " + err.error())
        }
    }
    if chain_to_send != nil and chain_to_send.certificate.length() > 0 {
        let mutable cert_verify = &CertificateVerifyMsg {}
        let (key, ok) = try_as<crypto::Signer>(chain_to_send.private_key)
        if not ok {
            c.send_alert(ALERT_INTERNAL_ERROR)
            return fmt::errorf("tls: client certificate private key of type %T does not implement crypto.Signer", chain_to_send.private_key)
        }
        if c.vers >= VERSION_TLS12 {
            let (signature_algorithm, mutable err) = select_signature_scheme(c.vers, chain_to_send, cert_req.supported_signature_algorithms)
            if err != nil {
                c.send_alert(ALERT_HANDSHAKE_FAILURE)
                return err
            }
            let mutable sig_type: byte = 0
            let mutable sig_hash: crypto::Hash = 0
            (sig_type, sig_hash, err) = type_and_hash_from_signature_scheme(signature_algorithm)
            if err != nil {
                return c.send_alert(ALERT_INTERNAL_ERROR)
            }
            cert_verify.has_signature_algorithm = true
            cert_verify.signature_algorithm = signature_algorithm
            if sig_hash == crypto::SHA1 {
                tlssha1.value()
                tlssha1.inc_non_default()
            }
            if hs.finished_hash.buffer == nil {
                c.send_alert(ALERT_INTERNAL_ERROR)
                return errors::new("tls: internal error: did not keep handshake transcript for TLS 1.2")
            }
            let mutable sign_opts = sig_hash as crypto::SignerOpts
            if sig_type == SIGNATURE_RSAPSS {
                sign_opts = &rsa::PSSOptions { salt_length: rsa::PSS_SALT_LENGTH_EQUALS_HASH, hash: sig_hash }
            }
            (cert_verify.signature, err) = crypto::sign_message(key, c.config.rand_inner(), hs.finished_hash.buffer, sign_opts)
            if err != nil {
                c.send_alert(ALERT_INTERNAL_ERROR)
                return err
            }
        } else {
            if not auth_policy_allows_public_key(key.public()) {
                c.send_alert(ALERT_HANDSHAKE_FAILURE)
                return &PolicyError { setting: "tlsauth", value: auth_policy, msg: "tls: certificate" }
            }
            let (sig_type, sig_hash, mutable err) = legacy_type_and_hash_from_public_key(key.public())
            if err != nil {
                c.send_alert(ALERT_ILLEGAL_PARAMETER)
                return err
            }
            let signed = hs.finished_hash.hash_for_client_certificate(sig_type)
            (cert_verify.signature, err) = key.sign(c.config.rand_inner(), signed, sig_hash)
            if err != nil {
                c.send_alert(ALERT_INTERNAL_ERROR)
                return err
            }
        }
        {
            let (_, err) = hs.c.write_handshake_record(cert_verify, &hs.finished_hash)
            if err != nil {
                return err
            }
        }
    }
    hs.finished_hash.discard_handshake_buffer()
    return nil
}

function (hs: &ClientHandshakeState).establish_keys() -> Error {
    let mutable c = hs.c
    let (client_mac, server_mac, client_key, server_key, client_iv, server_iv) = keys_from_master_secret(c.vers, hs.suite, hs.master_secret, hs.hello.random, hs.server_hello.random, hs.suite.mac_len, hs.suite.key_len, hs.suite.iv_len)
    let mutable client_cipher: any = nil
    let mutable server_cipher: any = nil
    let mutable client_hash: hash::Hash = nil
    let mutable server_hash: hash::Hash = nil
    if hs.suite.cipher != nil {
        client_cipher = hs.suite.cipher(client_key, client_iv, false)
        client_hash = hs.suite.mac(client_mac)
        server_cipher = hs.suite.cipher(server_key, server_iv, true)
        server_hash = hs.suite.mac(server_mac)
    } else {
        client_cipher = hs.suite.aead(client_key, client_iv)
        server_cipher = hs.suite.aead(server_key, server_iv)
    }
    c.in.prepare_cipher_spec(c.vers, server_cipher, server_hash)
    c.out.prepare_cipher_spec(c.vers, client_cipher, client_hash)
    return nil
}

function (hs: &ClientHandshakeState).server_resumed_session() -> boolean {
    return hs.session != nil and hs.hello.session_id != nil and bytes::equal(hs.server_hello.session_id, hs.hello.session_id)
}

function (mutable hs: &ClientHandshakeState).process_server_hello() -> (boolean, Error) {
    let mutable c = hs.c
    {
        let err = hs.pick_cipher_suite()
        if err != nil {
            return (false, err)
        }
    }
    if hs.server_hello.compression_method != COMPRESSION_NONE {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return (false, errors::new("tls: server selected unsupported compression format"))
    }
    let mutable supports_point_format = false
    let mutable offered_non_compressed_format = false
    for format in hs.server_hello.supported_points {
        if format == POINT_FORMAT_UNCOMPRESSED {
            supports_point_format = true
        } else {
            offered_non_compressed_format = true
        }
    }
    if not supports_point_format and offered_non_compressed_format {
        return (false, errors::new("tls: server offered only incompatible point formats"))
    }
    if c.handshakes == 0 and hs.server_hello.secure_renegotiation_supported {
        c.secure_renegotiation = true
        if hs.server_hello.secure_renegotiation.length() != 0 {
            c.send_alert(ALERT_HANDSHAKE_FAILURE)
            return (false, errors::new("tls: initial handshake had non-empty renegotiation extension"))
        }
    }
    if c.handshakes > 0 and c.secure_renegotiation {
        let expected_secure_renegotiation: [byte; 24] = ([byte; 24])::zero()
        expected_secure_renegotiation[..].copy_from(c.client_finished[..])
        expected_secure_renegotiation[12..].copy_from(c.server_finished[..])
        if not bytes::equal(hs.server_hello.secure_renegotiation, expected_secure_renegotiation[..]) {
            c.send_alert(ALERT_HANDSHAKE_FAILURE)
            return (false, errors::new("tls: incorrect renegotiation extension contents"))
        }
    }
    {
        let err = check_alpn(hs.hello.alpn_protocols, hs.server_hello.alpn_protocol, false)
        if err != nil {
            c.send_alert(ALERT_UNSUPPORTED_EXTENSION)
            return (false, err)
        }
    }
    c.client_protocol = hs.server_hello.alpn_protocol
    c.scts = hs.server_hello.scts
    if not hs.server_resumed_session() {
        return (false, nil)
    }
    if hs.session.version != c.vers {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return (false, errors::new("tls: server resumed a session with a different version"))
    }
    if hs.session.cipher_suite != hs.suite.id {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return (false, errors::new("tls: server resumed a session with a different cipher suite"))
    }
    if hs.session.ext_master_secret != hs.server_hello.extended_master_secret {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return (false, errors::new("tls: server resumed a session with a different EMS extension"))
    }
    hs.master_secret = hs.session.secret
    c.ext_master_secret = hs.session.ext_master_secret
    c.peer_certificates = hs.session.peer_certificates
    c.verified_chains = hs.session.verified_chains
    c.ocsp_response_field = hs.session.ocsp_response
    if c.scts.length() == 0 and hs.session.scts.length() != 0 {
        c.scts = hs.session.scts
    }
    c.curve_id = hs.session.curve_id
    return (true, nil)
}

// check_alpn ensure that the server's choice of ALPN protocol is compatible with
// the protocols that we advertised in the ClientHello.
function check_alpn(client_protos: [string], server_proto: string, quic: boolean) -> Error {
    if server_proto == "" {
        if quic and client_protos.length() > 0 {
            return errors::new("tls: server did not select an ALPN protocol")
        }
        return nil
    }
    if client_protos.length() == 0 {
        return errors::new("tls: server advertised unrequested ALPN extension")
    }
    for proto in client_protos {
        if proto == server_proto {
            return nil
        }
    }
    return errors::new("tls: server selected unadvertised ALPN protocol")
}

function (mutable hs: &ClientHandshakeState).read_finished(out: [byte]) -> Error {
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
    let (server_finished, ok) = try_as<&FinishedMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(server_finished, msg)
    }
    let verify = hs.finished_hash.server_sum(hs.master_secret)
    if verify.length() != server_finished.verify_data.length() or subtle::constant_time_compare(verify, server_finished.verify_data) != 1 {
        c.send_alert(ALERT_HANDSHAKE_FAILURE)
        return errors::new("tls: server's Finished message was incorrect")
    }
    {
        let err = transcript_msg(server_finished, &hs.finished_hash)
        if err != nil {
            return err
        }
    }
    out.copy_from(verify)
    return nil
}

function (mutable hs: &ClientHandshakeState).read_session_ticket() -> Error {
    if not hs.server_hello.ticket_supported {
        return nil
    }
    let mutable c = hs.c
    if not hs.hello.ticket_supported {
        c.send_alert(ALERT_ILLEGAL_PARAMETER)
        return errors::new("tls: server sent unrequested session ticket")
    }
    let (msg, err) = c.read_handshake(&hs.finished_hash)
    if err != nil {
        return err
    }
    let (session_ticket_msg, ok) = try_as<&NewSessionTicketMsg>(msg)
    if not ok {
        c.send_alert(ALERT_UNEXPECTED_MESSAGE)
        return unexpected_message_error(session_ticket_msg, msg)
    }
    hs.ticket = session_ticket_msg.ticket
    return nil
}

function (hs: &ClientHandshakeState).save_session_ticket() -> Error {
    if hs.ticket == nil {
        return nil
    }
    let mutable c = hs.c
    let cache_key = c.client_session_cache_key()
    if cache_key == "" {
        return nil
    }
    let mutable session = c.session_state()
    session.secret = hs.master_secret
    session.ticket = hs.ticket
    let cs = &ClientSessionState { session: session }
    c.config.client_session_cache.put(cache_key, cs)
    return nil
}

function (mutable hs: &ClientHandshakeState).send_finished(out: [byte]) -> Error {
    let mutable c = hs.c
    {
        let err = c.write_change_cipher_record()
        if err != nil {
            return err
        }
    }
    let mutable finished = &FinishedMsg {}
    finished.verify_data = hs.finished_hash.client_sum(hs.master_secret)
    {
        let (_, err) = hs.c.write_handshake_record(finished, &hs.finished_hash)
        if err != nil {
            return err
        }
    }
    out.copy_from(finished.verify_data)
    return nil
}

// DEFAULT_MAX_RSA_KEY_SIZE is the maximum RSA key size in bits that we are willing
// to verify the signatures of during a TLS handshake.
const DEFAULT_MAX_RSA_KEY_SIZE = 8192

let mutable tlsmaxrsasize = godebug::new("tlsmaxrsasize")

function check_key_size(n: integer) -> (integer, boolean) {
    {
        let v = tlsmaxrsasize.value()
        if v != "" {
            {
                let (max, err) = strconv::atoi(v)
                if err == nil {
                    if (n <= max) != (n <= DEFAULT_MAX_RSA_KEY_SIZE) {
                        tlsmaxrsasize.inc_non_default()
                    }
                    return (max, n <= max)
                }
            }
        }
    }
    return (DEFAULT_MAX_RSA_KEY_SIZE, n <= DEFAULT_MAX_RSA_KEY_SIZE)
}

// Conn.verify_server_certificate parses and verifies the provided chain, setting
// c.verifiedChains and c.peerCertificates or sending the appropriate alert.
function (mutable c: &Conn).verify_server_certificate(certificates: [[byte]]) -> Error {
    let mutable certs = ([&x509::Certificate])::with_length(certificates.length())
    for (i, asn1_data) in certificates {
        let (cert, err) = global_cert_cache.new_cert(asn1_data)
        if err != nil {
            c.send_alert(ALERT_DECODE_ERROR)
            return errors::new("tls: failed to parse certificate from server: " + err.error())
        }
        if cert.public_key_algorithm == x509::RSA {
            let n = (assert_as<&rsa::PublicKey>(cert.public_key)).n.bit_len()
            {
                let (max, ok) = check_key_size(n)
                if not ok {
                    c.send_alert(ALERT_BAD_CERTIFICATE)
                    return fmt::errorf("tls: server sent certificate containing RSA key larger than %d bits", max)
                }
            }
        }
        certs[i] = cert
    }
    let ech_rejected = c.config.encrypted_client_hello_config_list != nil and not c.ech_accepted
    if ech_rejected {
        if c.config.encrypted_client_hello_rejection_verify != nil {
            {
                let err = c.config.encrypted_client_hello_rejection_verify(c.connection_state_locked())
                if err != nil {
                    c.send_alert(ALERT_BAD_CERTIFICATE)
                    return err
                }
            }
        } else {
            let mutable opts = x509::VerifyOptions {
                roots: c.config.root_c_as,
                current_time: c.config.time_inner(),
                dns_name: c.server_name,
                intermediates: x509::new_cert_pool(),
            }
            for cert in certs[1..] {
                opts.intermediates.add_cert(cert)
            }
            let (chains, mutable err) = certs[0].verify(opts)
            if err != nil {
                c.send_alert(ALERT_BAD_CERTIFICATE)
                return &CertificateVerificationError { unverified_certificates: certs, err: err }
            }
            (c.verified_chains, err) = allowed_chains(chains)
            if err != nil {
                c.send_alert(ALERT_BAD_CERTIFICATE)
                return &CertificateVerificationError { unverified_certificates: certs, err: err }
            }
        }
    } else if not c.config.insecure_skip_verify {
        let mutable opts = x509::VerifyOptions {
            roots: c.config.root_c_as,
            current_time: c.config.time_inner(),
            dns_name: c.config.server_name,
            intermediates: x509::new_cert_pool(),
        }
        for cert in certs[1..] {
            opts.intermediates.add_cert(cert)
        }
        let (chains, mutable err) = certs[0].verify(opts)
        if err != nil {
            c.send_alert(ALERT_BAD_CERTIFICATE)
            return &CertificateVerificationError { unverified_certificates: certs, err: err }
        }
        (c.verified_chains, err) = allowed_chains(chains)
        if err != nil {
            c.send_alert(ALERT_BAD_CERTIFICATE)
            return &CertificateVerificationError { unverified_certificates: certs, err: err }
        }
    }
    if not auth_policy_allows_public_key(certs[0].public_key) {
        c.send_alert(ALERT_BAD_CERTIFICATE)
        let err = &PolicyError { setting: "tlsauth", value: auth_policy, msg: "server's certificate" }
        return &CertificateVerificationError { unverified_certificates: certs, err: err }
    }
    when certs[0].public_key is {
        &rsa::PublicKey | &ecdsa::PublicKey | ed25519::PublicKey => {
        }
        &mldsa::PublicKey => {
            if c.vers < VERSION_TLS13 {
                c.send_alert(ALERT_ILLEGAL_PARAMETER)
                return errors::new("tls: server's certificate uses ML-DSA, which requires TLS 1.3")
            }
        }
        _ => {
            c.send_alert(ALERT_UNSUPPORTED_CERTIFICATE)
            return fmt::errorf("tls: server's certificate contains an unsupported type of public key: %T", certs[0].public_key)
        }
    }
    c.peer_certificates = certs
    if c.config.verify_peer_certificate != nil and not ech_rejected {
        {
            let err = c.config.verify_peer_certificate(certificates, c.verified_chains)
            if err != nil {
                c.send_alert(ALERT_BAD_CERTIFICATE)
                return err
            }
        }
    }
    if c.config.verify_connection != nil and not ech_rejected {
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

// certificate_request_info_from_msg generates a CertificateRequestInfo from a TLS
// <= 1.2 CertificateRequest, making an effort to fill in missing information.
function certificate_request_info_from_msg(ctx: context::Context, vers: uint16, cert_req: &CertificateRequestMsg) -> &CertificateRequestInfo {
    let mutable cri = &CertificateRequestInfo { acceptable_c_as: cert_req.certificate_authorities, version: vers, ctx: ctx }
    let mutable rsa_avail: boolean = false
    let mutable ec_avail: boolean = false
    for cert_type in cert_req.certificate_types {
        when cert_type is {
            CERT_TYPE_RSA_SIGN => {
                rsa_avail = true
            }
            CERT_TYPE_ECDSA_SIGN => {
                ec_avail = true
            }
        }
    }
    if not cert_req.has_signature_algorithm {
        when {
            rsa_avail and ec_avail => {
                cri.signature_schemes = [
                    ECDSA_WITH_P256_AND_SHA256, ECDSA_WITH_P384_AND_SHA384, ECDSA_WITH_P521_AND_SHA512,
                    PKCS1_WITH_SHA256, PKCS1_WITH_SHA384, PKCS1_WITH_SHA512, PKCS1_WITH_SHA1
                ]
            }
            rsa_avail => {
                cri.signature_schemes = [PKCS1_WITH_SHA256, PKCS1_WITH_SHA384, PKCS1_WITH_SHA512, PKCS1_WITH_SHA1]
            }
            ec_avail => {
                cri.signature_schemes = [ECDSA_WITH_P256_AND_SHA256, ECDSA_WITH_P384_AND_SHA384, ECDSA_WITH_P521_AND_SHA512]
            }
        }
        return cri
    }
    cri.signature_schemes = ([SignatureScheme])::with_capacity(cert_req.supported_signature_algorithms.length())
    for sig_scheme in cert_req.supported_signature_algorithms {
        let (sig_type, _, err) = type_and_hash_from_signature_scheme(sig_scheme)
        if err != nil {
            continue
        }
        when sig_type is {
            SIGNATURE_ECDSA | SIGNATURE_ED25519 => {
                if ec_avail {
                    cri.signature_schemes = cri.signature_schemes.appending(sig_scheme)
                }
            }
            SIGNATURE_RSAPSS | SIGNATURE_PKCS1V15 => {
                if rsa_avail {
                    cri.signature_schemes = cri.signature_schemes.appending(sig_scheme)
                }
            }
        }
    }
    return cri
}

function (c: &Conn).get_client_certificate(mutable cri: &CertificateRequestInfo) -> (&Certificate, Error) {
    if c.config.get_client_certificate != nil {
        return c.config.get_client_certificate(cri)
    }
    for chain in c.config.certificates {
        {
            let err = cri.supports_certificate(&chain)
            if err != nil {
                continue
            }
        }
        return (&chain, nil)
    }
    return (&Certificate {}, nil)
}

// Conn.client_session_cache_key returns a key used to cache sessionTickets that could
// be used to resume previously negotiated TLS sessions with a server.
function (c: &Conn).client_session_cache_key() -> string {
    if c.config.server_name.length() > 0 {
        return c.config.server_name
    }
    if c.conn != nil {
        return c.conn.remote_addr().string()
    }
    return ""
}

// hostname_in_sni converts name into an appropriate hostname for SNI.
// Literal IP addresses and absolute FQDNs are not permitted as SNI values.
// See RFC 6066, Section 3.
function hostname_in_sni(mutable name: string) -> string {
    let mutable host = name
    if host.length() > 0 and host[0] == '[' and host[host.length() - 1] == ']' {
        host = host[1..<host.length() - 1]
    }
    {
        let i = strings::last_index(host, "%")
        if i > 0 {
            host = host[..<i]
        }
    }
    if net::parse_ip(host) != nil {
        return ""
    }
    while name.length() > 0 and name[name.length() - 1] == '.' {
        name = name[..<name.length() - 1]
    }
    return name
}

function compute_and_update_psk(mutable m: &ClientHelloMsg, binder_key: [byte], transcript: hash::Hash, finished_hash: ([byte], hash::Hash) -> [byte]) -> Error {
    let (hello_bytes, err) = m.marshal_without_binders()
    if err != nil {
        return err
    }
    transcript.write(hello_bytes)
    let psk_binders: [[byte]] = [finished_hash(binder_key, transcript)]
    return m.update_binders(psk_binders)
}
