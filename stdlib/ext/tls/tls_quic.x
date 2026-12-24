// X standard library: TLS over QUIC handshake state machine (module tls_quic)
//
// Implements a synchronous, memory-transport TLS 1.3 handshake for QUIC
// (RFC 9001) on top of tls.x and tls_session.x.  QUICConn consumes and emits
// CRYPTO stream data per encryption level through events, mirroring Go's
// crypto/tls QUICConn API.  The caller passes QUICWriteData events to the peer
// and delivers received handshake bytes to HandleData.

module tls_quic

import aes
import bytes
import chacha
import crypto
import tls
import tls_session
import network
import x25519
import x509

constant TLS_QUIC_HANDSHAKE_NEW_SESSION_TICKET = 4
constant TLS_QUIC_MAX_SESSION_TICKET_LIFETIME = 604800

record TlsQUICConfig {
    tls_config: TlsConfig,
    enable_session_events: boolean,
    client_hello_info_conn: Option<TcpStream>,
}

record TlsQUICSessionTicketOptions {
    early_data: boolean,
    extra: [[Bytes]],
}

record TlsQUICEvent {
    kind: integer,
    level: integer,
    data: Bytes,
    suite: integer,
    session_state: Option<TlsSessionState>,
    err: Option<Error>,
}

record TlsQUICEncryptedExtensions {
    alpn: string,
    transport_params: Bytes,
    has_transport_params: boolean,
}

record TlsQUICConn {
    is_client: boolean,
    config: TlsConfig,
    enable_session_events: boolean,
    client_hello_info_conn: Option<TcpStream>,
    started: boolean,
    closed: boolean,
    handshake_complete: boolean,
    awaiting_transport_params: boolean,
    awaiting_server_flight: boolean,
    transport_params: Bytes,
    has_transport_params: boolean,
    peer_transport_params: Bytes,
    peer_transport_params_received: boolean,
    events: [TlsQUICEvent],
    event_pos: integer,
    fatal_error: Option<Error>,
    error_returned: boolean,
    got_server_hello: boolean,
    got_client_hello: boolean,
    client_random: Bytes,
    scalar: Bytes,
    public_key: Bytes,
    server_scalar: Bytes,
    server_public: Bytes,
    cipher_suite: integer,
    key_length: integer,
    handshake_secret: Bytes,
    client_hs_secret: Bytes,
    server_hs_secret: Bytes,
    client_app_secret: Bytes,
    server_app_secret: Bytes,
    exporter_master_secret: Bytes,
    resumption_master_secret: Bytes,
    transcript: Bytes,
    negotiated_protocol: string,
    peer_certificates: [X509Certificate],
    certificate_ocsp: Bytes,
    certificate_scts: [[Bytes]],
    verified: boolean,
    got_ee: boolean,
    got_certificate: boolean,
    got_certificate_verify: boolean,
    got_server_finished: boolean,
    client_hello: TlsClientHello,
    server_certificate: Option<TlsCertificate>,
    server_leaf: Option<X509Certificate>,
    server_signature_scheme: integer,
    server_ticket_sent: boolean,
    initial_buffer: Bytes,
    handshake_buffer: Bytes,
    application_buffer: Bytes,
    read_level: integer,
    state: TlsConnectionState,
}

// ---------------------------------------------------------------- helpers

function tls_quic_read_u16(data: Bytes, offset: integer) -> integer {
    let hi = _runtime_bytes_get(data, offset) & 255
    let lo = _runtime_bytes_get(data, offset + 1) & 255
    return (hi << 8) | lo
}

function tls_quic_read_u24(data: Bytes, offset: integer) -> integer {
    let a = _runtime_bytes_get(data, offset) & 255
    let b = _runtime_bytes_get(data, offset + 1) & 255
    let c = _runtime_bytes_get(data, offset + 2) & 255
    return (a << 16) | (b << 8) | c
}

function tls_quic_read_u32(data: Bytes, offset: integer) -> integer {
    let a = _runtime_bytes_get(data, offset) & 255
    let b = _runtime_bytes_get(data, offset + 1) & 255
    let c = _runtime_bytes_get(data, offset + 2) & 255
    let d = _runtime_bytes_get(data, offset + 3) & 255
    return (a << 24) | (b << 16) | (c << 8) | d
}

function tls_quic_append_u16(out: Bytes, value: integer) {
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function tls_quic_append_u24(out: Bytes, value: integer) {
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function tls_quic_append_u32(out: Bytes, value: integer) {
    bytes.append(out, (value >> 24) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function tls_quic_message_type(message: Bytes) -> integer {
    return _runtime_bytes_get(message, 0) & 255
}

function tls_quic_split_message(buffer: Bytes) -> Option<(Bytes, Bytes)> {
    if bytes.length(buffer) < 4 then {
        return Option.none
    }
    let message_length = tls_quic_read_u24(buffer, 1)
    let total = 4 + message_length
    if bytes.length(buffer) < total then {
        return Option.none
    }
    let message = bytes.slice(buffer, 0, total)
    let rest = bytes.slice(buffer, total, bytes.length(buffer))
    return Option.some(value: (message, rest))
}

function tls_quic_contains(items: [string], wanted: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == wanted then { return true }
        i += 1
    }
    return false
}

function tls_quic_has_fatal(q: TlsQUICConn) -> boolean {
    when q.fatal_error is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
    return false
}

function tls_quic_set_fatal(mutable q: TlsQUICConn, e: Error) {
    when q.fatal_error is {
        Option.some(value: _) => { }
        Option.none => { q.fatal_error = Option.some(value: e) }
    }
}

function tls_quic_no_event() -> TlsQUICEvent {
    return TlsQUICEvent(kind: tls.QUIC_NO_EVENT, level: 0, data: bytes.new(), suite: 0, session_state: Option.none, err: Option.none)
}

function tls_quic_emit(mutable q: TlsQUICConn, kind: integer, level: integer, data: Bytes, suite: integer, session_state: Option<TlsSessionState>, err: Option<Error>) {
    let mutable events = q.events
    events.push(TlsQUICEvent(kind: kind, level: level, data: data, suite: suite, session_state: session_state, err: err))
    q.events = events
}

function tls_quic_emit_write(mutable q: TlsQUICConn, level: integer, data: Bytes) {
    let mutable events = q.events
    let n = events.length()
    if n > 0 and events[n - 1].kind == tls.QUIC_WRITE_DATA and events[n - 1].level == level then {
        let combined = bytes.new()
        bytes.append_bytes(combined, events[n - 1].data)
        bytes.append_bytes(combined, data)
        events[n - 1] = TlsQUICEvent(kind: tls.QUIC_WRITE_DATA, level: level, data: combined, suite: 0, session_state: Option.none, err: Option.none)
    } else {
        events.push(TlsQUICEvent(kind: tls.QUIC_WRITE_DATA, level: level, data: data, suite: 0, session_state: Option.none, err: Option.none))
    }
    q.events = events
}

// ------------------------------------------------------------- constructors

function tls_quic_new_conn(is_client: boolean, qc: TlsQUICConfig) -> TlsQUICConn {
    let config = qc.tls_config
    let empty_certs: [X509Certificate] = []
    let empty_scts: [[Bytes]] = []
    let empty_state_certs: [X509Certificate] = []
    let empty_state_scts: [[Bytes]] = []
    let initial_state = TlsConnectionState(
        version: 0,
        cipher_suite: 0,
        handshake_complete: false,
        server_name: config.server_name,
        peer_certificates: empty_state_certs,
        verified_chains: false,
        did_resume: false,
        curve_id: 0,
        negotiated_protocol: "",
        local_certificate: Option.none,
        negotiated_protocol_is_mutual: false,
        ech_accepted: false,
        hello_retry_request: false,
        ocsp_response: bytes.new(),
        signed_certificate_timestamps: empty_state_scts,
        tls_unique: bytes.new(),
        exporter_master_secret: bytes.new())
    let initial_hello = TlsClientHello(
        random: bytes.new(),
        session_id: bytes.new(),
        cipher_suites: [],
        x25519_key_share: bytes.new(),
        server_name: "",
        signature_schemes: [],
        supported_tls13: false,
        supported_protos: [],
        conn: Option.none,
        extensions: [],
        hello_retry_request: false,
        supported_curves: [],
        supported_points: [],
        supported_versions: [],
        transport_parameters: bytes.new(),
        transport_parameters_present: false)
    let empty_events: [TlsQUICEvent] = []
    return TlsQUICConn(
        is_client: is_client,
        config: config,
        enable_session_events: qc.enable_session_events,
        client_hello_info_conn: qc.client_hello_info_conn,
        started: false,
        closed: false,
        handshake_complete: false,
        awaiting_transport_params: false,
        awaiting_server_flight: false,
        transport_params: bytes.new(),
        has_transport_params: false,
        peer_transport_params: bytes.new(),
        peer_transport_params_received: false,
        events: empty_events,
        event_pos: 0,
        fatal_error: Option.none,
        error_returned: false,
        got_server_hello: false,
        got_client_hello: false,
        client_random: bytes.new(),
        scalar: bytes.new(),
        public_key: bytes.new(),
        server_scalar: bytes.new(),
        server_public: bytes.new(),
        cipher_suite: 0,
        key_length: 16,
        handshake_secret: bytes.new(),
        client_hs_secret: bytes.new(),
        server_hs_secret: bytes.new(),
        client_app_secret: bytes.new(),
        server_app_secret: bytes.new(),
        exporter_master_secret: bytes.new(),
        resumption_master_secret: bytes.new(),
        transcript: bytes.new(),
        negotiated_protocol: "",
        peer_certificates: empty_certs,
        certificate_ocsp: bytes.new(),
        certificate_scts: empty_scts,
        verified: false,
        got_ee: false,
        got_certificate: false,
        got_certificate_verify: false,
        got_server_finished: false,
        client_hello: initial_hello,
        server_certificate: Option.none,
        server_leaf: Option.none,
        server_signature_scheme: 0,
        server_ticket_sent: false,
        initial_buffer: bytes.new(),
        handshake_buffer: bytes.new(),
        application_buffer: bytes.new(),
        read_level: tls.QUIC_ENCRYPTION_LEVEL_INITIAL,
        state: initial_state)
}

function tls_quic_quic_config(tls_config: TlsConfig) -> TlsQUICConfig {
    return TlsQUICConfig(tls_config: tls_config, enable_session_events: false, client_hello_info_conn: Option.none)
}

function tls_quic_quic_client(config: TlsQUICConfig) -> TlsQUICConn {
    return tls_quic_new_conn(true, config)
}

function tls_quic_quic_server(config: TlsQUICConfig) -> TlsQUICConn {
    return tls_quic_new_conn(false, config)
}

// ------------------------------------------------------ handshake helpers

function tls_quic_client_start_flight(mutable q: TlsQUICConn) -> Result<unit, Error> {
    let message = tls.build_client_hello_quic(q.config, q.client_random, q.public_key, q.transport_params)
    q.transcript = bytes.copy(message)
    q.read_level = tls.QUIC_ENCRYPTION_LEVEL_INITIAL
    tls_quic_emit_write(q, tls.QUIC_ENCRYPTION_LEVEL_INITIAL, message)
    return Result.ok(value: ())
}

function tls_quic_parse_encrypted_extensions(body: Bytes) -> Result<TlsQUICEncryptedExtensions, Error> {
    if bytes.length(body) < 2 then {
        return Result.error(problem: tls.protocol_error("tls: truncated EncryptedExtensions"))
    }
    let total = tls_quic_read_u16(body, 0)
    if total + 2 > bytes.length(body) then {
        return Result.error(problem: tls.protocol_error("tls: truncated EncryptedExtensions"))
    }
    let end = 2 + total
    let mutable pos = 2
    let mutable alpn = ""
    let mutable params = bytes.new()
    let mutable has_params = false
    while pos + 4 <= end {
        let ext_type = tls_quic_read_u16(body, pos)
        let ext_len = tls_quic_read_u16(body, pos + 2)
        pos += 4
        if pos + ext_len > end then {
            return Result.error(problem: tls.protocol_error("tls: malformed EncryptedExtensions"))
        }
        if ext_type == 16 then {
            if ext_len < 3 then {
                return Result.error(problem: tls.protocol_error("tls: malformed ALPN extension"))
            }
            let list_len = tls_quic_read_u16(body, pos)
            if list_len + 2 != ext_len then {
                return Result.error(problem: tls.protocol_error("tls: malformed ALPN extension"))
            }
            let name_len = _runtime_bytes_get(body, pos + 2) & 255
            if name_len + 3 != ext_len then {
                return Result.error(problem: tls.protocol_error("tls: malformed ALPN extension"))
            }
            let name_bytes = bytes.slice(body, pos + 3, pos + 3 + name_len)
            when bytes.to_string(name_bytes) is {
                Result.ok(value: text) => { alpn = text }
                Result.error(problem: _) => {
                    return Result.error(problem: tls.protocol_error("tls: malformed ALPN protocol"))
                }
            }
        } else if ext_type == 57 then {
            params = bytes.slice(body, pos, pos + ext_len)
            has_params = true
        } else if ext_type == 42 then {
            return Result.error(problem: tls.protocol_error("tls: server sent an unexpected early_data extension"))
        }
        pos += ext_len
    }
    if pos != end then {
        return Result.error(problem: tls.protocol_error("tls: malformed EncryptedExtensions"))
    }
    return Result.ok(value: TlsQUICEncryptedExtensions(alpn: alpn, transport_params: params, has_transport_params: has_params))
}

function tls_quic_peer_cert_ders(certs: [X509Certificate]) -> [Bytes] {
    let mutable out: [Bytes] = []
    let mutable i = 0
    while i < certs.length() {
        out.push(certs[i].raw)
        i += 1
    }
    return out
}

function tls_quic_peer_verified_chains(certs: [X509Certificate], verified: boolean) -> [[Bytes]] {
    let mutable out: [[Bytes]] = []
    if verified and certs.length() > 0 then {
        let chain = tls_quic_peer_cert_ders(certs)
        out.push(chain)
    }
    return out
}

function tls_quic_store_session_in_cache(mutable q: TlsQUICConn, session: TlsSessionState) -> Result<unit, Error> {
    let key = q.config.server_name
    if key.length() == 0 then {
        return Result.ok(value: ())
    }
    when q.config.client_session_cache is {
        Option.some(value: cache_value) => {
            let mutable cache = cache_value
            tls_session.client_session_cache_put(cache, key, Option.some(value: TlsClientSessionState(state: session)))
            q.config.client_session_cache = Option.some(value: cache)
            return Result.ok(value: ())
        }
        Option.none => {
            return Result.error(problem: tls.error("tls: ClientSessionCache is nil"))
        }
    }
    return Result.ok(value: ())
}

// ------------------------------------------------------------- client side

function tls_quic_client_process_server_hello(mutable q: TlsQUICConn, message: Bytes) -> Result<unit, Error> {
    if tls_quic_message_type(message) != tls.HANDSHAKE_SERVER_HELLO then {
        return Result.error(problem: tls.protocol_error("tls: unexpected handshake message"))
    }
    let body = bytes.slice(message, 4, bytes.length(message))
    let parsed = tls.parse_server_hello(body)
    let mutable sh = TlsServerHello(cipher_suite: 0, key_share: bytes.new(), legacy_version: 0, negotiated_protocol: "")
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { sh = value }
    }
    q.cipher_suite = sh.cipher_suite
    if sh.cipher_suite == tls.CHACHA20_POLY1305_SHA256 then {
        q.key_length = 32
    } else {
        q.key_length = 16
    }
    bytes.append_bytes(q.transcript, message)
    let shared_result = x25519.scalarmult(q.scalar, sh.key_share)
    let mutable shared_secret = bytes.new()
    when shared_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { shared_secret = value }
    }
    let hs_secret_result = tls.handshake_secret(shared_secret)
    when hs_secret_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { q.handshake_secret = value }
    }
    let hs_keys = tls.handshake_keys(shared_secret, q.transcript)
    when hs_keys is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (client_hs, server_hs) = pair
            q.client_hs_secret = client_hs
            q.server_hs_secret = server_hs
        }
    }
    let log_chs = tls.config_log_secret(q.config, "CLIENT_HANDSHAKE_TRAFFIC_SECRET", q.client_random, q.client_hs_secret)
    when log_chs is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let log_shs = tls.config_log_secret(q.config, "SERVER_HANDSHAKE_TRAFFIC_SECRET", q.client_random, q.server_hs_secret)
    when log_shs is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    tls_quic_emit(q, tls.QUIC_SET_WRITE_SECRET, tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE, q.client_hs_secret, q.cipher_suite, Option.none, Option.none)
    tls_quic_emit(q, tls.QUIC_SET_READ_SECRET, tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE, q.server_hs_secret, q.cipher_suite, Option.none, Option.none)
    q.got_server_hello = true
    q.read_level = tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE
    return Result.ok(value: ())
}

function tls_quic_client_complete_handshake(mutable q: TlsQUICConn) -> Result<unit, Error> {
    if q.peer_certificates.length() == 0 then {
        return Result.error(problem: tls.protocol_error("tls: server sent no certificates"))
    }
    if not q.config.insecure_skip_verify then {
        if q.config.ca_certs.certs.length() == 0 then {
            return Result.error(problem: tls.protocol_error("tls: no trusted CA certificates configured"))
        }
        let mutable intermediates = x509.new_cert_pool()
        let mutable idx = 1
        while idx < q.peer_certificates.length() {
            x509.cert_pool_add_cert(intermediates, q.peer_certificates[idx])
            idx += 1
        }
        let verified_chain = x509.verify_chain(q.peer_certificates[0], q.config.ca_certs, intermediates, q.config.server_name, "")
        when verified_chain is {
            Result.error(problem: e) => {
                return Result.error(problem: tls.certificate_verification_error(q.peer_certificates, "x509: " + e.message))
            }
            Result.ok(value: _) => { q.verified = true }
        }
    }
    let raw_certs = tls_quic_peer_cert_ders(q.peer_certificates)
    let verified_chains = tls_quic_peer_verified_chains(q.peer_certificates, q.verified)
    when q.config.verify_peer_certificate is {
        Option.some(value: callback_value) => {
            let cb = callback_value
            let callback_result = cb(raw_certs, verified_chains)
            when callback_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        }
        Option.none => { }
    }
    let app_result = tls.application_keys_with_exporter(q.handshake_secret, q.transcript)
    when app_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: triple) => {
            let (client_secret, server_secret, exporter_secret) = triple
            q.client_app_secret = client_secret
            q.server_app_secret = server_secret
            q.exporter_master_secret = exporter_secret
        }
    }
    let finished_key_result = tls.hkdf_expand_label(q.client_hs_secret, "finished", bytes.new(), 32)
    let mutable finished_key = bytes.new()
    when finished_key_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { finished_key = value }
    }
    let verify_data = crypto.hmac_sha256(finished_key, crypto.sha256(q.transcript))
    let client_finished = tls.build_finished_message(verify_data)
    tls_quic_emit_write(q, tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE, client_finished)
    let transcript_after = bytes.new()
    bytes.append_bytes(transcript_after, q.transcript)
    bytes.append_bytes(transcript_after, client_finished)
    q.transcript = transcript_after
    let resumption_result = tls.resumption_master_secret(q.handshake_secret, transcript_after)
    when resumption_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { q.resumption_master_secret = value }
    }
    let log_ca = tls.config_log_secret(q.config, "CLIENT_TRAFFIC_SECRET_0", q.client_random, q.client_app_secret)
    when log_ca is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let log_sa = tls.config_log_secret(q.config, "SERVER_TRAFFIC_SECRET_0", q.client_random, q.server_app_secret)
    when log_sa is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let log_exp = tls.config_log_secret(q.config, "EXPORTER_SECRET", q.client_random, q.exporter_master_secret)
    when log_exp is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let state = TlsConnectionState(
        version: tls.VERSION_TLS13,
        cipher_suite: q.cipher_suite,
        handshake_complete: true,
        server_name: q.config.server_name,
        peer_certificates: q.peer_certificates,
        verified_chains: q.verified,
        did_resume: false,
        curve_id: 29,
        negotiated_protocol: q.negotiated_protocol,
        local_certificate: Option.none,
        negotiated_protocol_is_mutual: q.negotiated_protocol.length() > 0,
        ech_accepted: false,
        hello_retry_request: false,
        ocsp_response: q.certificate_ocsp,
        signed_certificate_timestamps: q.certificate_scts,
        tls_unique: bytes.new(),
        exporter_master_secret: q.exporter_master_secret)
    when q.config.verify_connection is {
        Option.some(value: callback_value) => {
            let cb = callback_value
            let callback_result = cb(state)
            when callback_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        }
        Option.none => { }
    }
    q.state = state
    q.handshake_complete = true
    q.read_level = tls.QUIC_ENCRYPTION_LEVEL_APPLICATION
    tls_quic_emit(q, tls.QUIC_SET_WRITE_SECRET, tls.QUIC_ENCRYPTION_LEVEL_APPLICATION, q.client_app_secret, q.cipher_suite, Option.none, Option.none)
    tls_quic_emit(q, tls.QUIC_HANDSHAKE_DONE, 0, bytes.new(), 0, Option.none, Option.none)
    tls_quic_emit(q, tls.QUIC_SET_READ_SECRET, tls.QUIC_ENCRYPTION_LEVEL_APPLICATION, q.server_app_secret, q.cipher_suite, Option.none, Option.none)
    return Result.ok(value: ())
}

function tls_quic_client_process_handshake_message(mutable q: TlsQUICConn, message: Bytes) -> Result<unit, Error> {
    let mtype = tls_quic_message_type(message)
    if mtype == tls.HANDSHAKE_ENCRYPTED_EXTENSIONS then {
        if q.got_ee or q.got_certificate or q.got_certificate_verify or q.got_server_finished then {
            return Result.error(problem: tls.protocol_error("tls: unexpected handshake message"))
        }
        let body = bytes.slice(message, 4, bytes.length(message))
        let parsed = tls_quic_parse_encrypted_extensions(body)
        let mutable ee = TlsQUICEncryptedExtensions(alpn: "", transport_params: bytes.new(), has_transport_params: false)
        when parsed is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { ee = value }
        }
        let proto = ee.alpn
        if q.config.next_protos.length() > 0 then {
            if proto == "" then {
                return Result.error(problem: tls.protocol_error("tls: server did not select an ALPN protocol"))
            }
            if not tls_quic_contains(q.config.next_protos, proto) then {
                return Result.error(problem: tls.protocol_error("tls: server selected unadvertised ALPN protocol"))
            }
        } else if proto != "" then {
            return Result.error(problem: tls.protocol_error("tls: server advertised unrequested ALPN extension"))
        }
        if not ee.has_transport_params then {
            return Result.error(problem: tls.protocol_error("tls: server did not send a quic_transport_parameters extension"))
        }
        q.negotiated_protocol = proto
        q.peer_transport_params = ee.transport_params
        q.peer_transport_params_received = true
        tls_quic_emit(q, tls.QUIC_TRANSPORT_PARAMETERS, 0, ee.transport_params, 0, Option.none, Option.none)
        q.got_ee = true
        bytes.append_bytes(q.transcript, message)
        return Result.ok(value: ())
    }
    if mtype == tls.HANDSHAKE_CERTIFICATE then {
        if not q.got_ee or q.got_certificate or q.got_certificate_verify or q.got_server_finished then {
            return Result.error(problem: tls.protocol_error("tls: unexpected handshake message"))
        }
        let body = bytes.slice(message, 4, bytes.length(message))
        let parsed = tls.parse_certificates(body)
        when parsed is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: cert_msg) => {
                q.peer_certificates = cert_msg.certificates
                q.certificate_ocsp = cert_msg.ocsp_response
                q.certificate_scts = cert_msg.signed_certificate_timestamps
            }
        }
        q.got_certificate = true
        bytes.append_bytes(q.transcript, message)
        return Result.ok(value: ())
    }
    if mtype == tls.HANDSHAKE_CERTIFICATE_VERIFY then {
        if not q.got_certificate or q.got_certificate_verify or q.got_server_finished then {
            return Result.error(problem: tls.protocol_error("tls: unexpected handshake message"))
        }
        if q.peer_certificates.length() == 0 then {
            return Result.error(problem: tls.protocol_error("tls: CertificateVerify before Certificate"))
        }
        let body = bytes.slice(message, 4, bytes.length(message))
        if bytes.length(body) < 4 then {
            return Result.error(problem: tls.protocol_error("tls: truncated CertificateVerify"))
        }
        let scheme = tls_quic_read_u16(body, 0)
        let sig_len = tls_quic_read_u16(body, 2)
        if 4 + sig_len > bytes.length(body) then {
            return Result.error(problem: tls.protocol_error("tls: truncated CertificateVerify signature"))
        }
        let signature = bytes.slice(body, 4, 4 + sig_len)
        let content = tls.certificate_verify_content(q.transcript)
        if not tls.verify_certificate_verify(q.peer_certificates[0], scheme, signature, content) then {
            return Result.error(problem: tls.protocol_error("tls: CertificateVerify signature validation failed"))
        }
        q.got_certificate_verify = true
        bytes.append_bytes(q.transcript, message)
        return Result.ok(value: ())
    }
    if mtype == tls.HANDSHAKE_FINISHED then {
        if not q.got_certificate_verify or q.got_server_finished then {
            return Result.error(problem: tls.protocol_error("tls: unexpected handshake message"))
        }
        let verify_data = bytes.slice(message, 4, bytes.length(message))
        if not tls.verify_finished(q.server_hs_secret, q.transcript, verify_data) then {
            return Result.error(problem: tls.protocol_error("tls: server Finished verification failed"))
        }
        q.got_server_finished = true
        bytes.append_bytes(q.transcript, message)
        return tls_quic_client_complete_handshake(q)
    }
    return Result.error(problem: tls.protocol_error("tls: unexpected handshake message"))
}

function tls_quic_client_process_new_session_ticket(mutable q: TlsQUICConn, message: Bytes) -> Result<unit, Error> {
    if tls_quic_message_type(message) != TLS_QUIC_HANDSHAKE_NEW_SESSION_TICKET then {
        return Result.error(problem: tls.protocol_error("tls: unexpected post-handshake message"))
    }
    let body = bytes.slice(message, 4, bytes.length(message))
    if bytes.length(body) < 13 then {
        return Result.error(problem: tls.protocol_error("tls: malformed NewSessionTicket"))
    }
    let lifetime = tls_quic_read_u32(body, 0)
    let age_add = tls_quic_read_u32(body, 4)
    let mutable pos = 8
    let nonce_len = _runtime_bytes_get(body, pos) & 255
    pos += 1
    if pos + nonce_len > bytes.length(body) then {
        return Result.error(problem: tls.protocol_error("tls: malformed NewSessionTicket"))
    }
    let nonce = bytes.slice(body, pos, pos + nonce_len)
    pos += nonce_len
    if pos + 2 > bytes.length(body) then {
        return Result.error(problem: tls.protocol_error("tls: malformed NewSessionTicket"))
    }
    let label_len = tls_quic_read_u16(body, pos)
    pos += 2
    if pos + label_len > bytes.length(body) then {
        return Result.error(problem: tls.protocol_error("tls: malformed NewSessionTicket"))
    }
    let label = bytes.slice(body, pos, pos + label_len)
    pos += label_len
    if pos + 2 > bytes.length(body) then {
        return Result.error(problem: tls.protocol_error("tls: malformed NewSessionTicket"))
    }
    let ext_len = tls_quic_read_u16(body, pos)
    pos += 2
    if pos + ext_len != bytes.length(body) then {
        return Result.error(problem: tls.protocol_error("tls: malformed NewSessionTicket"))
    }
    let ext_end = pos + ext_len
    let mutable max_early_data = 0
    while pos + 4 <= ext_end {
        let ext_type = tls_quic_read_u16(body, pos)
        let elen = tls_quic_read_u16(body, pos + 2)
        pos += 4
        if pos + elen > ext_end then {
            return Result.error(problem: tls.protocol_error("tls: malformed NewSessionTicket"))
        }
        if ext_type == 42 then {
            if elen != 4 then {
                return Result.error(problem: tls.protocol_error("tls: malformed NewSessionTicket"))
            }
            max_early_data = tls_quic_read_u32(body, pos)
        }
        pos += elen
    }
    if pos != ext_end then {
        return Result.error(problem: tls.protocol_error("tls: malformed NewSessionTicket"))
    }
    if q.config.session_tickets_disabled then {
        return Result.ok(value: ())
    }
    let mutable has_cache = false
    when q.config.client_session_cache is {
        Option.some(value: _) => { has_cache = true }
        Option.none => { }
    }
    if not q.enable_session_events and not has_cache then {
        return Result.ok(value: ())
    }
    if lifetime == 0 then {
        return Result.ok(value: ())
    }
    if lifetime > TLS_QUIC_MAX_SESSION_TICKET_LIFETIME then {
        return Result.error(problem: tls.protocol_error("tls: received a session ticket with invalid lifetime"))
    }
    if label_len == 0 then {
        return Result.error(problem: tls.protocol_error("tls: received a session ticket with empty opaque ticket label"))
    }
    if max_early_data != 0 and max_early_data != 0xffffffff then {
        return Result.error(problem: tls.protocol_error("tls: invalid early data for QUIC connection"))
    }
    let psk_result = tls.hkdf_expand_label(q.resumption_master_secret, "resumption", nonce, 32)
    let mutable psk = bytes.new()
    when psk_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { psk = value }
    }
    let raw_certs = tls_quic_peer_cert_ders(q.peer_certificates)
    let verified_chains = tls_quic_peer_verified_chains(q.peer_certificates, q.verified)
    let empty_extra: [[Bytes]] = []
    let now = tls.config_now(q.config)
    let early = max_early_data == 0xffffffff
    let session = TlsSessionState(
        version: tls.VERSION_TLS13,
        is_client: true,
        cipher_suite: q.cipher_suite,
        created_at: now,
        secret: psk,
        extra: empty_extra,
        ext_master_secret: false,
        early_data: early,
        peer_certificates_der: raw_certs,
        ocsp_response: q.certificate_ocsp,
        signed_certificate_timestamps: q.certificate_scts,
        verified_chains_der: verified_chains,
        alpn_protocol: q.negotiated_protocol,
        use_by: now + lifetime,
        age_add: age_add,
        ticket: label,
        curve_id: 0)
    if q.enable_session_events then {
        tls_quic_emit(q, tls.QUIC_STORE_SESSION, 0, bytes.new(), 0, Option.some(value: session), Option.none)
    } else {
        let stored = tls_quic_store_session_in_cache(q, session)
        when stored is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
    }
    return Result.ok(value: ())
}

// ------------------------------------------------------------- server side

function tls_quic_server_process_client_hello(mutable q: TlsQUICConn, message: Bytes) -> Result<unit, Error> {
    if tls_quic_message_type(message) != tls.HANDSHAKE_CLIENT_HELLO then {
        return Result.error(problem: tls.protocol_error("tls: unexpected client handshake message"))
    }
    let body = bytes.slice(message, 4, bytes.length(message))
    let parsed = tls.parse_client_hello(body)
    let mutable ch = TlsClientHello(random: bytes.new(), session_id: bytes.new(), cipher_suites: [], x25519_key_share: bytes.new(), server_name: "", signature_schemes: [], supported_tls13: false, supported_protos: [], conn: Option.none, extensions: [], hello_retry_request: false, supported_curves: [], supported_points: [], supported_versions: [], transport_parameters: bytes.new(), transport_parameters_present: false)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { ch = value }
    }
    q.client_hello = ch
    q.client_hello.conn = q.client_hello_info_conn
    let resolved_config = tls.config_resolve_for_client(q.config, q.client_hello)
    when resolved_config is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { q.config = value }
    }
    let ech_check = tls.config_validate_server_ech(q.config, q.client_hello)
    when ech_check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let cert_result = tls.config_select_certificate(q.config, q.client_hello)
    let mutable certificate = TlsCertificate(certificate_der: [], leaf: x509.dummy_certificate(), chain: [], private_key: x509.dummy_private_key(), ocsp_staple: bytes.new(), signed_certificate_timestamps: [], supported_signature_algorithms: [])
    when cert_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { certificate = value }
    }
    q.server_certificate = Option.some(value: certificate)
    q.server_leaf = Option.some(value: certificate.leaf)
    if not q.client_hello.supported_tls13 then {
        return Result.error(problem: tls.protocol_error("tls: client does not support TLS 1.3"))
    }
    let mutable bad_version = false
    let mutable vi = 0
    while vi < q.client_hello.supported_versions.length() {
        let offered = q.client_hello.supported_versions[vi]
        if offered < tls.VERSION_TLS13 then {
            // GREASE values (0x?a?a where both bytes equal and low nibbles 0xa)
            // are ignored; legacy versions below TLS 1.3 are tolerated here
            // when TLS 1.3 is also offered (supported_tls13 was checked above),
            // matching tls.x and ECH inner validation.
            let hi = (offered >> 8) & 255
            let lo = offered & 255
            let is_grease = ((hi & 0x0f) == 0x0a) and ((lo & 0x0f) == 0x0a) and hi == lo
            if not is_grease and not q.client_hello.supported_tls13 then {
                bad_version = true
            }
        }
        vi += 1
    }
    if bad_version then {
        return Result.error(problem: tls.protocol_error("tls: client offered TLS version older than TLS 1.3"))
    }
    if not q.client_hello.transport_parameters_present then {
        return Result.error(problem: tls.protocol_error("tls: client did not send a quic_transport_parameters extension"))
    }
    if bytes.length(q.client_hello.x25519_key_share) != 32 then {
        return Result.error(problem: tls.protocol_error("tls: client did not offer an X25519 key share"))
    }
    let cipher_suite = tls.choose_cipher_suite(q.client_hello.cipher_suites)
    if cipher_suite == 0 then {
        return Result.error(problem: tls.protocol_error("tls: no cipher suite overlap"))
    }
    q.cipher_suite = cipher_suite
    if cipher_suite == tls.CHACHA20_POLY1305_SHA256 then {
        q.key_length = 32
    } else {
        q.key_length = 16
    }
    let signature_scheme = tls.choose_signature_scheme(certificate.leaf, q.client_hello.signature_schemes)
    if signature_scheme == 0 then {
        return Result.error(problem: tls.protocol_error("tls: no signature scheme overlap"))
    }
    q.server_signature_scheme = signature_scheme
    let selected_proto = tls.choose_alpn(q.config, q.client_hello)
    if q.config.next_protos.length() > 0 and q.client_hello.supported_protos.length() == 0 then {
        return Result.error(problem: tls.protocol_error("tls: client did not request an application protocol"))
    }
    if q.config.next_protos.length() > 0 and q.client_hello.supported_protos.length() > 0 and selected_proto == "" then {
        return Result.error(problem: tls.protocol_error("tls: client requested unsupported application protocols"))
    }
    q.negotiated_protocol = selected_proto
    let server_random_result = tls.config_random(q.config, 32)
    let mutable server_random = bytes.new()
    when server_random_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { server_random = value }
    }
    let server_scalar_result = tls.config_random(q.config, 32)
    when server_scalar_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { q.server_scalar = value }
    }
    let server_public_result = x25519.scalarmult_base(q.server_scalar)
    when server_public_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { q.server_public = value }
    }
    let server_hello_message = tls.build_server_hello(q.client_hello, cipher_suite, server_random, q.server_public)
    let transcript = bytes.new()
    bytes.append_bytes(transcript, message)
    bytes.append_bytes(transcript, server_hello_message)
    q.transcript = transcript
    let shared_result = x25519.scalarmult(q.server_scalar, q.client_hello.x25519_key_share)
    let mutable shared_secret = bytes.new()
    when shared_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { shared_secret = value }
    }
    let hs_secret_result = tls.handshake_secret(shared_secret)
    when hs_secret_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { q.handshake_secret = value }
    }
    let hs_keys = tls.handshake_keys(shared_secret, q.transcript)
    when hs_keys is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (client_hs, server_hs) = pair
            q.client_hs_secret = client_hs
            q.server_hs_secret = server_hs
        }
    }
    q.peer_transport_params = q.client_hello.transport_parameters
    q.peer_transport_params_received = true
    tls_quic_emit(q, tls.QUIC_TRANSPORT_PARAMETERS, 0, q.client_hello.transport_parameters, 0, Option.none, Option.none)
    tls_quic_emit_write(q, tls.QUIC_ENCRYPTION_LEVEL_INITIAL, server_hello_message)
    tls_quic_emit(q, tls.QUIC_SET_WRITE_SECRET, tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE, q.server_hs_secret, q.cipher_suite, Option.none, Option.none)
    tls_quic_emit(q, tls.QUIC_SET_READ_SECRET, tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE, q.client_hs_secret, q.cipher_suite, Option.none, Option.none)
    let log_chs = tls.config_log_secret(q.config, "CLIENT_HANDSHAKE_TRAFFIC_SECRET", q.client_hello.random, q.client_hs_secret)
    when log_chs is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let log_shs = tls.config_log_secret(q.config, "SERVER_HANDSHAKE_TRAFFIC_SECRET", q.client_hello.random, q.server_hs_secret)
    when log_shs is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    q.got_client_hello = true
    if not q.has_transport_params then {
        q.awaiting_server_flight = true
        tls_quic_emit(q, tls.QUIC_TRANSPORT_PARAMETERS_REQUIRED, 0, bytes.new(), 0, Option.none, Option.none)
        return Result.ok(value: ())
    }
    return tls_quic_server_send_flight(q)
}

function tls_quic_server_send_flight(mutable q: TlsQUICConn) -> Result<unit, Error> {
    let mutable certificate = TlsCertificate(certificate_der: [], leaf: x509.dummy_certificate(), chain: [], private_key: x509.dummy_private_key(), ocsp_staple: bytes.new(), signed_certificate_timestamps: [], supported_signature_algorithms: [])
    when q.server_certificate is {
        Option.some(value: value) => { certificate = value }
        Option.none => { return Result.error(problem: tls.error("tls: no certificate selected")) }
    }
    let ee = tls.build_encrypted_extensions_quic(q.negotiated_protocol, q.transport_params, true)
    let cert_msg = tls.build_certificate_message_full(certificate.chain, certificate.ocsp_staple, certificate.signed_certificate_timestamps)
    bytes.append_bytes(q.transcript, ee)
    bytes.append_bytes(q.transcript, cert_msg)
    let verify_content = tls.certificate_verify_content(q.transcript)
    let sig_result = tls.sign_server_content(certificate, q.server_signature_scheme, verify_content)
    let mutable signature = bytes.new()
    when sig_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { signature = value }
    }
    let cv = tls.build_certificate_verify_message(q.server_signature_scheme, signature)
    bytes.append_bytes(q.transcript, cv)
    let finished_key_result = tls.hkdf_expand_label(q.server_hs_secret, "finished", bytes.new(), 32)
    let mutable finished_key = bytes.new()
    when finished_key_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { finished_key = value }
    }
    let verify_data = crypto.hmac_sha256(finished_key, crypto.sha256(q.transcript))
    let finished = tls.build_finished_message(verify_data)
    bytes.append_bytes(q.transcript, finished)
    let flight = bytes.new()
    bytes.append_bytes(flight, ee)
    bytes.append_bytes(flight, cert_msg)
    bytes.append_bytes(flight, cv)
    bytes.append_bytes(flight, finished)
    tls_quic_emit_write(q, tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE, flight)
    let app_result = tls.application_keys_with_exporter(q.handshake_secret, q.transcript)
    when app_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: triple) => {
            let (client_secret, server_secret, exporter_secret) = triple
            q.client_app_secret = client_secret
            q.server_app_secret = server_secret
            q.exporter_master_secret = exporter_secret
        }
    }
    tls_quic_emit(q, tls.QUIC_SET_WRITE_SECRET, tls.QUIC_ENCRYPTION_LEVEL_APPLICATION, q.server_app_secret, q.cipher_suite, Option.none, Option.none)
    let log_ca = tls.config_log_secret(q.config, "CLIENT_TRAFFIC_SECRET_0", q.client_hello.random, q.client_app_secret)
    when log_ca is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let log_sa = tls.config_log_secret(q.config, "SERVER_TRAFFIC_SECRET_0", q.client_hello.random, q.server_app_secret)
    when log_sa is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let log_exp = tls.config_log_secret(q.config, "EXPORTER_SECRET", q.client_hello.random, q.exporter_master_secret)
    when log_exp is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    q.read_level = tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE
    return Result.ok(value: ())
}

function tls_quic_server_process_client_finished(mutable q: TlsQUICConn, message: Bytes) -> Result<unit, Error> {
    if tls_quic_message_type(message) != tls.HANDSHAKE_FINISHED then {
        return Result.error(problem: tls.protocol_error("tls: unexpected client handshake message"))
    }
    let verify_data = bytes.slice(message, 4, bytes.length(message))
    if not tls.verify_finished(q.client_hs_secret, q.transcript, verify_data) then {
        return Result.error(problem: tls.protocol_error("tls: client Finished verification failed"))
    }
    let transcript_after = bytes.new()
    bytes.append_bytes(transcript_after, q.transcript)
    bytes.append_bytes(transcript_after, message)
    q.transcript = transcript_after
    let resumption_result = tls.resumption_master_secret(q.handshake_secret, transcript_after)
    when resumption_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { q.resumption_master_secret = value }
    }
    let mutable local_leaf: Option<X509Certificate> = Option.none
    when q.server_leaf is {
        Option.some(value: leaf) => { local_leaf = Option.some(value: leaf) }
        Option.none => { }
    }
    let empty_peer: [X509Certificate] = []
    let empty_scts: [[Bytes]] = []
    let state = TlsConnectionState(
        version: tls.VERSION_TLS13,
        cipher_suite: q.cipher_suite,
        handshake_complete: true,
        server_name: q.client_hello.server_name,
        peer_certificates: empty_peer,
        verified_chains: false,
        did_resume: false,
        curve_id: 29,
        negotiated_protocol: q.negotiated_protocol,
        local_certificate: local_leaf,
        negotiated_protocol_is_mutual: q.negotiated_protocol.length() > 0,
        ech_accepted: false,
        hello_retry_request: false,
        ocsp_response: bytes.new(),
        signed_certificate_timestamps: empty_scts,
        tls_unique: bytes.new(),
        exporter_master_secret: q.exporter_master_secret)
    when q.config.verify_connection is {
        Option.some(value: callback_value) => {
            let cb = callback_value
            let callback_result = cb(state)
            when callback_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        }
        Option.none => { }
    }
    q.state = state
    q.handshake_complete = true
    q.read_level = tls.QUIC_ENCRYPTION_LEVEL_APPLICATION
    tls_quic_emit(q, tls.QUIC_HANDSHAKE_DONE, 0, bytes.new(), 0, Option.none, Option.none)
    tls_quic_emit(q, tls.QUIC_SET_READ_SECRET, tls.QUIC_ENCRYPTION_LEVEL_APPLICATION, q.client_app_secret, q.cipher_suite, Option.none, Option.none)
    return Result.ok(value: ())
}

// ------------------------------------------------------------ data handling

function tls_quic_process_message(mutable q: TlsQUICConn, level: integer, message: Bytes) -> Result<unit, Error> {
    if q.is_client then {
        if level == tls.QUIC_ENCRYPTION_LEVEL_INITIAL then {
            if q.got_server_hello then {
                return Result.error(problem: tls.protocol_error("tls: unexpected handshake message"))
            }
            return tls_quic_client_process_server_hello(q, message)
        }
        if level == tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE then {
            if q.handshake_complete then {
                return Result.error(problem: tls.protocol_error("tls: unexpected handshake message"))
            }
            return tls_quic_client_process_handshake_message(q, message)
        }
        if level == tls.QUIC_ENCRYPTION_LEVEL_APPLICATION then {
            if not q.handshake_complete then {
                return Result.error(problem: tls.protocol_error("tls: unexpected post-handshake message"))
            }
            if tls_quic_message_type(message) == TLS_QUIC_HANDSHAKE_NEW_SESSION_TICKET then {
                return tls_quic_client_process_new_session_ticket(q, message)
            }
            return Result.error(problem: tls.protocol_error("tls: unexpected post-handshake message"))
        }
        return Result.error(problem: tls.protocol_error("tls: handshake data received at wrong level"))
    }
    if level == tls.QUIC_ENCRYPTION_LEVEL_INITIAL then {
        if q.got_client_hello then {
            return Result.error(problem: tls.protocol_error("tls: unexpected client handshake message"))
        }
        return tls_quic_server_process_client_hello(q, message)
    }
    if level == tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE then {
        if q.handshake_complete then {
            return Result.error(problem: tls.protocol_error("tls: unexpected client handshake message"))
        }
        if not q.got_client_hello or bytes.length(q.server_hs_secret) == 0 then {
            return Result.error(problem: tls.protocol_error("tls: unexpected client handshake message"))
        }
        return tls_quic_server_process_client_finished(q, message)
    }
    return Result.error(problem: tls.protocol_error("tls: handshake data received at wrong level"))
}

function tls_quic_handle_data_impl(mutable q: TlsQUICConn, level: integer, data: Bytes) -> Result<unit, Error> {
    let mutable buffer = bytes.new()
    if level == tls.QUIC_ENCRYPTION_LEVEL_INITIAL then {
        buffer = q.initial_buffer
    } else if level == tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE then {
        buffer = q.handshake_buffer
    } else if level == tls.QUIC_ENCRYPTION_LEVEL_APPLICATION then {
        buffer = q.application_buffer
    } else {
        return Result.error(problem: tls.protocol_error("tls: handshake data received at wrong level"))
    }
    if bytes.length(data) > 0 then {
        let appended = bytes.new()
        bytes.append_bytes(appended, buffer)
        bytes.append_bytes(appended, data)
        buffer = appended
    }
    let mutable keep_going = true
    while keep_going {
        let split = tls_quic_split_message(buffer)
        when split is {
            Option.some(value: pair) => {
                let (message, remainder) = pair
                buffer = remainder
                let processed = tls_quic_process_message(q, level, message)
                when processed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: _) => { }
                }
            }
            Option.none => { keep_going = false }
        }
    }
    if level == tls.QUIC_ENCRYPTION_LEVEL_INITIAL then {
        q.initial_buffer = buffer
    } else if level == tls.QUIC_ENCRYPTION_LEVEL_HANDSHAKE then {
        q.handshake_buffer = buffer
    } else {
        q.application_buffer = buffer
    }
    return Result.ok(value: ())
}

// --------------------------------------------------------------- public API

function tls_quic_start_impl(mutable q: TlsQUICConn) -> Result<unit, Error> {
    q.started = true
    if q.is_client then {
        if not tls.config_version_allows_tls13(q.config) then {
            return Result.error(problem: tls.protocol_error("tls: no supported versions satisfy MinVersion and MaxVersion"))
        }
        let ech_check = tls.config_validate_client_ech(q.config)
        when ech_check is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
        let random_result = tls.config_random(q.config, 32)
        when random_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { q.client_random = value }
        }
        let scalar_result = tls.config_random(q.config, 32)
        when scalar_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { q.scalar = value }
        }
        let public_result = x25519.scalarmult_base(q.scalar)
        when public_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { q.public_key = value }
        }
        if q.has_transport_params then {
            return tls_quic_client_start_flight(q)
        }
        q.awaiting_transport_params = true
        tls_quic_emit(q, tls.QUIC_TRANSPORT_PARAMETERS_REQUIRED, 0, bytes.new(), 0, Option.none, Option.none)
        return Result.ok(value: ())
    }
    return Result.ok(value: ())
}

function tls_quic_quic_conn_start(mutable q: TlsQUICConn) -> Result<unit, Error> {
    if q.started then {
        return Result.error(problem: tls.error("tls: Start called more than once"))
    }
    let result = tls_quic_start_impl(q)
    when result is {
        Result.error(problem: e) => {
            tls_quic_set_fatal(q, e)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { return Result.ok(value: ()) }
    }
    return Result.ok(value: ())
}

function tls_quic_quic_conn_start_context(mutable q: TlsQUICConn, context: TlsContext) -> Result<unit, Error> {
    if context.canceled then {
        return Result.error(problem: tls.error("tls: handshake canceled"))
    }
    return tls_quic_quic_conn_start(q)
}

function tls_quic_quic_conn_set_transport_parameters(mutable q: TlsQUICConn, params: Bytes) {
    q.transport_params = params
    q.has_transport_params = true
    if q.started and q.awaiting_transport_params then {
        q.awaiting_transport_params = false
        if q.is_client then {
            let resumed = tls_quic_client_start_flight(q)
            when resumed is {
                Result.error(problem: e) => { tls_quic_set_fatal(q, e) }
                Result.ok(value: _) => { }
            }
        }
    }
    if q.started and q.awaiting_server_flight then {
        q.awaiting_server_flight = false
        let resumed = tls_quic_server_send_flight(q)
        when resumed is {
            Result.error(problem: e) => { tls_quic_set_fatal(q, e) }
            Result.ok(value: _) => { }
        }
    }
}

function tls_quic_quic_conn_handle_data(mutable q: TlsQUICConn, level: integer, data: Bytes) -> Result<unit, Error> {
    if not q.started then {
        return Result.error(problem: tls.error("tls: HandleData called before Start"))
    }
    if q.closed then {
        return Result.error(problem: tls.error("tls: connection closed"))
    }
    when q.fatal_error is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    if level != q.read_level then {
        let wrong_level = tls.protocol_error("tls: handshake data received at wrong level")
        tls_quic_set_fatal(q, wrong_level)
        return Result.error(problem: wrong_level)
    }
    let result = tls_quic_handle_data_impl(q, level, data)
    when result is {
        Result.error(problem: e) => {
            tls_quic_set_fatal(q, e)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => { return Result.ok(value: ()) }
    }
    return Result.ok(value: ())
}

function tls_quic_quic_conn_next_event(mutable q: TlsQUICConn) -> TlsQUICEvent {
    if tls_quic_has_fatal(q) then {
        if q.error_returned then {
            return tls_quic_no_event()
        }
        q.error_returned = true
        q.event_pos = 0
        let empty_events: [TlsQUICEvent] = []
        q.events = empty_events
        when q.fatal_error is {
            Option.some(value: e) => {
                return TlsQUICEvent(kind: tls.QUIC_ERROR_EVENT, level: 0, data: bytes.new(), suite: 0, session_state: Option.none, err: Option.some(value: e))
            }
            Option.none => { }
        }
        return tls_quic_no_event()
    }
    if q.event_pos >= q.events.length() then {
        let empty_events: [TlsQUICEvent] = []
        q.events = empty_events
        q.event_pos = 0
        return tls_quic_no_event()
    }
    let event = q.events[q.event_pos]
    q.event_pos += 1
    return event
}

function tls_quic_quic_conn_close(mutable q: TlsQUICConn) -> Result<unit, Error> {
    q.closed = true
    when q.fatal_error is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return Result.ok(value: ())
}

function tls_quic_quic_conn_connection_state(q: TlsQUICConn) -> TlsConnectionState {
    return q.state
}

function tls_quic_quic_conn_store_session(mutable q: TlsQUICConn, session: TlsSessionState) -> Result<unit, Error> {
    if not q.is_client then {
        return Result.error(problem: tls.error("tls: StoreSessionTicket called on the server"))
    }
    return tls_quic_store_session_in_cache(q, session)
}

function tls_quic_build_new_session_ticket(lifetime: integer, age_add: integer, nonce: Bytes, label: Bytes, early_data: boolean) -> Bytes {
    let body = bytes.new()
    tls_quic_append_u32(body, lifetime)
    tls_quic_append_u32(body, age_add)
    if bytes.length(nonce) > 255 then {
        return bytes.new()
    }
    bytes.append(body, bytes.length(nonce) & 255)
    bytes.append_bytes(body, nonce)
    if bytes.length(label) > 65535 then {
        return bytes.new()
    }
    tls_quic_append_u16(body, bytes.length(label))
    bytes.append_bytes(body, label)
    let extensions = bytes.new()
    if early_data then {
        tls_quic_append_u16(extensions, 42)
        tls_quic_append_u16(extensions, 4)
        tls_quic_append_u32(extensions, 0xffffffff)
    }
    tls_quic_append_u16(body, bytes.length(extensions))
    bytes.append_bytes(body, extensions)
    let message = bytes.new()
    bytes.append(message, TLS_QUIC_HANDSHAKE_NEW_SESSION_TICKET)
    tls_quic_append_u24(message, bytes.length(body))
    bytes.append_bytes(message, body)
    return message
}

function tls_quic_quic_conn_send_session_ticket(mutable q: TlsQUICConn, opts: TlsQUICSessionTicketOptions) -> Result<unit, Error> {
    if q.config.session_tickets_disabled then {
        return Result.ok(value: ())
    }
    if not q.handshake_complete then {
        return Result.error(problem: tls.error("tls: SendSessionTicket called before handshake completed"))
    }
    if q.is_client then {
        return Result.error(problem: tls.error("tls: SendSessionTicket called on the client"))
    }
    if q.server_ticket_sent then {
        return Result.error(problem: tls.error("tls: SendSessionTicket called multiple times"))
    }
    q.server_ticket_sent = true
    let psk_result = tls.hkdf_expand_label(q.resumption_master_secret, "resumption", bytes.new(), 32)
    let mutable psk = bytes.new()
    when psk_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { psk = value }
    }
    let now = tls.config_now(q.config)
    let empty_peer_ders: [Bytes] = []
    let empty_scts: [[Bytes]] = []
    let empty_chains: [[Bytes]] = []
    let session = TlsSessionState(
        version: tls.VERSION_TLS13,
        is_client: false,
        cipher_suite: q.cipher_suite,
        created_at: now,
        secret: psk,
        extra: opts.extra,
        ext_master_secret: false,
        early_data: opts.early_data,
        peer_certificates_der: empty_peer_ders,
        ocsp_response: bytes.new(),
        signed_certificate_timestamps: empty_scts,
        verified_chains_der: empty_chains,
        alpn_protocol: q.negotiated_protocol,
        use_by: 0,
        age_add: 0,
        ticket: bytes.new(),
        curve_id: 0)
    let mutable label = bytes.new()
    when q.config.wrap_session is {
        Option.some(value: callback_value) => {
            let cb = callback_value
            let wrapped = cb(q.state, session)
            when wrapped is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: value) => { label = value }
            }
        }
        Option.none => {
            let encrypted = tls.config_encrypt_ticket(q.config, q.state, session)
            when encrypted is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: value) => { label = value }
            }
        }
    }
    if bytes.length(label) == 0 then {
        return Result.error(problem: tls.error("tls: session ticket is empty"))
    }
    let age_result = tls.config_random(q.config, 4)
    let mutable age_add = 0
    when age_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => {
            let a = _runtime_bytes_get(value, 0) & 255
            let b = _runtime_bytes_get(value, 1) & 255
            let c = _runtime_bytes_get(value, 2) & 255
            let d = _runtime_bytes_get(value, 3) & 255
            age_add = a | (b << 8) | (c << 16) | (d << 24)
        }
    }
    if bytes.length(label) > 65535 then {
        return Result.error(problem: tls.error("tls: session ticket is too large"))
    }
    let nonce_result = tls.config_random(q.config, 8)
    let mutable nonce = bytes.new()
    when nonce_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { nonce = value }
    }
    let ticket_message = tls_quic_build_new_session_ticket(TLS_QUIC_MAX_SESSION_TICKET_LIFETIME, age_add, nonce, label, opts.early_data)
    tls_quic_emit_write(q, tls.QUIC_ENCRYPTION_LEVEL_APPLICATION, ticket_message)
    return Result.ok(value: ())
}

// ============================================================================
// RFC 9000 / RFC 9001 wire codec
//
// Variable-length integers (RFC 9000 Section 16), QUIC frames (Section 19),
// and transport parameters (Section 18 / RFC 9001 Section 8.2).
// ============================================================================

constant TLS_QUIC_VARINT_MAX = 4611686018427387903
constant TLS_QUIC_MAX_STREAMS_LIMIT = 1152921504606846976
constant TLS_QUIC_MIN_MAX_UDP_PAYLOAD_SIZE = 1200
constant TLS_QUIC_MAX_ACK_DELAY = 16383
constant TLS_QUIC_MAX_ACK_DELAY_EXPONENT = 20
constant TLS_QUIC_MAX_CONNECTION_ID_LENGTH = 20
constant TLS_QUIC_STATELESS_RESET_TOKEN_LENGTH = 16
constant TLS_QUIC_PATH_DATA_LENGTH = 8
constant TLS_QUIC_MAX_REASON_LENGTH = 1023

record TlsQUICVarInt {
    value: integer,
    length: integer,
}

record TlsQUICACKRange {
    gap: integer,
    length: integer,
}

record TlsQUICFrameParse {
    frame: TlsQUICFrame,
    length: integer,
}

record TlsQUICCursor {
    data: Bytes,
    pos: integer,
}

record TlsQUICFrame {
    kind: integer,
    largest_acknowledged: integer,
    ack_delay: integer,
    ack_first_range: integer,
    ack_ranges: [TlsQUICACKRange],
    ecn_ect0_count: integer,
    ecn_ect1_count: integer,
    ecn_ce_count: integer,
    stream_id: integer,
    offset: integer,
    fin: boolean,
    data: Bytes,
    error_code: integer,
    final_size: integer,
    frame_type: integer,
    reason: Bytes,
    token: Bytes,
    value: integer,
    sequence_number: integer,
    retire_prior_to: integer,
    connection_id: Bytes,
    reset_token: Bytes,
    path_data: Bytes,
}

record TlsQUICPreferredAddress {
    ipv4: Bytes,
    ipv4_port: integer,
    ipv6: Bytes,
    ipv6_port: integer,
    connection_id: Bytes,
    stateless_reset_token: Bytes,
}

record TlsQUICTransportParameters {
    original_destination_connection_id: Option<Bytes>,
    max_idle_timeout: Option<integer>,
    stateless_reset_token: Option<Bytes>,
    max_udp_payload_size: Option<integer>,
    initial_max_data: Option<integer>,
    initial_max_stream_data_bidi_local: Option<integer>,
    initial_max_stream_data_bidi_remote: Option<integer>,
    initial_max_stream_data_uni: Option<integer>,
    initial_max_streams_bidi: Option<integer>,
    initial_max_streams_uni: Option<integer>,
    ack_delay_exponent: Option<integer>,
    max_ack_delay: Option<integer>,
    disable_active_migration: boolean,
    preferred_address: Option<TlsQUICPreferredAddress>,
    active_connection_id_limit: Option<integer>,
    initial_source_connection_id: Option<Bytes>,
    retry_source_connection_id: Option<Bytes>,
}

// ------------------------------------------------------------ wire errors

function tls_quic_wire_error(message: string) -> Error {
    return tls.protocol_error("quic: " + message)
}

// ------------------------------------------------- variable-length integers

function tls_quic_varint_length(value: integer) -> integer {
    if value < 0 or value > TLS_QUIC_VARINT_MAX then {
        return 0
    }
    if value < 64 then {
        return 1
    }
    if value < 16384 then {
        return 2
    }
    if value < 1073741824 then {
        return 4
    }
    return 8
}

function tls_quic_varint_encode_into(out: Bytes, value: integer) -> Result<unit, Error> {
    if value < 0 or value > TLS_QUIC_VARINT_MAX then {
        return Result.error(problem: tls_quic_wire_error("varint out of range"))
    }
    if value < 64 then {
        bytes.append(out, value)
    } else if value < 16384 then {
        bytes.append(out, 0x40 | ((value >> 8) & 0x3f))
        bytes.append(out, value & 255)
    } else if value < 1073741824 then {
        bytes.append(out, 0x80 | ((value >> 24) & 0x3f))
        bytes.append(out, (value >> 16) & 255)
        bytes.append(out, (value >> 8) & 255)
        bytes.append(out, value & 255)
    } else {
        bytes.append(out, 0xc0 | ((value >> 56) & 0x3f))
        bytes.append(out, (value >> 48) & 255)
        bytes.append(out, (value >> 40) & 255)
        bytes.append(out, (value >> 32) & 255)
        bytes.append(out, (value >> 24) & 255)
        bytes.append(out, (value >> 16) & 255)
        bytes.append(out, (value >> 8) & 255)
        bytes.append(out, value & 255)
    }
    return Result.ok(value: ())
}

function tls_quic_varint_encode(value: integer) -> Result<Bytes, Error> {
    let out = bytes.new()
    let result = tls_quic_varint_encode_into(out, value)
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    return Result.ok(value: out)
}

function tls_quic_varint_decode_at(data: Bytes, offset: integer) -> Result<TlsQUICVarInt, Error> {
    if offset < 0 or offset >= bytes.length(data) then {
        return Result.error(problem: tls_quic_wire_error("truncated varint"))
    }
    let first = _runtime_bytes_get(data, offset) & 255
    let prefix = (first >> 6) & 3
    let mutable length = 1
    if prefix == 1 then {
        length = 2
    } else if prefix == 2 then {
        length = 4
    } else if prefix == 3 then {
        length = 8
    }
    if offset + length > bytes.length(data) then {
        return Result.error(problem: tls_quic_wire_error("truncated varint"))
    }
    let mutable value = first & 0x3f
    if length == 2 then {
        let b1 = _runtime_bytes_get(data, offset + 1) & 255
        value = (value << 8) | b1
        if value < 64 then {
            return Result.error(problem: tls_quic_wire_error("non-minimal varint"))
        }
    } else if length == 4 then {
        let b1 = _runtime_bytes_get(data, offset + 1) & 255
        let b2 = _runtime_bytes_get(data, offset + 2) & 255
        let b3 = _runtime_bytes_get(data, offset + 3) & 255
        value = (value << 24) | (b1 << 16) | (b2 << 8) | b3
        if value < 16384 then {
            return Result.error(problem: tls_quic_wire_error("non-minimal varint"))
        }
    } else if length == 8 then {
        let b1 = _runtime_bytes_get(data, offset + 1) & 255
        let b2 = _runtime_bytes_get(data, offset + 2) & 255
        let b3 = _runtime_bytes_get(data, offset + 3) & 255
        let b4 = _runtime_bytes_get(data, offset + 4) & 255
        let b5 = _runtime_bytes_get(data, offset + 5) & 255
        let b6 = _runtime_bytes_get(data, offset + 6) & 255
        let b7 = _runtime_bytes_get(data, offset + 7) & 255
        value = (value << 56) | (b1 << 48) | (b2 << 40) | (b3 << 32) | (b4 << 24) | (b5 << 16) | (b6 << 8) | b7
        if value < 1073741824 then {
            return Result.error(problem: tls_quic_wire_error("non-minimal varint"))
        }
    }
    return Result.ok(value: TlsQUICVarInt(value: value, length: length))
}

function tls_quic_varint_decode(data: Bytes) -> Result<TlsQUICVarInt, Error> {
    return tls_quic_varint_decode_at(data, 0)
}

function tls_quic_put_varint(out: Bytes, value: integer) -> boolean {
    let result = tls_quic_varint_encode_into(out, value)
    when result is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

function tls_quic_decode_exact_varint(value: Bytes) -> Result<integer, Error> {
    let decoded = tls_quic_varint_decode_at(value, 0)
    let mutable result_value = 0
    when decoded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => {
            if v.length != bytes.length(value) then {
                return Result.error(problem: tls_quic_wire_error("trailing bytes after varint"))
            }
            result_value = v.value
        }
    }
    return Result.ok(value: result_value)
}

// ------------------------------------------------------------- byte cursor

function tls_quic_cursor_remaining(c: TlsQUICCursor) -> integer {
    return bytes.length(c.data) - c.pos
}

function tls_quic_cursor_read_varint(mutable c: TlsQUICCursor) -> Result<integer, Error> {
    let decoded = tls_quic_varint_decode_at(c.data, c.pos)
    let mutable value = 0
    when decoded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => {
            c.pos += v.length
            value = v.value
        }
    }
    return Result.ok(value: value)
}

function tls_quic_cursor_read_u8(mutable c: TlsQUICCursor) -> Result<integer, Error> {
    if c.pos < 0 or c.pos >= bytes.length(c.data) then {
        return Result.error(problem: tls_quic_wire_error("truncated frame"))
    }
    let value = _runtime_bytes_get(c.data, c.pos) & 255
    c.pos += 1
    return Result.ok(value: value)
}

function tls_quic_cursor_read_bytes(mutable c: TlsQUICCursor, count: integer) -> Result<Bytes, Error> {
    if c.pos < 0 or c.pos > bytes.length(c.data) or count < 0 or count > bytes.length(c.data) - c.pos then {
        return Result.error(problem: tls_quic_wire_error("truncated frame"))
    }
    let result = bytes.slice(c.data, c.pos, c.pos + count)
    c.pos += count
    return Result.ok(value: result)
}

// ------------------------------------------------------------ frame model

function tls_quic_frame_new(kind: integer) -> TlsQUICFrame {
    return TlsQUICFrame(
        kind: kind,
        largest_acknowledged: 0,
        ack_delay: 0,
        ack_first_range: 0,
        ack_ranges: [],
        ecn_ect0_count: 0,
        ecn_ect1_count: 0,
        ecn_ce_count: 0,
        stream_id: 0,
        offset: 0,
        fin: false,
        data: bytes.new(),
        error_code: 0,
        final_size: 0,
        frame_type: 0,
        reason: bytes.new(),
        token: bytes.new(),
        value: 0,
        sequence_number: 0,
        retire_prior_to: 0,
        connection_id: bytes.new(),
        reset_token: bytes.new(),
        path_data: bytes.new())
}

function tls_quic_frame_padding() -> TlsQUICFrame {
    return tls_quic_frame_new(0x00)
}

function tls_quic_frame_ping() -> TlsQUICFrame {
    return tls_quic_frame_new(0x01)
}

function tls_quic_frame_ack(largest: integer, delay: integer, first_range: integer, ranges: [TlsQUICACKRange]) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x02)
    frame.largest_acknowledged = largest
    frame.ack_delay = delay
    frame.ack_first_range = first_range
    frame.ack_ranges = ranges
    return frame
}

function tls_quic_frame_ack_ecn(largest: integer, delay: integer, first_range: integer, ranges: [TlsQUICACKRange], ect0: integer, ect1: integer, ce: integer) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_ack(largest, delay, first_range, ranges)
    frame.kind = 0x03
    frame.ecn_ect0_count = ect0
    frame.ecn_ect1_count = ect1
    frame.ecn_ce_count = ce
    return frame
}

function tls_quic_frame_reset_stream(stream_id: integer, error_code: integer, final_size: integer) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x04)
    frame.stream_id = stream_id
    frame.error_code = error_code
    frame.final_size = final_size
    return frame
}

function tls_quic_frame_stop_sending(stream_id: integer, error_code: integer) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x05)
    frame.stream_id = stream_id
    frame.error_code = error_code
    return frame
}

function tls_quic_frame_crypto(offset: integer, data: Bytes) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x06)
    frame.offset = offset
    frame.data = data
    return frame
}

function tls_quic_frame_new_token(token: Bytes) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x07)
    frame.token = token
    return frame
}

function tls_quic_frame_stream_raw(kind: integer, stream_id: integer, offset: integer, data: Bytes, fin: boolean) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(kind)
    frame.stream_id = stream_id
    frame.offset = offset
    frame.data = data
    frame.fin = fin
    return frame
}

function tls_quic_frame_stream(stream_id: integer, offset: integer, data: Bytes, fin: boolean) -> TlsQUICFrame {
    let mutable kind = 0x08 | 0x02
    if offset > 0 then {
        kind = kind | 0x04
    }
    if fin then {
        kind = kind | 0x01
    }
    return tls_quic_frame_stream_raw(kind, stream_id, offset, data, fin)
}

function tls_quic_frame_max_data(value: integer) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x10)
    frame.value = value
    return frame
}

function tls_quic_frame_max_stream_data(stream_id: integer, value: integer) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x11)
    frame.stream_id = stream_id
    frame.value = value
    return frame
}

function tls_quic_frame_max_streams(value: integer, bidi: boolean) -> TlsQUICFrame {
    let mutable kind = 0x13
    if bidi then { kind = 0x12 }
    let mutable frame = tls_quic_frame_new(kind)
    frame.value = value
    return frame
}

function tls_quic_frame_data_blocked(value: integer) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x14)
    frame.value = value
    return frame
}

function tls_quic_frame_stream_data_blocked(stream_id: integer, value: integer) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x15)
    frame.stream_id = stream_id
    frame.value = value
    return frame
}

function tls_quic_frame_streams_blocked(value: integer, bidi: boolean) -> TlsQUICFrame {
    let mutable kind = 0x17
    if bidi then { kind = 0x16 }
    let mutable frame = tls_quic_frame_new(kind)
    frame.value = value
    return frame
}

function tls_quic_frame_new_connection_id(sequence_number: integer, retire_prior_to: integer, connection_id: Bytes, reset_token: Bytes) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x18)
    frame.sequence_number = sequence_number
    frame.retire_prior_to = retire_prior_to
    frame.connection_id = connection_id
    frame.reset_token = reset_token
    return frame
}

function tls_quic_frame_retire_connection_id(sequence_number: integer) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x19)
    frame.sequence_number = sequence_number
    return frame
}

function tls_quic_frame_path_challenge(data: Bytes) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x1a)
    frame.path_data = data
    return frame
}

function tls_quic_frame_path_response(data: Bytes) -> TlsQUICFrame {
    let mutable frame = tls_quic_frame_new(0x1b)
    frame.path_data = data
    return frame
}

function tls_quic_frame_connection_close(error_code: integer, frame_type: integer, reason: Bytes, is_application: boolean) -> TlsQUICFrame {
    let mutable kind = 0x1c
    if is_application then { kind = 0x1d }
    let mutable frame = tls_quic_frame_new(kind)
    frame.error_code = error_code
    frame.frame_type = frame_type
    frame.reason = reason
    return frame
}

function tls_quic_frame_handshake_done() -> TlsQUICFrame {
    return tls_quic_frame_new(0x1e)
}

// ----------------------------------------------------------- frame encode

function tls_quic_frame_encode(frame: TlsQUICFrame) -> Result<Bytes, Error> {
    let out = bytes.new()
    let kind = frame.kind
    if kind < 0 or kind > 0x1e then {
        return Result.error(problem: tls_quic_wire_error("unknown frame type"))
    }
    if kind == 0x00 or kind == 0x01 or kind == 0x1e then {
        bytes.append(out, kind)
        return Result.ok(value: out)
    }
    if kind == 0x02 or kind == 0x03 then {
        if frame.ack_first_range > frame.largest_acknowledged then {
            return Result.error(problem: tls_quic_wire_error("ACK first range exceeds largest acknowledged"))
        }
        let mutable smallest = frame.largest_acknowledged - frame.ack_first_range
        let mutable i = 0
        while i < frame.ack_ranges.length() {
            let r = frame.ack_ranges[i]
            if r.gap < 0 or r.length < 0 then {
                return Result.error(problem: tls_quic_wire_error("negative ACK range"))
            }
            if smallest < r.gap + 2 then {
                return Result.error(problem: tls_quic_wire_error("invalid ACK range gap"))
            }
            let next_largest = smallest - r.gap - 2
            if r.length > next_largest then {
                return Result.error(problem: tls_quic_wire_error("invalid ACK range length"))
            }
            smallest = next_largest - r.length
            i += 1
        }
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.largest_acknowledged) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        if not tls_quic_put_varint(out, frame.ack_delay) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        if not tls_quic_put_varint(out, frame.ack_ranges.length()) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        if not tls_quic_put_varint(out, frame.ack_first_range) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        let mutable j = 0
        while j < frame.ack_ranges.length() {
            let r = frame.ack_ranges[j]
            if not tls_quic_put_varint(out, r.gap) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
            if not tls_quic_put_varint(out, r.length) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
            j += 1
        }
        if kind == 0x03 then {
            if not tls_quic_put_varint(out, frame.ecn_ect0_count) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
            if not tls_quic_put_varint(out, frame.ecn_ect1_count) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
            if not tls_quic_put_varint(out, frame.ecn_ce_count) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        }
        return Result.ok(value: out)
    }
    if kind == 0x04 then {
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.stream_id) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        if not tls_quic_put_varint(out, frame.error_code) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        if not tls_quic_put_varint(out, frame.final_size) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        return Result.ok(value: out)
    }
    if kind == 0x05 then {
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.stream_id) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        if not tls_quic_put_varint(out, frame.error_code) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        return Result.ok(value: out)
    }
    if kind == 0x06 then {
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.offset) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        if not tls_quic_put_varint(out, bytes.length(frame.data)) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        bytes.append_bytes(out, frame.data)
        return Result.ok(value: out)
    }
    if kind == 0x07 then {
        if bytes.length(frame.token) == 0 then {
            return Result.error(problem: tls_quic_wire_error("empty NEW_TOKEN"))
        }
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, bytes.length(frame.token)) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        bytes.append_bytes(out, frame.token)
        return Result.ok(value: out)
    }
    if kind >= 0x08 and kind <= 0x0f then {
        let flags = kind & 0x07
        let has_offset = (flags & 0x04) != 0
        let has_length = (flags & 0x02) != 0
        let expected_fin = (flags & 0x01) == 1
        if not has_offset and frame.offset != 0 then {
            return Result.error(problem: tls_quic_wire_error("STREAM frame without offset flag has nonzero offset"))
        }
        if frame.fin != expected_fin then {
            return Result.error(problem: tls_quic_wire_error("STREAM fin flag does not match frame type"))
        }
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.stream_id) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        if has_offset then {
            if not tls_quic_put_varint(out, frame.offset) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        }
        if has_length then {
            if not tls_quic_put_varint(out, bytes.length(frame.data)) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        }
        bytes.append_bytes(out, frame.data)
        return Result.ok(value: out)
    }
    if kind == 0x10 then {
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.value) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        return Result.ok(value: out)
    }
    if kind == 0x11 then {
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.stream_id) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        if not tls_quic_put_varint(out, frame.value) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        return Result.ok(value: out)
    }
    if kind == 0x12 or kind == 0x13 then {
        if frame.value < 0 or frame.value > TLS_QUIC_MAX_STREAMS_LIMIT then {
            return Result.error(problem: tls_quic_wire_error("MAX_STREAMS out of range"))
        }
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.value) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        return Result.ok(value: out)
    }
    if kind == 0x14 then {
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.value) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        return Result.ok(value: out)
    }
    if kind == 0x15 then {
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.stream_id) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        if not tls_quic_put_varint(out, frame.value) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        return Result.ok(value: out)
    }
    if kind == 0x16 or kind == 0x17 then {
        if frame.value < 0 or frame.value > TLS_QUIC_MAX_STREAMS_LIMIT then {
            return Result.error(problem: tls_quic_wire_error("STREAMS_BLOCKED out of range"))
        }
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.value) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        return Result.ok(value: out)
    }
    if kind == 0x18 then {
        if frame.retire_prior_to > frame.sequence_number then {
            return Result.error(problem: tls_quic_wire_error("retire_prior_to exceeds sequence_number"))
        }
        let cid_len = bytes.length(frame.connection_id)
        if cid_len < 1 or cid_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
            return Result.error(problem: tls_quic_wire_error("invalid NEW_CONNECTION_ID length"))
        }
        if bytes.length(frame.reset_token) != TLS_QUIC_STATELESS_RESET_TOKEN_LENGTH then {
            return Result.error(problem: tls_quic_wire_error("invalid stateless reset token length"))
        }
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.sequence_number) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        if not tls_quic_put_varint(out, frame.retire_prior_to) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        bytes.append(out, cid_len)
        bytes.append_bytes(out, frame.connection_id)
        bytes.append_bytes(out, frame.reset_token)
        return Result.ok(value: out)
    }
    if kind == 0x19 then {
        bytes.append(out, kind)
        if not tls_quic_put_varint(out, frame.sequence_number) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
        return Result.ok(value: out)
    }
    if kind == 0x1a or kind == 0x1b then {
        if bytes.length(frame.path_data) != TLS_QUIC_PATH_DATA_LENGTH then {
            return Result.error(problem: tls_quic_wire_error("invalid PATH_CHALLENGE/PATH_RESPONSE data length"))
        }
        bytes.append(out, kind)
        bytes.append_bytes(out, frame.path_data)
        return Result.ok(value: out)
    }
    // kind 0x1c or 0x1d: CONNECTION_CLOSE
    if bytes.length(frame.reason) > TLS_QUIC_MAX_REASON_LENGTH then {
        return Result.error(problem: tls_quic_wire_error("CONNECTION_CLOSE reason too long"))
    }
    bytes.append(out, kind)
    if not tls_quic_put_varint(out, frame.error_code) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
    if kind == 0x1c then {
        if not tls_quic_put_varint(out, frame.frame_type) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
    }
    if not tls_quic_put_varint(out, bytes.length(frame.reason)) then { return Result.error(problem: tls_quic_wire_error("varint out of range")) }
    bytes.append_bytes(out, frame.reason)
    return Result.ok(value: out)
}

// ------------------------------------------------------------ frame parse

function tls_quic_frame_parse_at(data: Bytes, offset: integer) -> Result<TlsQUICFrameParse, Error> {
    if offset < 0 or offset > bytes.length(data) then {
        return Result.error(problem: tls_quic_wire_error("frame offset out of bounds"))
    }
    let mutable c = TlsQUICCursor(data: data, pos: offset)
    let kind_result = tls_quic_cursor_read_varint(c)
    let mutable kind = 0
    when kind_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { kind = v }
    }
    if kind < 0 or kind > 0x1e then {
        return Result.error(problem: tls_quic_wire_error("unknown frame type"))
    }
    let mutable frame = tls_quic_frame_new(kind)
    if kind == 0x00 or kind == 0x01 or kind == 0x1e then {
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    if kind == 0x02 or kind == 0x03 then {
        let largest_res = tls_quic_cursor_read_varint(c)
        when largest_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.largest_acknowledged = v }
        }
        let delay_res = tls_quic_cursor_read_varint(c)
        when delay_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.ack_delay = v }
        }
        let count_res = tls_quic_cursor_read_varint(c)
        let mutable range_count = 0
        when count_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { range_count = v }
        }
        let first_res = tls_quic_cursor_read_varint(c)
        when first_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.ack_first_range = v }
        }
        if frame.ack_first_range > frame.largest_acknowledged then {
            return Result.error(problem: tls_quic_wire_error("ACK first range exceeds largest acknowledged"))
        }
        if range_count > bytes.length(data) then {
            return Result.error(problem: tls_quic_wire_error("ACK range count exceeds packet size"))
        }
        let mutable i = 0
        while i < range_count {
            let gap_res = tls_quic_cursor_read_varint(c)
            let mutable gap_value = 0
            when gap_res is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { gap_value = v }
            }
            let len_res = tls_quic_cursor_read_varint(c)
            let mutable len_value = 0
            when len_res is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { len_value = v }
            }
            let mutable ranges = frame.ack_ranges
            ranges.push(TlsQUICACKRange(gap: gap_value, length: len_value))
            frame.ack_ranges = ranges
            i += 1
        }
        let mutable smallest = frame.largest_acknowledged - frame.ack_first_range
        let mutable j = 0
        while j < frame.ack_ranges.length() {
            let r = frame.ack_ranges[j]
            if smallest < r.gap + 2 then {
                return Result.error(problem: tls_quic_wire_error("invalid ACK range gap"))
            }
            let next_largest = smallest - r.gap - 2
            if r.length > next_largest then {
                return Result.error(problem: tls_quic_wire_error("invalid ACK range length"))
            }
            smallest = next_largest - r.length
            j += 1
        }
        if kind == 0x03 then {
            let ect0_res = tls_quic_cursor_read_varint(c)
            when ect0_res is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { frame.ecn_ect0_count = v }
            }
            let ect1_res = tls_quic_cursor_read_varint(c)
            when ect1_res is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { frame.ecn_ect1_count = v }
            }
            let ce_res = tls_quic_cursor_read_varint(c)
            when ce_res is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { frame.ecn_ce_count = v }
            }
        }
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    if kind == 0x04 or kind == 0x05 then {
        let stream_res = tls_quic_cursor_read_varint(c)
        when stream_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.stream_id = v }
        }
        let err_res = tls_quic_cursor_read_varint(c)
        when err_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.error_code = v }
        }
        if kind == 0x04 then {
            let size_res = tls_quic_cursor_read_varint(c)
            when size_res is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { frame.final_size = v }
            }
        }
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    if kind == 0x06 then {
        let offset_res = tls_quic_cursor_read_varint(c)
        when offset_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.offset = v }
        }
        let len_res = tls_quic_cursor_read_varint(c)
        let mutable data_len = 0
        when len_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { data_len = v }
        }
        let data_res = tls_quic_cursor_read_bytes(c, data_len)
        when data_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.data = v }
        }
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    if kind == 0x07 then {
        let len_res = tls_quic_cursor_read_varint(c)
        let mutable token_len = 0
        when len_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { token_len = v }
        }
        if token_len == 0 then {
            return Result.error(problem: tls_quic_wire_error("empty NEW_TOKEN"))
        }
        let token_res = tls_quic_cursor_read_bytes(c, token_len)
        when token_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.token = v }
        }
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    if kind >= 0x08 and kind <= 0x0f then {
        let stream_res = tls_quic_cursor_read_varint(c)
        when stream_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.stream_id = v }
        }
        if (kind & 0x04) != 0 then {
            let offset_res = tls_quic_cursor_read_varint(c)
            when offset_res is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { frame.offset = v }
            }
        }
        if (kind & 0x02) != 0 then {
            let len_res = tls_quic_cursor_read_varint(c)
            let mutable data_len = 0
            when len_res is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { data_len = v }
            }
            let data_res = tls_quic_cursor_read_bytes(c, data_len)
            when data_res is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { frame.data = v }
            }
        } else {
            let data_res = tls_quic_cursor_read_bytes(c, tls_quic_cursor_remaining(c))
            when data_res is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { frame.data = v }
            }
        }
        frame.fin = (kind & 0x01) == 1
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    if kind == 0x10 or kind == 0x14 then {
        let value_res = tls_quic_cursor_read_varint(c)
        when value_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.value = v }
        }
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    if kind == 0x11 or kind == 0x15 then {
        let stream_res = tls_quic_cursor_read_varint(c)
        when stream_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.stream_id = v }
        }
        let value_res = tls_quic_cursor_read_varint(c)
        when value_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.value = v }
        }
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    if kind == 0x12 or kind == 0x13 or kind == 0x16 or kind == 0x17 then {
        let value_res = tls_quic_cursor_read_varint(c)
        when value_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.value = v }
        }
        if frame.value > TLS_QUIC_MAX_STREAMS_LIMIT then {
            return Result.error(problem: tls_quic_wire_error("stream limit exceeds 2^60"))
        }
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    if kind == 0x18 then {
        let seq_res = tls_quic_cursor_read_varint(c)
        when seq_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.sequence_number = v }
        }
        let retire_res = tls_quic_cursor_read_varint(c)
        when retire_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.retire_prior_to = v }
        }
        if frame.retire_prior_to > frame.sequence_number then {
            return Result.error(problem: tls_quic_wire_error("retire_prior_to exceeds sequence_number"))
        }
        let cid_len_res = tls_quic_cursor_read_u8(c)
        let mutable cid_len = 0
        when cid_len_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { cid_len = v }
        }
        if cid_len < 1 or cid_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
            return Result.error(problem: tls_quic_wire_error("invalid NEW_CONNECTION_ID length"))
        }
        let cid_res = tls_quic_cursor_read_bytes(c, cid_len)
        when cid_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.connection_id = v }
        }
        let token_res = tls_quic_cursor_read_bytes(c, TLS_QUIC_STATELESS_RESET_TOKEN_LENGTH)
        when token_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.reset_token = v }
        }
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    if kind == 0x19 then {
        let seq_res = tls_quic_cursor_read_varint(c)
        when seq_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.sequence_number = v }
        }
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    if kind == 0x1a or kind == 0x1b then {
        let data_res = tls_quic_cursor_read_bytes(c, TLS_QUIC_PATH_DATA_LENGTH)
        when data_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.path_data = v }
        }
        return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
    }
    // kind 0x1c or 0x1d: CONNECTION_CLOSE
    let err_res = tls_quic_cursor_read_varint(c)
    when err_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { frame.error_code = v }
    }
    if kind == 0x1c then {
        let ftype_res = tls_quic_cursor_read_varint(c)
        when ftype_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { frame.frame_type = v }
        }
    }
    let reason_len_res = tls_quic_cursor_read_varint(c)
    let mutable reason_len = 0
    when reason_len_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { reason_len = v }
    }
    if reason_len > TLS_QUIC_MAX_REASON_LENGTH then {
        return Result.error(problem: tls_quic_wire_error("CONNECTION_CLOSE reason too long"))
    }
    let reason_res = tls_quic_cursor_read_bytes(c, reason_len)
    when reason_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { frame.reason = v }
    }
    return Result.ok(value: TlsQUICFrameParse(frame: frame, length: c.pos - offset))
}

function tls_quic_frame_parse(data: Bytes) -> Result<TlsQUICFrame, Error> {
    let parsed = tls_quic_frame_parse_at(data, 0)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: p) => {
            if p.length != bytes.length(data) then {
                return Result.error(problem: tls_quic_wire_error("trailing bytes after frame"))
            }
            return Result.ok(value: p.frame)
        }
    }
    return Result.error(problem: tls_quic_wire_error("frame parse failed"))
}

function tls_quic_frames_parse(data: Bytes) -> Result<[TlsQUICFrame], Error> {
    let mutable frames: [TlsQUICFrame] = []
    let mutable pos = 0
    while pos < bytes.length(data) {
        let parsed = tls_quic_frame_parse_at(data, pos)
        when parsed is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: p) => {
                if p.length <= 0 then {
                    return Result.error(problem: tls_quic_wire_error("empty frame"))
                }
                frames.push(p.frame)
                pos += p.length
            }
        }
    }
    return Result.ok(value: frames)
}

// ---------------------------------------------- transport parameters (RFC 9000)

function tls_quic_option_present<T>(value: Option<T>) -> boolean {
    when value is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
    return false
}

function tls_quic_transport_parameters_new() -> TlsQUICTransportParameters {
    return TlsQUICTransportParameters(
        original_destination_connection_id: Option.none,
        max_idle_timeout: Option.none,
        stateless_reset_token: Option.none,
        max_udp_payload_size: Option.none,
        initial_max_data: Option.none,
        initial_max_stream_data_bidi_local: Option.none,
        initial_max_stream_data_bidi_remote: Option.none,
        initial_max_stream_data_uni: Option.none,
        initial_max_streams_bidi: Option.none,
        initial_max_streams_uni: Option.none,
        ack_delay_exponent: Option.none,
        max_ack_delay: Option.none,
        disable_active_migration: false,
        preferred_address: Option.none,
        active_connection_id_limit: Option.none,
        initial_source_connection_id: Option.none,
        retry_source_connection_id: Option.none)
}

function tls_quic_write_parameter(out: Bytes, id: integer, value: Bytes) -> boolean {
    if not tls_quic_put_varint(out, id) then { return false }
    if not tls_quic_put_varint(out, bytes.length(value)) then { return false }
    bytes.append_bytes(out, value)
    return true
}

function tls_quic_write_varint_parameter(out: Bytes, id: integer, value: integer) -> boolean {
    let encoded = bytes.new()
    if not tls_quic_put_varint(encoded, value) then { return false }
    return tls_quic_write_parameter(out, id, encoded)
}

function tls_quic_encode_preferred_address(pa: TlsQUICPreferredAddress) -> Result<Bytes, Error> {
    if bytes.length(pa.ipv4) != 4 then {
        return Result.error(problem: tls_quic_wire_error("preferred_address IPv4 must be 4 bytes"))
    }
    if pa.ipv4_port < 0 or pa.ipv4_port > 65535 then {
        return Result.error(problem: tls_quic_wire_error("preferred_address IPv4 port out of range"))
    }
    if bytes.length(pa.ipv6) != 16 then {
        return Result.error(problem: tls_quic_wire_error("preferred_address IPv6 must be 16 bytes"))
    }
    if pa.ipv6_port < 0 or pa.ipv6_port > 65535 then {
        return Result.error(problem: tls_quic_wire_error("preferred_address IPv6 port out of range"))
    }
    if bytes.length(pa.connection_id) > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
        return Result.error(problem: tls_quic_wire_error("preferred_address connection ID too long"))
    }
    if bytes.length(pa.stateless_reset_token) != TLS_QUIC_STATELESS_RESET_TOKEN_LENGTH then {
        return Result.error(problem: tls_quic_wire_error("preferred_address stateless reset token must be 16 bytes"))
    }
    let out = bytes.new()
    bytes.append_bytes(out, pa.ipv4)
    tls_quic_append_u16(out, pa.ipv4_port)
    bytes.append_bytes(out, pa.ipv6)
    tls_quic_append_u16(out, pa.ipv6_port)
    bytes.append(out, bytes.length(pa.connection_id))
    bytes.append_bytes(out, pa.connection_id)
    bytes.append_bytes(out, pa.stateless_reset_token)
    return Result.ok(value: out)
}

function tls_quic_decode_preferred_address(data: Bytes) -> Result<TlsQUICPreferredAddress, Error> {
    if bytes.length(data) < 41 then {
        return Result.error(problem: tls_quic_wire_error("truncated preferred_address"))
    }
    let ipv4 = bytes.slice(data, 0, 4)
    let ipv4_port = tls_quic_read_u16(data, 4)
    let ipv6 = bytes.slice(data, 6, 22)
    let ipv6_port = tls_quic_read_u16(data, 22)
    let cid_len = _runtime_bytes_get(data, 24) & 255
    if cid_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
        return Result.error(problem: tls_quic_wire_error("preferred_address connection ID too long"))
    }
    if 25 + cid_len + TLS_QUIC_STATELESS_RESET_TOKEN_LENGTH != bytes.length(data) then {
        return Result.error(problem: tls_quic_wire_error("malformed preferred_address length"))
    }
    let connection_id = bytes.slice(data, 25, 25 + cid_len)
    let token = bytes.slice(data, 25 + cid_len, 25 + cid_len + TLS_QUIC_STATELESS_RESET_TOKEN_LENGTH)
    return Result.ok(value: TlsQUICPreferredAddress(
        ipv4: ipv4,
        ipv4_port: ipv4_port,
        ipv6: ipv6,
        ipv6_port: ipv6_port,
        connection_id: connection_id,
        stateless_reset_token: token))
}

function tls_quic_encode_transport_parameters(params: TlsQUICTransportParameters) -> Result<Bytes, Error> {
    let out = bytes.new()
    when params.original_destination_connection_id is {
        Option.some(value: v) => {
            if bytes.length(v) > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
                return Result.error(problem: tls_quic_wire_error("original_destination_connection_id too long"))
            }
            if not tls_quic_write_parameter(out, 0x00, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid original_destination_connection_id"))
            }
        }
        Option.none => { }
    }
    when params.max_idle_timeout is {
        Option.some(value: v) => {
            if not tls_quic_write_varint_parameter(out, 0x01, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid max_idle_timeout"))
            }
        }
        Option.none => { }
    }
    when params.stateless_reset_token is {
        Option.some(value: v) => {
            if bytes.length(v) != TLS_QUIC_STATELESS_RESET_TOKEN_LENGTH then {
                return Result.error(problem: tls_quic_wire_error("stateless_reset_token must be 16 bytes"))
            }
            if not tls_quic_write_parameter(out, 0x02, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid stateless_reset_token"))
            }
        }
        Option.none => { }
    }
    when params.max_udp_payload_size is {
        Option.some(value: v) => {
            if v < TLS_QUIC_MIN_MAX_UDP_PAYLOAD_SIZE then {
                return Result.error(problem: tls_quic_wire_error("max_udp_payload_size below 1200"))
            }
            if not tls_quic_write_varint_parameter(out, 0x03, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid max_udp_payload_size"))
            }
        }
        Option.none => { }
    }
    when params.initial_max_data is {
        Option.some(value: v) => {
            if not tls_quic_write_varint_parameter(out, 0x04, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid initial_max_data"))
            }
        }
        Option.none => { }
    }
    when params.initial_max_stream_data_bidi_local is {
        Option.some(value: v) => {
            if not tls_quic_write_varint_parameter(out, 0x05, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid initial_max_stream_data_bidi_local"))
            }
        }
        Option.none => { }
    }
    when params.initial_max_stream_data_bidi_remote is {
        Option.some(value: v) => {
            if not tls_quic_write_varint_parameter(out, 0x06, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid initial_max_stream_data_bidi_remote"))
            }
        }
        Option.none => { }
    }
    when params.initial_max_stream_data_uni is {
        Option.some(value: v) => {
            if not tls_quic_write_varint_parameter(out, 0x07, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid initial_max_stream_data_uni"))
            }
        }
        Option.none => { }
    }
    when params.initial_max_streams_bidi is {
        Option.some(value: v) => {
            if v < 0 or v > TLS_QUIC_MAX_STREAMS_LIMIT then {
                return Result.error(problem: tls_quic_wire_error("initial_max_streams_bidi exceeds 2^60"))
            }
            if not tls_quic_write_varint_parameter(out, 0x08, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid initial_max_streams_bidi"))
            }
        }
        Option.none => { }
    }
    when params.initial_max_streams_uni is {
        Option.some(value: v) => {
            if v < 0 or v > TLS_QUIC_MAX_STREAMS_LIMIT then {
                return Result.error(problem: tls_quic_wire_error("initial_max_streams_uni exceeds 2^60"))
            }
            if not tls_quic_write_varint_parameter(out, 0x09, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid initial_max_streams_uni"))
            }
        }
        Option.none => { }
    }
    when params.ack_delay_exponent is {
        Option.some(value: v) => {
            if v < 0 or v > TLS_QUIC_MAX_ACK_DELAY_EXPONENT then {
                return Result.error(problem: tls_quic_wire_error("ack_delay_exponent exceeds 20"))
            }
            if not tls_quic_write_varint_parameter(out, 0x0a, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid ack_delay_exponent"))
            }
        }
        Option.none => { }
    }
    when params.max_ack_delay is {
        Option.some(value: v) => {
            if v < 0 or v > TLS_QUIC_MAX_ACK_DELAY then {
                return Result.error(problem: tls_quic_wire_error("max_ack_delay exceeds 16383"))
            }
            if not tls_quic_write_varint_parameter(out, 0x0b, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid max_ack_delay"))
            }
        }
        Option.none => { }
    }
    if params.disable_active_migration then {
        if not tls_quic_write_parameter(out, 0x0c, bytes.new()) then {
            return Result.error(problem: tls_quic_wire_error("invalid disable_active_migration"))
        }
    }
    when params.preferred_address is {
        Option.some(value: pa) => {
            let encoded = tls_quic_encode_preferred_address(pa)
            let mutable pa_bytes = bytes.new()
            when encoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { pa_bytes = v }
            }
            if not tls_quic_write_parameter(out, 0x0d, pa_bytes) then {
                return Result.error(problem: tls_quic_wire_error("invalid preferred_address"))
            }
        }
        Option.none => { }
    }
    when params.active_connection_id_limit is {
        Option.some(value: v) => {
            if v < 2 then {
                return Result.error(problem: tls_quic_wire_error("active_connection_id_limit below 2"))
            }
            if not tls_quic_write_varint_parameter(out, 0x0e, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid active_connection_id_limit"))
            }
        }
        Option.none => { }
    }
    when params.initial_source_connection_id is {
        Option.some(value: v) => {
            if bytes.length(v) > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
                return Result.error(problem: tls_quic_wire_error("initial_source_connection_id too long"))
            }
            if not tls_quic_write_parameter(out, 0x0f, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid initial_source_connection_id"))
            }
        }
        Option.none => { }
    }
    when params.retry_source_connection_id is {
        Option.some(value: v) => {
            if bytes.length(v) > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
                return Result.error(problem: tls_quic_wire_error("retry_source_connection_id too long"))
            }
            if not tls_quic_write_parameter(out, 0x10, v) then {
                return Result.error(problem: tls_quic_wire_error("invalid retry_source_connection_id"))
            }
        }
        Option.none => { }
    }
    return Result.ok(value: out)
}

function tls_quic_decode_transport_parameters(data: Bytes) -> Result<TlsQUICTransportParameters, Error> {
    let mutable params = tls_quic_transport_parameters_new()
    let mutable c = TlsQUICCursor(data: data, pos: 0)
    let mutable has_last = false
    let mutable last_id = 0
    while c.pos < bytes.length(data) {
        let id_res = tls_quic_cursor_read_varint(c)
        let mutable id = 0
        when id_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { id = v }
        }
        if has_last then {
            if id == last_id then {
                return Result.error(problem: tls_quic_wire_error("duplicate transport parameter"))
            }
            if id < last_id then {
                return Result.error(problem: tls_quic_wire_error("transport parameters out of order"))
            }
        }
        let len_res = tls_quic_cursor_read_varint(c)
        let mutable param_len = 0
        when len_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { param_len = v }
        }
        if param_len < 0 or param_len > bytes.length(data) - c.pos then {
            return Result.error(problem: tls_quic_wire_error("truncated transport parameter"))
        }
        let value_res = tls_quic_cursor_read_bytes(c, param_len)
        let mutable value = bytes.new()
        when value_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => { value = v }
        }
        if id == 0x00 then {
            if param_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
                return Result.error(problem: tls_quic_wire_error("original_destination_connection_id too long"))
            }
            params.original_destination_connection_id = Option.some(value: value)
        } else if id == 0x01 then {
            let decoded = tls_quic_decode_exact_varint(value)
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { params.max_idle_timeout = Option.some(value: v) }
            }
        } else if id == 0x02 then {
            if param_len != TLS_QUIC_STATELESS_RESET_TOKEN_LENGTH then {
                return Result.error(problem: tls_quic_wire_error("stateless_reset_token must be 16 bytes"))
            }
            params.stateless_reset_token = Option.some(value: value)
        } else if id == 0x03 then {
            let decoded = tls_quic_decode_exact_varint(value)
            let mutable v = 0
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: decoded_value) => { v = decoded_value }
            }
            if v < TLS_QUIC_MIN_MAX_UDP_PAYLOAD_SIZE then {
                return Result.error(problem: tls_quic_wire_error("max_udp_payload_size below 1200"))
            }
            params.max_udp_payload_size = Option.some(value: v)
        } else if id == 0x04 then {
            let decoded = tls_quic_decode_exact_varint(value)
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { params.initial_max_data = Option.some(value: v) }
            }
        } else if id == 0x05 then {
            let decoded = tls_quic_decode_exact_varint(value)
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { params.initial_max_stream_data_bidi_local = Option.some(value: v) }
            }
        } else if id == 0x06 then {
            let decoded = tls_quic_decode_exact_varint(value)
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { params.initial_max_stream_data_bidi_remote = Option.some(value: v) }
            }
        } else if id == 0x07 then {
            let decoded = tls_quic_decode_exact_varint(value)
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { params.initial_max_stream_data_uni = Option.some(value: v) }
            }
        } else if id == 0x08 then {
            let decoded = tls_quic_decode_exact_varint(value)
            let mutable v = 0
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: decoded_value) => { v = decoded_value }
            }
            if v > TLS_QUIC_MAX_STREAMS_LIMIT then {
                return Result.error(problem: tls_quic_wire_error("initial_max_streams_bidi exceeds 2^60"))
            }
            params.initial_max_streams_bidi = Option.some(value: v)
        } else if id == 0x09 then {
            let decoded = tls_quic_decode_exact_varint(value)
            let mutable v = 0
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: decoded_value) => { v = decoded_value }
            }
            if v > TLS_QUIC_MAX_STREAMS_LIMIT then {
                return Result.error(problem: tls_quic_wire_error("initial_max_streams_uni exceeds 2^60"))
            }
            params.initial_max_streams_uni = Option.some(value: v)
        } else if id == 0x0a then {
            let decoded = tls_quic_decode_exact_varint(value)
            let mutable v = 0
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: decoded_value) => { v = decoded_value }
            }
            if v > TLS_QUIC_MAX_ACK_DELAY_EXPONENT then {
                return Result.error(problem: tls_quic_wire_error("ack_delay_exponent exceeds 20"))
            }
            params.ack_delay_exponent = Option.some(value: v)
        } else if id == 0x0b then {
            let decoded = tls_quic_decode_exact_varint(value)
            let mutable v = 0
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: decoded_value) => { v = decoded_value }
            }
            if v > TLS_QUIC_MAX_ACK_DELAY then {
                return Result.error(problem: tls_quic_wire_error("max_ack_delay exceeds 16383"))
            }
            params.max_ack_delay = Option.some(value: v)
        } else if id == 0x0c then {
            if param_len != 0 then {
                return Result.error(problem: tls_quic_wire_error("disable_active_migration must be empty"))
            }
            params.disable_active_migration = true
        } else if id == 0x0d then {
            let decoded = tls_quic_decode_preferred_address(value)
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pa) => { params.preferred_address = Option.some(value: pa) }
            }
        } else if id == 0x0e then {
            let decoded = tls_quic_decode_exact_varint(value)
            let mutable v = 0
            when decoded is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: decoded_value) => { v = decoded_value }
            }
            if v < 2 then {
                return Result.error(problem: tls_quic_wire_error("active_connection_id_limit below 2"))
            }
            params.active_connection_id_limit = Option.some(value: v)
        } else if id == 0x0f then {
            if param_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
                return Result.error(problem: tls_quic_wire_error("initial_source_connection_id too long"))
            }
            params.initial_source_connection_id = Option.some(value: value)
        } else if id == 0x10 then {
            if param_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
                return Result.error(problem: tls_quic_wire_error("retry_source_connection_id too long"))
            }
            params.retry_source_connection_id = Option.some(value: value)
        }
        last_id = id
        has_last = true
    }
    return Result.ok(value: params)
}

function tls_quic_transport_parameters_validate(params: TlsQUICTransportParameters, peer_is_client: boolean) -> Result<unit, Error> {
    let checked = tls_quic_encode_transport_parameters(params)
    when checked is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if not tls_quic_option_present(params.initial_source_connection_id) then {
        return Result.error(problem: tls_quic_wire_error("missing initial_source_connection_id"))
    }
    if peer_is_client then {
        if tls_quic_option_present(params.original_destination_connection_id) then {
            return Result.error(problem: tls_quic_wire_error("client sent original_destination_connection_id"))
        }
        if tls_quic_option_present(params.stateless_reset_token) then {
            return Result.error(problem: tls_quic_wire_error("client sent stateless_reset_token"))
        }
        if tls_quic_option_present(params.preferred_address) then {
            return Result.error(problem: tls_quic_wire_error("client sent preferred_address"))
        }
        if tls_quic_option_present(params.retry_source_connection_id) then {
            return Result.error(problem: tls_quic_wire_error("client sent retry_source_connection_id"))
        }
    } else {
        if not tls_quic_option_present(params.original_destination_connection_id) then {
            return Result.error(problem: tls_quic_wire_error("server omitted original_destination_connection_id"))
        }
    }
    return Result.ok(value: ())
}

function tls_quic_build_client_hello_quic(config: TlsConfig, client_random: Bytes, public_key: Bytes, params: TlsQUICTransportParameters) -> Result<Bytes, Error> {
    let encoded = tls_quic_encode_transport_parameters(params)
    let mutable encoded_bytes = bytes.new()
    when encoded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { encoded_bytes = v }
    }
    return Result.ok(value: tls.build_client_hello_quic(config, client_random, public_key, encoded_bytes))
}

function tls_quic_quic_conn_set_transport_parameters_from_struct(mutable q: TlsQUICConn, params: TlsQUICTransportParameters) -> Result<unit, Error> {
    let encoded = tls_quic_encode_transport_parameters(params)
    let mutable encoded_bytes = bytes.new()
    when encoded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { encoded_bytes = v }
    }
    tls_quic_quic_conn_set_transport_parameters(q, encoded_bytes)
    return Result.ok(value: ())
}

function tls_quic_quic_conn_peer_transport_parameters(q: TlsQUICConn) -> Result<TlsQUICTransportParameters, Error> {
    if not q.peer_transport_params_received then {
        return Result.error(problem: tls_quic_wire_error("peer transport parameters not received"))
    }
    return tls_quic_decode_transport_parameters(q.peer_transport_params)
}

// ============================================================================
// RFC 9001 packet protection
//
// Packet number encoding/decoding (Section 5.1 / Appendix A), nonce
// construction (Section 5.3), key/IV/header-protection derivation and Initial
// secrets (Section 5.1-5.2), AEAD payload protection (Section 5.3), header
// protection for long and short headers (Section 5.4), key phase updates and
// the Retry integrity tag (Section 5.8).
// ============================================================================

constant TLS_QUIC_VERSION_1 = 1
constant TLS_QUIC_MAX_PACKET_NUMBER = 4611686018427387903
constant TLS_QUIC_TAG_LENGTH = 16
constant TLS_QUIC_HEADER_PROTECTION_SAMPLE_LENGTH = 16
constant TLS_QUIC_IV_LENGTH = 12
constant TLS_QUIC_MIN_INITIAL_DCID_LENGTH = 8
constant TLS_QUIC_SHORT_HEADER_PACKET_TYPE = -1
constant TLS_QUIC_PACKET_TYPE_INITIAL = 0
constant TLS_QUIC_PACKET_TYPE_EARLY_DATA = 1
constant TLS_QUIC_PACKET_TYPE_HANDSHAKE = 2
constant TLS_QUIC_PACKET_TYPE_RETRY = 3

record TlsQUICTrafficKeys {
    suite: integer,
    secret: Bytes,
    key: Bytes,
    iv: Bytes,
    hp: Bytes,
    key_phase: boolean,
}

record TlsQUICInitialSecrets {
    initial_secret: Bytes,
    client_secret: Bytes,
    server_secret: Bytes,
}

record TlsQUICHeaderProtectionRemoval {
    packet: Bytes,
    first_byte: integer,
    pn_offset: integer,
    pn_length: integer,
    packet_number_bytes: Bytes,
    key_phase: boolean,
    reserved_bits: integer,
}

record TlsQUICPacketHeader {
    is_long: boolean,
    packet_type: integer,
    version: integer,
    dcid: Bytes,
    scid: Bytes,
    token: Bytes,
    pn_offset: integer,
    payload_length: integer,
    first_byte: integer,
}

record TlsQUICDecryptedPacket {
    is_long: boolean,
    packet_type: integer,
    version: integer,
    dcid: Bytes,
    scid: Bytes,
    token: Bytes,
    packet_number: integer,
    packet_number_length: integer,
    key_phase: boolean,
    header_length: integer,
    header: Bytes,
    payload: Bytes,
}

// -------------------------------------------------------------- error helpers

function tls_quic_protection_input_error(message: string) -> Error {
    return tls.error("quic: " + message)
}

function tls_quic_protection_error(message: string) -> Error {
    return tls.protocol_error("quic: " + message)
}

// -------------------------------------------------------------- static bytes

function tls_quic_bytes_from_ints(values: [integer]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < values.length() {
        bytes.append(out, values[i] & 255)
        i += 1
    }
    return out
}

function tls_quic_initial_salt() -> Bytes {
    return tls_quic_bytes_from_ints([
        0x38, 0x76, 0x2c, 0xf7, 0xf5, 0x59, 0x34, 0xb3, 0x4d, 0x17,
        0x9a, 0xe6, 0xa4, 0xc8, 0x0c, 0xad, 0xcc, 0xbb, 0x7f, 0x0a])
}

function tls_quic_retry_key() -> Bytes {
    return tls_quic_bytes_from_ints([
        0xbe, 0x0c, 0x69, 0x0b, 0x9f, 0x66, 0x57, 0x5a,
        0x1d, 0x76, 0x6b, 0x54, 0xe3, 0x68, 0xc8, 0x4e])
}

function tls_quic_retry_nonce() -> Bytes {
    return tls_quic_bytes_from_ints([
        0x46, 0x15, 0x99, 0xd3, 0x5d, 0x63, 0x2b, 0xf2, 0x23, 0x98, 0x25, 0xbb])
}

function tls_quic_version_supported(version: integer) -> boolean {
    return version == TLS_QUIC_VERSION_1
}

function tls_quic_suite_key_length(suite: integer) -> Result<integer, Error> {
    if suite == tls.AES_128_GCM_SHA256 then {
        return Result.ok(value: 16)
    }
    if suite == tls.CHACHA20_POLY1305_SHA256 then {
        return Result.ok(value: 32)
    }
    return Result.error(problem: tls_quic_protection_input_error("unsupported cipher suite"))
}

// ------------------------------------------------------------ packet numbers

function tls_quic_packet_number_length(packet_number: integer, largest_acked: integer) -> Result<integer, Error> {
    if packet_number < 0 or packet_number > TLS_QUIC_MAX_PACKET_NUMBER then {
        return Result.error(problem: tls_quic_protection_input_error("packet number out of range"))
    }
    if largest_acked < -1 or largest_acked > TLS_QUIC_MAX_PACKET_NUMBER then {
        return Result.error(problem: tls_quic_protection_input_error("largest acknowledged out of range"))
    }
    let mutable num_unacked = 1
    if largest_acked < 0 then {
        num_unacked = packet_number + 1
    } else if packet_number > largest_acked then {
        num_unacked = packet_number - largest_acked
    } else if packet_number == largest_acked then {
        num_unacked = 1
    } else {
        return Result.error(problem: tls_quic_protection_input_error("largest acknowledged exceeds packet number"))
    }
    let mutable bits = 0
    let mutable value = num_unacked
    while value > 0 {
        bits += 1
        value = value >> 1
    }
    let mutable num_bytes = (bits + 7) >> 3
    if num_bytes < 1 then {
        num_bytes = 1
    }
    if num_bytes > 4 then {
        num_bytes = 4
    }
    return Result.ok(value: num_bytes)
}

function tls_quic_packet_number_encode(packet_number: integer, length: integer) -> Result<Bytes, Error> {
    if packet_number < 0 or packet_number > TLS_QUIC_MAX_PACKET_NUMBER then {
        return Result.error(problem: tls_quic_protection_input_error("packet number out of range"))
    }
    if length < 1 or length > 4 then {
        return Result.error(problem: tls_quic_protection_input_error("packet number length must be 1..4"))
    }
    let out = bytes.new()
    let mutable shift = (length - 1) * 8
    while shift >= 0 {
        bytes.append(out, (packet_number >> shift) & 255)
        shift -= 8
    }
    return Result.ok(value: out)
}

function tls_quic_packet_number_decode(encoded: Bytes, largest_pn: integer) -> Result<integer, Error> {
    let count = bytes.length(encoded)
    if count < 1 or count > 4 then {
        return Result.error(problem: tls_quic_protection_input_error("packet number encoding must be 1..4 bytes"))
    }
    if largest_pn < -1 or largest_pn > TLS_QUIC_MAX_PACKET_NUMBER then {
        return Result.error(problem: tls_quic_protection_input_error("largest packet number out of range"))
    }
    let mutable truncated = 0
    let mutable i = 0
    while i < count {
        truncated = (truncated << 8) | (_runtime_bytes_get(encoded, i) & 255)
        i += 1
    }
    let expected = largest_pn + 1
    let pn_nbits = count * 8
    let pn_win = 1 << pn_nbits
    let pn_hwin = pn_win >> 1
    let pn_mask = pn_win - 1
    let base = expected - (expected & pn_mask)
    let mutable candidate = base | truncated
    if candidate + pn_hwin <= expected and candidate < (1 << 62) - pn_win then {
        candidate += pn_win
    } else if candidate > expected + pn_hwin and candidate >= pn_win then {
        candidate -= pn_win
    }
    if candidate < 0 or candidate > TLS_QUIC_MAX_PACKET_NUMBER then {
        return Result.error(problem: tls_quic_protection_error("decoded packet number out of range"))
    }
    return Result.ok(value: candidate)
}

// ------------------------------------------------------------- nonce and KEYS

function tls_quic_nonce(iv: Bytes, packet_number: integer) -> Result<Bytes, Error> {
    if bytes.length(iv) != TLS_QUIC_IV_LENGTH then {
        return Result.error(problem: tls_quic_protection_input_error("IV must be 12 bytes"))
    }
    if packet_number < 0 or packet_number > TLS_QUIC_MAX_PACKET_NUMBER then {
        return Result.error(problem: tls_quic_protection_input_error("packet number out of range"))
    }
    let nonce = bytes.copy(iv)
    let mutable i = 0
    while i < 8 {
        let shift = (7 - i) * 8
        let seq_byte = (packet_number >> shift) & 255
        let current = _runtime_bytes_get(nonce, 4 + i) & 255
        bytes.set(nonce, 4 + i, (current ^ seq_byte) & 255)
        i += 1
    }
    return Result.ok(value: nonce)
}

function tls_quic_validate_traffic_keys(keys: TlsQUICTrafficKeys) -> Result<unit, Error> {
    let key_len_res = tls_quic_suite_key_length(keys.suite)
    let mutable key_len = 0
    when key_len_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { key_len = v }
    }
    if bytes.length(keys.secret) != 32 then {
        return Result.error(problem: tls_quic_protection_input_error("traffic secret must be 32 bytes"))
    }
    if bytes.length(keys.key) != key_len then {
        return Result.error(problem: tls_quic_protection_input_error("traffic key has wrong length"))
    }
    if bytes.length(keys.iv) != TLS_QUIC_IV_LENGTH then {
        return Result.error(problem: tls_quic_protection_input_error("traffic IV must be 12 bytes"))
    }
    if bytes.length(keys.hp) != key_len then {
        return Result.error(problem: tls_quic_protection_input_error("header protection key has wrong length"))
    }
    return Result.ok(value: ())
}

function tls_quic_derive_traffic_keys(secret: Bytes, suite: integer) -> Result<TlsQUICTrafficKeys, Error> {
    let key_len_res = tls_quic_suite_key_length(suite)
    let mutable key_len = 0
    when key_len_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { key_len = v }
    }
    if bytes.length(secret) != 32 then {
        return Result.error(problem: tls_quic_protection_input_error("traffic secret must be 32 bytes"))
    }
    let empty = bytes.new()
    let key_res = tls.hkdf_expand_label(secret, "quic key", empty, key_len)
    let iv_res = tls.hkdf_expand_label(secret, "quic iv", empty, TLS_QUIC_IV_LENGTH)
    let hp_res = tls.hkdf_expand_label(secret, "quic hp", empty, key_len)
    let mutable key = bytes.new()
    let mutable iv = bytes.new()
    let mutable hp = bytes.new()
    when key_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { key = v }
    }
    when iv_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { iv = v }
    }
    when hp_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { hp = v }
    }
    if bytes.length(key) != key_len or bytes.length(iv) != TLS_QUIC_IV_LENGTH or bytes.length(hp) != key_len then {
        return Result.error(problem: tls_quic_protection_error("derived traffic key material has wrong length"))
    }
    return Result.ok(value: TlsQUICTrafficKeys(
        suite: suite,
        secret: bytes.copy(secret),
        key: key,
        iv: iv,
        hp: hp,
        key_phase: false))
}

function tls_quic_update_traffic_secret(secret: Bytes, suite: integer) -> Result<Bytes, Error> {
    let key_len_res = tls_quic_suite_key_length(suite)
    when key_len_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if bytes.length(secret) != 32 then {
        return Result.error(problem: tls_quic_protection_input_error("traffic secret must be 32 bytes"))
    }
    let empty = bytes.new()
    let next_res = tls.hkdf_expand_label(secret, "quic ku", empty, 32)
    let mutable next_secret = bytes.new()
    when next_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { next_secret = v }
    }
    if bytes.length(next_secret) != 32 then {
        return Result.error(problem: tls_quic_protection_error("updated traffic secret has wrong length"))
    }
    return Result.ok(value: next_secret)
}

function tls_quic_next_traffic_keys(keys: TlsQUICTrafficKeys) -> Result<TlsQUICTrafficKeys, Error> {
    let checked = tls_quic_validate_traffic_keys(keys)
    when checked is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let next_res = tls_quic_update_traffic_secret(keys.secret, keys.suite)
    let mutable next_secret = bytes.new()
    when next_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { next_secret = v }
    }
    let derived = tls_quic_derive_traffic_keys(next_secret, keys.suite)
    when derived is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: next) => {
            return Result.ok(value: TlsQUICTrafficKeys(
                suite: next.suite,
                secret: next.secret,
                key: next.key,
                iv: next.iv,
                hp: next.hp,
                key_phase: not keys.key_phase))
        }
    }
    return Result.error(problem: tls_quic_protection_error("traffic key update failed"))
}

function tls_quic_initial_secrets(dcid: Bytes) -> Result<TlsQUICInitialSecrets, Error> {
    let dcid_len = bytes.length(dcid)
    if dcid_len < TLS_QUIC_MIN_INITIAL_DCID_LENGTH or dcid_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
        return Result.error(problem: tls_quic_protection_input_error("initial DCID must be 8..20 bytes"))
    }
    let initial_secret = crypto.hkdf_extract(tls_quic_initial_salt(), dcid)
    let empty = bytes.new()
    let client_res = tls.hkdf_expand_label(initial_secret, "client in", empty, 32)
    let server_res = tls.hkdf_expand_label(initial_secret, "server in", empty, 32)
    let mutable client_secret = bytes.new()
    let mutable server_secret = bytes.new()
    when client_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { client_secret = v }
    }
    when server_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { server_secret = v }
    }
    if bytes.length(initial_secret) != 32 or bytes.length(client_secret) != 32 or bytes.length(server_secret) != 32 then {
        return Result.error(problem: tls_quic_protection_error("initial secret derivation produced wrong length"))
    }
    return Result.ok(value: TlsQUICInitialSecrets(
        initial_secret: initial_secret,
        client_secret: client_secret,
        server_secret: server_secret))
}

function tls_quic_initial_secrets_for_version(version: integer, dcid: Bytes) -> Result<TlsQUICInitialSecrets, Error> {
    if not tls_quic_version_supported(version) then {
        return Result.error(problem: tls_quic_protection_input_error("unsupported QUIC version"))
    }
    return tls_quic_initial_secrets(dcid)
}

function tls_quic_initial_keys(dcid: Bytes, is_client: boolean) -> Result<TlsQUICTrafficKeys, Error> {
    let secrets_res = tls_quic_initial_secrets(dcid)
    let mutable secret = bytes.new()
    when secrets_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: secrets) => {
            if is_client then {
                secret = secrets.client_secret
            } else {
                secret = secrets.server_secret
            }
        }
    }
    return tls_quic_derive_traffic_keys(secret, tls.AES_128_GCM_SHA256)
}

function tls_quic_initial_keys_for_version(version: integer, dcid: Bytes, is_client: boolean) -> Result<TlsQUICTrafficKeys, Error> {
    if not tls_quic_version_supported(version) then {
        return Result.error(problem: tls_quic_protection_input_error("unsupported QUIC version"))
    }
    return tls_quic_initial_keys(dcid, is_client)
}

// ---------------------------------------------------------- AEAD protection

function tls_quic_aead_encrypt(keys: TlsQUICTrafficKeys, packet_number: integer, aad: Bytes, plaintext: Bytes) -> Result<Bytes, Error> {
    let checked = tls_quic_validate_traffic_keys(keys)
    when checked is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let nonce_res = tls_quic_nonce(keys.iv, packet_number)
    let mutable nonce = bytes.new()
    when nonce_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { nonce = v }
    }
    let sealed = tls.aead_seal(keys.suite, keys.key, nonce, plaintext, aad)
    when sealed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ciphertext) => {
            if bytes.length(ciphertext) != bytes.length(plaintext) + TLS_QUIC_TAG_LENGTH then {
                return Result.error(problem: tls_quic_protection_error("AEAD seal produced wrong length"))
            }
            return Result.ok(value: ciphertext)
        }
    }
    return Result.error(problem: tls_quic_protection_error("AEAD seal failed"))
}

function tls_quic_aead_decrypt(keys: TlsQUICTrafficKeys, packet_number: integer, aad: Bytes, ciphertext: Bytes) -> Result<Bytes, Error> {
    let checked = tls_quic_validate_traffic_keys(keys)
    when checked is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if bytes.length(ciphertext) < TLS_QUIC_TAG_LENGTH then {
        return Result.error(problem: tls_quic_protection_error("ciphertext shorter than authentication tag"))
    }
    let nonce_res = tls_quic_nonce(keys.iv, packet_number)
    let mutable nonce = bytes.new()
    when nonce_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { nonce = v }
    }
    let opened = tls.aead_open(keys.suite, keys.key, nonce, ciphertext, aad)
    when opened is {
        Result.error(problem: _) => {
            return Result.error(problem: tls_quic_protection_error("packet authentication failed"))
        }
        Result.ok(value: plaintext) => {
            return Result.ok(value: plaintext)
        }
    }
    return Result.error(problem: tls_quic_protection_error("packet authentication failed"))
}

// --------------------------------------------------------- header protection

function tls_quic_header_protection_mask(suite: integer, hp_key: Bytes, sample: Bytes) -> Result<Bytes, Error> {
    let key_len_res = tls_quic_suite_key_length(suite)
    let mutable key_len = 0
    when key_len_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { key_len = v }
    }
    if bytes.length(hp_key) != key_len then {
        return Result.error(problem: tls_quic_protection_input_error("header protection key has wrong length"))
    }
    if bytes.length(sample) != TLS_QUIC_HEADER_PROTECTION_SAMPLE_LENGTH then {
        return Result.error(problem: tls_quic_protection_input_error("header protection sample must be 16 bytes"))
    }
    if suite == tls.CHACHA20_POLY1305_SHA256 then {
        let mutable counter = _runtime_bytes_get(sample, 0) & 255
        counter = counter | ((_runtime_bytes_get(sample, 1) & 255) << 8)
        counter = counter | ((_runtime_bytes_get(sample, 2) & 255) << 16)
        counter = counter | ((_runtime_bytes_get(sample, 3) & 255) << 24)
        let nonce = bytes.slice(sample, 4, 16)
        let block_res = chacha.block(hp_key, counter, nonce)
        when block_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: block) => {
                if bytes.length(block) < 5 then {
                    return Result.error(problem: tls_quic_protection_error("ChaCha20 block output too short"))
                }
                return Result.ok(value: bytes.slice(block, 0, 5))
            }
        }
        return Result.error(problem: tls_quic_protection_error("header protection mask generation failed"))
    }
    let cipher_res = aes.new_cipher(hp_key)
    when cipher_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: cipher) => {
            let block_res = aes.encrypt_block(cipher, sample)
            when block_res is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: block) => {
                    if bytes.length(block) < 5 then {
                        return Result.error(problem: tls_quic_protection_error("AES block output too short"))
                    }
                    return Result.ok(value: bytes.slice(block, 0, 5))
                }
            }
        }
    }
    return Result.error(problem: tls_quic_protection_error("header protection mask generation failed"))
}

function tls_quic_header_protection_apply(suite: integer, hp_key: Bytes, packet: Bytes, pn_offset: integer, pn_length: integer) -> Result<Bytes, Error> {
    let packet_len = bytes.length(packet)
    if packet_len < 1 then {
        return Result.error(problem: tls_quic_protection_input_error("empty packet"))
    }
    if pn_length < 1 or pn_length > 4 then {
        return Result.error(problem: tls_quic_protection_input_error("packet number length must be 1..4"))
    }
    if pn_offset < 0 or pn_offset + pn_length > packet_len then {
        return Result.error(problem: tls_quic_protection_input_error("packet number field out of bounds"))
    }
    let first = _runtime_bytes_get(packet, 0) & 255
    let is_long = (first & 0x80) != 0
    if (first & 0x40) == 0 then {
        return Result.error(problem: tls_quic_protection_input_error("fixed bit is zero"))
    }
    let mutable reserved = (first >> 3) & 3
    if is_long then {
        reserved = (first >> 2) & 3
    }
    if reserved != 0 then {
        return Result.error(problem: tls_quic_protection_input_error("non-zero reserved bits"))
    }
    let sample_offset = pn_offset + 4
    if sample_offset + TLS_QUIC_HEADER_PROTECTION_SAMPLE_LENGTH > packet_len then {
        return Result.error(problem: tls_quic_protection_input_error("packet too short for header protection sample"))
    }
    let sample = bytes.slice(packet, sample_offset, sample_offset + TLS_QUIC_HEADER_PROTECTION_SAMPLE_LENGTH)
    let mask_res = tls_quic_header_protection_mask(suite, hp_key, sample)
    let mutable mask = bytes.new()
    when mask_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { mask = v }
    }
    let mutable mask_byte = 0x1f
    if is_long then {
        mask_byte = 0x0f
    }
    let out = bytes.copy(packet)
    let first_mask = (_runtime_bytes_get(mask, 0) & 255) & mask_byte
    bytes.set(out, 0, (first ^ first_mask) & 255)
    let mutable i = 0
    while i < pn_length {
        let current = _runtime_bytes_get(out, pn_offset + i) & 255
        let m = _runtime_bytes_get(mask, i + 1) & 255
        bytes.set(out, pn_offset + i, (current ^ m) & 255)
        i += 1
    }
    return Result.ok(value: out)
}

function tls_quic_header_protection_remove(suite: integer, hp_key: Bytes, packet: Bytes, pn_offset: integer) -> Result<TlsQUICHeaderProtectionRemoval, Error> {
    let packet_len = bytes.length(packet)
    if packet_len < 1 then {
        return Result.error(problem: tls_quic_protection_input_error("empty packet"))
    }
    if pn_offset < 0 or pn_offset >= packet_len then {
        return Result.error(problem: tls_quic_protection_input_error("packet number offset out of bounds"))
    }
    let first = _runtime_bytes_get(packet, 0) & 255
    let is_long = (first & 0x80) != 0
    let sample_offset = pn_offset + 4
    if sample_offset + TLS_QUIC_HEADER_PROTECTION_SAMPLE_LENGTH > packet_len then {
        return Result.error(problem: tls_quic_protection_error("packet too short for header protection sample"))
    }
    let sample = bytes.slice(packet, sample_offset, sample_offset + TLS_QUIC_HEADER_PROTECTION_SAMPLE_LENGTH)
    let mask_res = tls_quic_header_protection_mask(suite, hp_key, sample)
    let mutable mask = bytes.new()
    when mask_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { mask = v }
    }
    let mutable mask_byte = 0x1f
    if is_long then {
        mask_byte = 0x0f
    }
    let out = bytes.copy(packet)
    let first_mask = (_runtime_bytes_get(mask, 0) & 255) & mask_byte
    let first_unmasked = (first ^ first_mask) & 255
    bytes.set(out, 0, first_unmasked)
    let pn_length = (first_unmasked & 3) + 1
    if pn_offset + pn_length > packet_len then {
        return Result.error(problem: tls_quic_protection_error("protected packet number field out of bounds"))
    }
    if (first_unmasked & 0x40) == 0 then {
        return Result.error(problem: tls_quic_protection_error("fixed bit is zero"))
    }
    let mutable reserved = (first_unmasked >> 3) & 3
    if is_long then {
        reserved = (first_unmasked >> 2) & 3
    }
    if reserved != 0 then {
        return Result.error(problem: tls_quic_protection_error("non-zero reserved bits"))
    }
    let mutable i = 0
    while i < pn_length {
        let current = _runtime_bytes_get(out, pn_offset + i) & 255
        let m = _runtime_bytes_get(mask, i + 1) & 255
        bytes.set(out, pn_offset + i, (current ^ m) & 255)
        i += 1
    }
    let pn_bytes = bytes.slice(out, pn_offset, pn_offset + pn_length)
    let mutable key_phase = false
    if not is_long then {
        key_phase = (first_unmasked & 0x04) != 0
    }
    return Result.ok(value: TlsQUICHeaderProtectionRemoval(
        packet: out,
        first_byte: first_unmasked,
        pn_offset: pn_offset,
        pn_length: pn_length,
        packet_number_bytes: pn_bytes,
        key_phase: key_phase,
        reserved_bits: reserved))
}

// --------------------------------------------------------- header and packet

function tls_quic_parse_packet_header(packet: Bytes, short_dcid_len: integer) -> Result<TlsQUICPacketHeader, Error> {
    let packet_len = bytes.length(packet)
    if packet_len < 1 then {
        return Result.error(problem: tls_quic_protection_error("truncated packet header"))
    }
    let first = _runtime_bytes_get(packet, 0) & 255
    if (first & 0x40) == 0 then {
        return Result.error(problem: tls_quic_protection_error("fixed bit is zero"))
    }
    if (first & 0x80) == 0 then {
        if short_dcid_len < 0 or short_dcid_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
            return Result.error(problem: tls_quic_protection_input_error("short header DCID length must be 0..20"))
        }
        if packet_len < 1 + short_dcid_len then {
            return Result.error(problem: tls_quic_protection_error("truncated short header DCID"))
        }
        let dcid = bytes.slice(packet, 1, 1 + short_dcid_len)
        let pn_offset = 1 + short_dcid_len
        if packet_len - pn_offset < 1 then {
            return Result.error(problem: tls_quic_protection_error("truncated short header packet number"))
        }
        return Result.ok(value: TlsQUICPacketHeader(
            is_long: false,
            packet_type: TLS_QUIC_SHORT_HEADER_PACKET_TYPE,
            version: 0,
            dcid: dcid,
            scid: bytes.new(),
            token: bytes.new(),
            pn_offset: pn_offset,
            payload_length: packet_len - pn_offset,
            first_byte: first))
    }
    if packet_len < 7 then {
        return Result.error(problem: tls_quic_protection_error("truncated long header"))
    }
    let version = tls_quic_read_u32(packet, 1)
    if not tls_quic_version_supported(version) then {
        return Result.error(problem: tls_quic_protection_error("unsupported QUIC version"))
    }
    let packet_type = (first >> 4) & 3
    let mutable pos = 5
    let dcid_len = _runtime_bytes_get(packet, pos) & 255
    pos += 1
    if dcid_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
        return Result.error(problem: tls_quic_protection_error("DCID length exceeds 20"))
    }
    if pos + dcid_len > packet_len then {
        return Result.error(problem: tls_quic_protection_error("truncated long header DCID"))
    }
    let dcid = bytes.slice(packet, pos, pos + dcid_len)
    pos += dcid_len
    if pos >= packet_len then {
        return Result.error(problem: tls_quic_protection_error("truncated long header SCID length"))
    }
    let scid_len = _runtime_bytes_get(packet, pos) & 255
    pos += 1
    if scid_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
        return Result.error(problem: tls_quic_protection_error("SCID length exceeds 20"))
    }
    if pos + scid_len > packet_len then {
        return Result.error(problem: tls_quic_protection_error("truncated long header SCID"))
    }
    let scid = bytes.slice(packet, pos, pos + scid_len)
    pos += scid_len
    let mutable token = bytes.new()
    if packet_type == TLS_QUIC_PACKET_TYPE_INITIAL then {
        let token_len_res = tls_quic_varint_decode_at(packet, pos)
        let mutable token_len = 0
        let mutable token_field_len = 0
        when token_len_res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: v) => {
                token_len = v.value
                token_field_len = v.length
            }
        }
        pos += token_field_len
        if token_len < 0 or token_len > packet_len - pos then {
            return Result.error(problem: tls_quic_protection_error("truncated Initial token"))
        }
        token = bytes.slice(packet, pos, pos + token_len)
        pos += token_len
    }
    if packet_type == TLS_QUIC_PACKET_TYPE_RETRY then {
        let retry_token = bytes.slice(packet, pos, packet_len)
        return Result.ok(value: TlsQUICPacketHeader(
            is_long: true,
            packet_type: TLS_QUIC_PACKET_TYPE_RETRY,
            version: version,
            dcid: dcid,
            scid: scid,
            token: retry_token,
            pn_offset: pos,
            payload_length: packet_len - pos,
            first_byte: first))
    }
    let len_res = tls_quic_varint_decode_at(packet, pos)
    let mutable payload_length = 0
    let mutable len_field_len = 0
    when len_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => {
            payload_length = v.value
            len_field_len = v.length
        }
    }
    pos += len_field_len
    if payload_length < 1 or payload_length > packet_len - pos then {
        return Result.error(problem: tls_quic_protection_error("truncated long packet payload"))
    }
    return Result.ok(value: TlsQUICPacketHeader(
        is_long: true,
        packet_type: packet_type,
        version: version,
        dcid: dcid,
        scid: scid,
        token: token,
        pn_offset: pos,
        payload_length: payload_length,
        first_byte: first))
}

function tls_quic_packet_protect(keys: TlsQUICTrafficKeys, packet_type: integer, dcid: Bytes, scid: Bytes, token: Bytes, packet_number: integer, packet_number_length: integer, payload: Bytes) -> Result<Bytes, Error> {
    let checked = tls_quic_validate_traffic_keys(keys)
    when checked is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if packet_number < 0 or packet_number > TLS_QUIC_MAX_PACKET_NUMBER then {
        return Result.error(problem: tls_quic_protection_input_error("packet number out of range"))
    }
    if packet_number_length < 1 or packet_number_length > 4 then {
        return Result.error(problem: tls_quic_protection_input_error("packet number length must be 1..4"))
    }
    if bytes.length(dcid) > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
        return Result.error(problem: tls_quic_protection_input_error("DCID length exceeds 20"))
    }
    let header = bytes.new()
    if packet_type == TLS_QUIC_SHORT_HEADER_PACKET_TYPE then {
        let mutable first = 0x40 | (packet_number_length - 1)
        if keys.key_phase then {
            first = first | 0x04
        }
        bytes.append(header, first)
        bytes.append_bytes(header, dcid)
    } else if packet_type == TLS_QUIC_PACKET_TYPE_INITIAL or packet_type == TLS_QUIC_PACKET_TYPE_HANDSHAKE then {
        if bytes.length(scid) > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
            return Result.error(problem: tls_quic_protection_input_error("SCID length exceeds 20"))
        }
        if packet_type == TLS_QUIC_PACKET_TYPE_HANDSHAKE and bytes.length(token) != 0 then {
            return Result.error(problem: tls_quic_protection_input_error("Handshake packet must not carry a token"))
        }
        let first = 0xc0 | (packet_type << 4) | (packet_number_length - 1)
        bytes.append(header, first)
        tls_quic_append_u32(header, TLS_QUIC_VERSION_1)
        bytes.append(header, bytes.length(dcid))
        bytes.append_bytes(header, dcid)
        bytes.append(header, bytes.length(scid))
        bytes.append_bytes(header, scid)
        if packet_type == TLS_QUIC_PACKET_TYPE_INITIAL then {
            if not tls_quic_put_varint(header, bytes.length(token)) then {
                return Result.error(problem: tls_quic_protection_input_error("token length exceeds varint range"))
            }
            bytes.append_bytes(header, token)
        }
        let payload_field_length = packet_number_length + bytes.length(payload) + TLS_QUIC_TAG_LENGTH
        if payload_field_length > TLS_QUIC_VARINT_MAX then {
            return Result.error(problem: tls_quic_protection_input_error("packet payload too large"))
        }
        if not tls_quic_put_varint(header, payload_field_length) then {
            return Result.error(problem: tls_quic_protection_input_error("packet length exceeds varint range"))
        }
    } else {
        return Result.error(problem: tls_quic_protection_input_error("unsupported packet type for protection"))
    }
    let pn_offset = bytes.length(header)
    let pn_res = tls_quic_packet_number_encode(packet_number, packet_number_length)
    let mutable pn_bytes = bytes.new()
    when pn_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { pn_bytes = v }
    }
    let aad = bytes.copy(header)
    bytes.append_bytes(aad, pn_bytes)
    let sealed_res = tls_quic_aead_encrypt(keys, packet_number, aad, payload)
    let mutable sealed = bytes.new()
    when sealed_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { sealed = v }
    }
    let packet = bytes.copy(aad)
    bytes.append_bytes(packet, sealed)
    if pn_offset + 4 + TLS_QUIC_HEADER_PROTECTION_SAMPLE_LENGTH > bytes.length(packet) then {
        return Result.error(problem: tls_quic_protection_input_error("packet too short for header protection sample"))
    }
    return tls_quic_header_protection_apply(keys.suite, keys.hp, packet, pn_offset, packet_number_length)
}

function tls_quic_packet_unprotect(keys: TlsQUICTrafficKeys, packet: Bytes, short_dcid_len: integer, largest_pn: integer) -> Result<TlsQUICDecryptedPacket, Error> {
    let checked = tls_quic_validate_traffic_keys(keys)
    when checked is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if largest_pn < -1 or largest_pn > TLS_QUIC_MAX_PACKET_NUMBER then {
        return Result.error(problem: tls_quic_protection_input_error("largest packet number out of range"))
    }
    let header_res = tls_quic_parse_packet_header(packet, short_dcid_len)
    let mutable header = TlsQUICPacketHeader(
        is_long: false,
        packet_type: 0,
        version: 0,
        dcid: bytes.new(),
        scid: bytes.new(),
        token: bytes.new(),
        pn_offset: 0,
        payload_length: 0,
        first_byte: 0)
    when header_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { header = v }
    }
    if header.is_long then {
        if header.packet_type == TLS_QUIC_PACKET_TYPE_RETRY then {
            return Result.error(problem: tls_quic_protection_error("Retry packets are not AEAD protected"))
        }
        if header.packet_type != TLS_QUIC_PACKET_TYPE_INITIAL and header.packet_type != TLS_QUIC_PACKET_TYPE_HANDSHAKE then {
            return Result.error(problem: tls_quic_protection_error("unsupported long header packet type"))
        }
        if header.pn_offset + header.payload_length != bytes.length(packet) then {
            return Result.error(problem: tls_quic_protection_error("long packet length field mismatch"))
        }
        if header.packet_type == TLS_QUIC_PACKET_TYPE_HANDSHAKE and bytes.length(header.token) != 0 then {
            return Result.error(problem: tls_quic_protection_error("Handshake packet carries a token"))
        }
    } else if bytes.length(header.dcid) != short_dcid_len then {
        return Result.error(problem: tls_quic_protection_error("short header DCID mismatch"))
    }
    let removal_res = tls_quic_header_protection_remove(keys.suite, keys.hp, packet, header.pn_offset)
    let mutable removal = TlsQUICHeaderProtectionRemoval(
        packet: bytes.new(),
        first_byte: 0,
        pn_offset: 0,
        pn_length: 0,
        packet_number_bytes: bytes.new(),
        key_phase: false,
        reserved_bits: 0)
    when removal_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { removal = v }
    }
    let header_length = header.pn_offset + removal.pn_length
    let packet_len = bytes.length(packet)
    if header_length > packet_len then {
        return Result.error(problem: tls_quic_protection_error("protected header extends past packet"))
    }
    if packet_len - header_length < TLS_QUIC_TAG_LENGTH then {
        return Result.error(problem: tls_quic_protection_error("packet too short for authentication tag"))
    }
    let pn_res = tls_quic_packet_number_decode(removal.packet_number_bytes, largest_pn)
    let mutable packet_number = 0
    when pn_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { packet_number = v }
    }
    if not header.is_long and removal.key_phase != keys.key_phase then {
        return Result.error(problem: tls_quic_protection_error("key phase mismatch"))
    }
    let aad = bytes.slice(removal.packet, 0, header_length)
    let ciphertext = bytes.slice(removal.packet, header_length, packet_len)
    let opened_res = tls_quic_aead_decrypt(keys, packet_number, aad, ciphertext)
    let mutable payload = bytes.new()
    when opened_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { payload = v }
    }
    return Result.ok(value: TlsQUICDecryptedPacket(
        is_long: header.is_long,
        packet_type: header.packet_type,
        version: header.version,
        dcid: header.dcid,
        scid: header.scid,
        token: header.token,
        packet_number: packet_number,
        packet_number_length: removal.pn_length,
        key_phase: removal.key_phase,
        header_length: header_length,
        header: aad,
        payload: payload))
}

// ------------------------------------------------------- Retry integrity tag

function tls_quic_retry_pseudo_packet(odcid: Bytes, retry_without_tag: Bytes) -> Result<Bytes, Error> {
    let odcid_len = bytes.length(odcid)
    if odcid_len < TLS_QUIC_MIN_INITIAL_DCID_LENGTH or odcid_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH then {
        return Result.error(problem: tls_quic_protection_input_error("original DCID must be 8..20 bytes"))
    }
    let retry_len = bytes.length(retry_without_tag)
    if retry_len < 7 then {
        return Result.error(problem: tls_quic_protection_error("truncated Retry packet"))
    }
    let first = _runtime_bytes_get(retry_without_tag, 0) & 255
    if (first & 0xf0) != 0xf0 then {
        return Result.error(problem: tls_quic_protection_error("packet is not a Retry packet"))
    }
    let version = tls_quic_read_u32(retry_without_tag, 1)
    if not tls_quic_version_supported(version) then {
        return Result.error(problem: tls_quic_protection_error("unsupported QUIC version in Retry packet"))
    }
    let mutable pos = 5
    let dcid_len = _runtime_bytes_get(retry_without_tag, pos) & 255
    pos += 1
    if dcid_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH or pos + dcid_len > retry_len then {
        return Result.error(problem: tls_quic_protection_error("invalid Retry DCID length"))
    }
    pos += dcid_len
    if pos >= retry_len then {
        return Result.error(problem: tls_quic_protection_error("truncated Retry SCID length"))
    }
    let scid_len = _runtime_bytes_get(retry_without_tag, pos) & 255
    pos += 1
    if scid_len > TLS_QUIC_MAX_CONNECTION_ID_LENGTH or pos + scid_len > retry_len then {
        return Result.error(problem: tls_quic_protection_error("invalid Retry SCID length"))
    }
    pos += scid_len
    if pos >= retry_len then {
        return Result.error(problem: tls_quic_protection_error("Retry token is empty"))
    }
    let pseudo = bytes.new()
    bytes.append(pseudo, odcid_len & 255)
    bytes.append_bytes(pseudo, odcid)
    bytes.append_bytes(pseudo, retry_without_tag)
    return Result.ok(value: pseudo)
}

function tls_quic_retry_integrity_tag(odcid: Bytes, retry_without_tag: Bytes) -> Result<Bytes, Error> {
    let pseudo_res = tls_quic_retry_pseudo_packet(odcid, retry_without_tag)
    let mutable pseudo = bytes.new()
    when pseudo_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { pseudo = v }
    }
    let sealed = tls.aead_seal(tls.AES_128_GCM_SHA256, tls_quic_retry_key(), tls_quic_retry_nonce(), bytes.new(), pseudo)
    when sealed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: tag) => {
            if bytes.length(tag) != TLS_QUIC_TAG_LENGTH then {
                return Result.error(problem: tls_quic_protection_error("Retry integrity tag has wrong length"))
            }
            return Result.ok(value: tag)
        }
    }
    return Result.error(problem: tls_quic_protection_error("Retry integrity tag computation failed"))
}

function tls_quic_retry_packet_with_tag(odcid: Bytes, retry_without_tag: Bytes) -> Result<Bytes, Error> {
    let tag_res = tls_quic_retry_integrity_tag(odcid, retry_without_tag)
    let mutable tag = bytes.new()
    when tag_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { tag = v }
    }
    let packet = bytes.copy(retry_without_tag)
    bytes.append_bytes(packet, tag)
    return Result.ok(value: packet)
}

function tls_quic_retry_integrity_validate(odcid: Bytes, retry_with_tag: Bytes) -> Result<unit, Error> {
    let packet_len = bytes.length(retry_with_tag)
    if packet_len < 7 + TLS_QUIC_TAG_LENGTH then {
        return Result.error(problem: tls_quic_protection_error("truncated Retry packet"))
    }
    let body_end = packet_len - TLS_QUIC_TAG_LENGTH
    let body = bytes.slice(retry_with_tag, 0, body_end)
    let tag = bytes.slice(retry_with_tag, body_end, packet_len)
    let expected_res = tls_quic_retry_integrity_tag(odcid, body)
    let mutable expected = bytes.new()
    when expected_res is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v) => { expected = v }
    }
    if not crypto.constant_time_equal(tag, expected) then {
        return Result.error(problem: tls_quic_protection_error("Retry integrity tag mismatch"))
    }
    return Result.ok(value: ())
}
