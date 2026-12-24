// X standard library: TLS 1.3 client (module tls)
//
// A genuine TLS 1.3 (RFC 8446) client and server implementing the record
// layer, X25519 key share, HKDF-SHA256 key schedule, AES-128-GCM /
// ChaCha20-Poly1305 record protection,
// EncryptedExtensions/Certificate/CertificateVerify/Finished handshake
// validation for Ed25519, ECDSA (P-256/P-384/P-521) and RSA (PKCS#1 v1.5 and
// RSA-PSS) server certificates, certificate chain verification through the
// x509 module, TLS 1.3 client certificate authentication (CertificateRequest,
// Certificate and CertificateVerify), and Encrypted ClientHello (RFC 9849)
// including ClientHelloInner encryption/decryption, accept_confirmation
// signaling, rejection handling and retry_configs.  Application data is
// exchanged with tls.conn_write / tls.conn_read.

module tls

import aes
import bytes
import chacha
import crypto
import ecdsa
import ed25519
import elliptic
import errors
import hex
import net
import network
import pkix
import rsa
import time
import tls_ech
import tls_session
import x509
import x25519

constant TLS_VERSION_TLS10 = 769
constant TLS_VERSION_TLS11 = 770
constant TLS_VERSION_TLS12 = 771
constant TLS_VERSION_TLS13 = 772
constant TLS_RECORD_CHANGE_CIPHER_SPEC = 20
constant TLS_RECORD_ALERT = 21
constant TLS_RECORD_HANDSHAKE = 22
constant TLS_RECORD_APPLICATION_DATA = 23
constant TLS_HANDSHAKE_CLIENT_HELLO = 1
constant TLS_HANDSHAKE_SERVER_HELLO = 2
constant TLS_HANDSHAKE_ENCRYPTED_EXTENSIONS = 8
constant TLS_HANDSHAKE_CERTIFICATE = 11
constant TLS_HANDSHAKE_CERTIFICATE_REQUEST = 13
constant TLS_HANDSHAKE_CERTIFICATE_VERIFY = 15
constant TLS_HANDSHAKE_FINISHED = 20
constant TLS_HANDSHAKE_KEY_UPDATE = 24
constant TLS_AES_128_GCM_SHA256 = 4865
constant TLS_CHACHA20_POLY1305_SHA256 = 4867
constant TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256 = 49195
constant TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256 = 49199
constant TLS_ED25519 = 2055
constant TLS_ECDSA_WITH_P256_AND_SHA256 = 1027
constant TLS_X25519 = 29


constant TLS_VERSION_SSL30 = 768
constant TLS_AES_256_GCM_SHA384 = 4866
constant TLS_RSA_WITH_RC4_128_SHA = 5
constant TLS_RSA_WITH_3DES_EDE_CBC_SHA = 10
constant TLS_RSA_WITH_AES_128_CBC_SHA = 47
constant TLS_RSA_WITH_AES_256_CBC_SHA = 53
constant TLS_RSA_WITH_AES_128_CBC_SHA256 = 60
constant TLS_RSA_WITH_AES_128_GCM_SHA256 = 156
constant TLS_RSA_WITH_AES_256_GCM_SHA384 = 157
constant TLS_ECDHE_ECDSA_WITH_RC4_128_SHA = 49159
constant TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA = 49161
constant TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA = 49162
constant TLS_ECDHE_RSA_WITH_RC4_128_SHA = 49169
constant TLS_ECDHE_RSA_WITH_3DES_EDE_CBC_SHA = 49170
constant TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA = 49171
constant TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA = 49172
constant TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256 = 49187
constant TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256 = 49191
constant TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384 = 49196
constant TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384 = 49200
constant TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256 = 52392
constant TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305 = 52392
constant TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256 = 52393
constant TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305 = 52393
constant TLS_FALLBACK_SCSV = 22016
constant TLS_CURVE_P256 = 23
constant TLS_CURVE_P384 = 24
constant TLS_CURVE_P521 = 25
constant TLS_CURVE_X25519MLKEM768 = 4588
constant TLS_CURVE_SECP256R1MLKEM768 = 4587
constant TLS_CURVE_SECP384R1MLKEM1024 = 4589
constant TLS_CURVE_MLKEM1024 = 514
constant TLS_PKCS1_WITH_SHA1 = 513
constant TLS_PKCS1_WITH_SHA256 = 1025
constant TLS_PKCS1_WITH_SHA384 = 1281
constant TLS_PKCS1_WITH_SHA512 = 1537
constant TLS_PSS_WITH_SHA256 = 2052
constant TLS_PSS_WITH_SHA384 = 2053
constant TLS_PSS_WITH_SHA512 = 2054
constant TLS_ECDSA_WITH_SHA1 = 515
constant TLS_ECDSA_WITH_P384_AND_SHA384 = 1283
constant TLS_ECDSA_WITH_P521_AND_SHA512 = 1539
constant TLS_MLDSA44 = 2308
constant TLS_MLDSA65 = 2309
constant TLS_MLDSA87 = 2310
constant TLS_NO_CLIENT_CERT = 0
constant TLS_REQUEST_CLIENT_CERT = 1
constant TLS_REQUIRE_ANY_CLIENT_CERT = 2
constant TLS_VERIFY_CLIENT_CERT_IF_GIVEN = 3
constant TLS_REQUIRE_AND_VERIFY_CLIENT_CERT = 4
constant TLS_RENEGOTIATE_NEVER = 0
constant TLS_RENEGOTIATE_ONCE_AS_CLIENT = 1
constant TLS_RENEGOTIATE_FREELY_AS_CLIENT = 2
constant TLS_QUIC_ENCRYPTION_LEVEL_INITIAL = 0
constant TLS_QUIC_ENCRYPTION_LEVEL_EARLY = 1
constant TLS_QUIC_ENCRYPTION_LEVEL_HANDSHAKE = 2
constant TLS_QUIC_ENCRYPTION_LEVEL_APPLICATION = 3
constant TLS_QUIC_NO_EVENT = 0
constant TLS_QUIC_SET_READ_SECRET = 1
constant TLS_QUIC_SET_WRITE_SECRET = 2
constant TLS_QUIC_WRITE_DATA = 3
constant TLS_QUIC_TRANSPORT_PARAMETERS = 4
constant TLS_QUIC_TRANSPORT_PARAMETERS_REQUIRED = 5
constant TLS_QUIC_REJECTED_EARLY_DATA = 6
constant TLS_QUIC_HANDSHAKE_DONE = 7
constant TLS_QUIC_RESUME_SESSION = 8
constant TLS_QUIC_STORE_SESSION = 9
constant TLS_QUIC_ERROR_EVENT = 10

alias TlsCurveID = integer
alias TlsSignatureScheme = integer
alias TlsClientAuthType = integer
alias TlsRenegotiationSupport = integer
alias TlsQUICEncryptionLevel = integer
alias TlsQUICEventKind = integer
alias TlsAlertError = integer

record TlsCertificate {
    certificate_der: [Bytes],
    leaf: X509Certificate,
    chain: [X509Certificate],
    private_key: X509PrivateKey,
    ocsp_staple: Bytes,
    signed_certificate_timestamps: [[Bytes]],
    supported_signature_algorithms: [integer],
}

record TlsCipherSuite {
    id: integer,
    name: string,
    insecure: boolean,
    supported_versions: [integer],
}

record TlsTicketKey {
    aes_key: Bytes,
    hmac_key: Bytes,
}

record TlsContext {
    deadline_ms: integer,
    has_deadline: boolean,
    canceled: boolean,
}

record TlsConfig {
    server_name: string,
    ca_certs: X509CertPool,
    insecure_skip_verify: boolean,
    certificates: [TlsCertificate],
    min_version: integer,
    max_version: integer,
    next_protos: [string],
    verify_peer_certificate: Option<function([Bytes], [[X509Certificate]]) -> Result<unit, Error>>,
    verify_connection: Option<function(TlsConnectionState) -> Result<unit, Error>>,
    cipher_suites: [integer],
    client_auth: integer,
    client_cas: X509CertPool,
    client_session_cache: Option<TlsClientSessionCache>,
    curve_preferences: [integer],
    dynamic_record_sizing_disabled: boolean,
    encrypted_client_hello_config_list: Bytes,
    encrypted_client_hello_keys: [TlsEncryptedClientHelloKey],
    encrypted_client_hello_rejection_verify: Option<function(TlsConnectionState) -> Result<unit, Error>>,
    get_certificate: Option<function(TlsClientHello) -> Result<TlsCertificate, Error>>,
    get_client_certificate: Option<function(TlsCertificateRequestInfo) -> Result<TlsCertificate, Error>>,
    get_config_for_client: Option<function(TlsClientHello) -> Result<Option<TlsConfig>, Error>>,
    get_encrypted_client_hello_keys: Option<function(TlsClientHello) -> Result<[TlsEncryptedClientHelloKey], Error>>,
    key_log_writer: Option<function(string) -> Result<unit, Error>>,
    name_to_certificate: {string: TlsCertificate},
    prefer_server_cipher_suites: boolean,
    rand: Option<function(integer) -> Result<Bytes, Error>>,
    renegotiation: integer,
    session_ticket_key: Bytes,
    session_tickets_disabled: boolean,
    time: Option<function() -> integer>,
    unwrap_session: Option<function(Bytes, TlsConnectionState) -> Result<Option<TlsSessionState>, Error>>,
    wrap_session: Option<function(TlsConnectionState, TlsSessionState) -> Result<Bytes, Error>>,
    ticket_keys: [TlsTicketKey],
}

record TlsConnectionState {
    version: integer,
    cipher_suite: integer,
    handshake_complete: boolean,
    server_name: string,
    peer_certificates: [X509Certificate],
    verified_chains: boolean,
    did_resume: boolean,
    curve_id: integer,
    negotiated_protocol: string,
    local_certificate: Option<X509Certificate>,
    negotiated_protocol_is_mutual: boolean,
    ech_accepted: boolean,
    hello_retry_request: boolean,
    ocsp_response: Bytes,
    signed_certificate_timestamps: [[Bytes]],
    tls_unique: Bytes,
    exporter_master_secret: Bytes,
}

record TlsRecordHeaderError {
    msg: string,
    record_header: Bytes,
    conn: Option<TlsConn>,
}

record TlsECHRejectionError {
    retry_config_list: Bytes,
}

record TlsListener {
    listener: TcpListener,
    config: TlsConfig,
    closed: boolean,
}

record TlsClientHello {
    random: Bytes,
    session_id: Bytes,
    cipher_suites: [integer],
    x25519_key_share: Bytes,
    server_name: string,
    signature_schemes: [integer],
    supported_tls13: boolean,
    supported_protos: [string],
    conn: Option<TcpStream>,
    extensions: [integer],
    hello_retry_request: boolean,
    supported_curves: [integer],
    supported_points: [integer],
    supported_versions: [integer],
    transport_parameters: Bytes,
    transport_parameters_present: boolean,
}

record TlsCertificateRequestInfo {
    acceptable_cas: [[Bytes]],
    signature_schemes: [integer],
    version: integer,
    context: TlsContext,
}

record TlsConn {
    stream: TcpStream,
    cipher_suite: integer,
    send_key: Bytes,
    send_iv: Bytes,
    recv_key: Bytes,
    recv_iv: Bytes,
    send_seq: integer,
    recv_seq: integer,
    pending: Bytes,
    state: TlsConnectionState,
    local_addr: Option<SocketAddress>,
    remote_addr: Option<SocketAddress>,
}

record TlsServerHello {
    cipher_suite: integer,
    key_share: Bytes,
    legacy_version: integer,
    negotiated_protocol: string,
}

record TlsInner {
    content_type: integer,
    data: Bytes,
}

record TlsKeySet {
    key: Bytes,
    iv: Bytes,
}

record TlsCertificateMessage {
    certificates: [X509Certificate],
    ocsp_response: Bytes,
    signed_certificate_timestamps: [[Bytes]],
}

function tls_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function tls_protocol_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function tls_u16(data: Bytes, offset: integer) -> integer {
    let hi = _runtime_bytes_get(data, offset) & 255
    let lo = _runtime_bytes_get(data, offset + 1) & 255
    return (hi << 8) | lo
}

function tls_u24(data: Bytes, offset: integer) -> integer {
    let a = _runtime_bytes_get(data, offset) & 255
    let b = _runtime_bytes_get(data, offset + 1) & 255
    let c = _runtime_bytes_get(data, offset + 2) & 255
    return (a << 16) | (b << 8) | c
}

function tls_append_u16(out: Bytes, value: integer) {
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function tls_append_u24(out: Bytes, value: integer) {
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function tls_version_name(version: integer) -> string {
    if version == 769 then { return "TLS 1.0" }
    if version == 770 then { return "TLS 1.1" }
    if version == 771 then { return "TLS 1.2" }
    if version == 772 then { return "TLS 1.3" }
    let digits = "0123456789ABCDEF"
    let mutable out = new_string_builder()
    out.append_char('0')
    out.append_char('x')
    let mutable shift = 12
    while shift >= 0 {
        let nibble = (version >> shift) & 15
        out.append_char(digits[nibble])
        shift -= 4
    }
    return out.to_string()
}

function tls_cipher_suite_name(suite: integer) -> string {
    if suite == 4865 then { return "TLS_AES_128_GCM_SHA256" }
    if suite == 4867 then { return "TLS_CHACHA20_POLY1305_SHA256" }
    if suite == 49195 then { return "TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256" }
    if suite == 49199 then { return "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256" }
    let digits = "0123456789ABCDEF"
    let mutable out = new_string_builder()
    out.append_char('0')
    out.append_char('x')
    let mutable shift = 12
    while shift >= 0 {
        let nibble = (suite >> shift) & 15
        out.append_char(digits[nibble])
        shift -= 4
    }
    return out.to_string()
}

function tls_config_clone(config: TlsConfig) -> TlsConfig {
    let mutable certificates: [TlsCertificate] = []
    let mutable i = 0
    while i < config.certificates.length() {
        certificates.push(config.certificates[i])
        i += 1
    }
    let mutable protos: [string] = []
    let mutable pi = 0
    while pi < config.next_protos.length() {
        protos.push(config.next_protos[pi])
        pi += 1
    }
    let mutable cipher_suites: [integer] = []
    let mutable csi = 0
    while csi < config.cipher_suites.length() {
        cipher_suites.push(config.cipher_suites[csi])
        csi += 1
    }
    let mutable curves: [integer] = []
    let mutable ci = 0
    while ci < config.curve_preferences.length() {
        curves.push(config.curve_preferences[ci])
        ci += 1
    }
    let mutable ech_keys: [TlsEncryptedClientHelloKey] = []
    let mutable ei = 0
    while ei < config.encrypted_client_hello_keys.length() {
        ech_keys.push(config.encrypted_client_hello_keys[ei])
        ei += 1
    }
    let mutable name_map: {string: TlsCertificate} = {}
    let name_keys = config.name_to_certificate.keys()
    let mutable ni = 0
    while ni < name_keys.length() {
        name_map[name_keys[ni]] = config.name_to_certificate[name_keys[ni]]
        ni += 1
    }
    let mutable ticket_keys: [TlsTicketKey] = []
    let mutable ti = 0
    while ti < config.ticket_keys.length() {
        ticket_keys.push(config.ticket_keys[ti])
        ti += 1
    }
    let mutable session_ticket_key = bytes.copy(config.session_ticket_key)
    if bytes.length(session_ticket_key) == 0 then {
        session_ticket_key = tls_zero_bytes(32)
    }
    return TlsConfig(
        server_name: config.server_name,
        ca_certs: x509.cert_pool_clone(config.ca_certs),
        insecure_skip_verify: config.insecure_skip_verify,
        certificates: certificates,
        min_version: config.min_version,
        max_version: config.max_version,
        next_protos: protos,
        verify_peer_certificate: config.verify_peer_certificate,
        verify_connection: config.verify_connection,
        cipher_suites: cipher_suites,
        client_auth: config.client_auth,
        client_cas: x509.cert_pool_clone(config.client_cas),
        client_session_cache: config.client_session_cache,
        curve_preferences: curves,
        dynamic_record_sizing_disabled: config.dynamic_record_sizing_disabled,
        encrypted_client_hello_config_list: bytes.copy(config.encrypted_client_hello_config_list),
        encrypted_client_hello_keys: ech_keys,
        encrypted_client_hello_rejection_verify: config.encrypted_client_hello_rejection_verify,
        get_certificate: config.get_certificate,
        get_client_certificate: config.get_client_certificate,
        get_config_for_client: config.get_config_for_client,
        get_encrypted_client_hello_keys: config.get_encrypted_client_hello_keys,
        key_log_writer: config.key_log_writer,
        name_to_certificate: name_map,
        prefer_server_cipher_suites: config.prefer_server_cipher_suites,
        rand: config.rand,
        renegotiation: config.renegotiation,
        session_ticket_key: session_ticket_key,
        session_tickets_disabled: config.session_tickets_disabled,
        time: config.time,
        unwrap_session: config.unwrap_session,
        wrap_session: config.wrap_session,
        ticket_keys: ticket_keys)
}

function tls_conn_verify_hostname(conn: TlsConn, hostname: string) -> Result<unit, Error> {
    if conn.state.peer_certificates.length() == 0 then {
        return Result.error(problem: tls_error("tls: no peer certificates"))
    }
    return x509.certificate_verify_hostname(conn.state.peer_certificates[0], hostname)
}

function tls_config_base(server_name: string, insecure: boolean, certificates: [TlsCertificate]) -> TlsConfig {
    let mutable empty_protos: [string] = []
    let mutable empty_suites: [integer] = []
    let mutable empty_curves: [integer] = []
    let mutable empty_keys: [TlsEncryptedClientHelloKey] = []
    let mutable empty_name_map: {string: TlsCertificate} = {}
    let mutable empty_ticket_keys: [TlsTicketKey] = []
    return TlsConfig(
        server_name: server_name,
        ca_certs: x509.new_cert_pool(),
        insecure_skip_verify: insecure,
        certificates: certificates,
        min_version: 0,
        max_version: 0,
        next_protos: empty_protos,
        verify_peer_certificate: Option.none,
        verify_connection: Option.none,
        cipher_suites: empty_suites,
        client_auth: TLS_NO_CLIENT_CERT,
        client_cas: x509.new_cert_pool(),
        client_session_cache: Option.none,
        curve_preferences: empty_curves,
        dynamic_record_sizing_disabled: false,
        encrypted_client_hello_config_list: bytes.new(),
        encrypted_client_hello_keys: empty_keys,
        encrypted_client_hello_rejection_verify: Option.none,
        get_certificate: Option.none,
        get_client_certificate: Option.none,
        get_config_for_client: Option.none,
        get_encrypted_client_hello_keys: Option.none,
        key_log_writer: Option.none,
        name_to_certificate: empty_name_map,
        prefer_server_cipher_suites: false,
        rand: Option.none,
        renegotiation: TLS_RENEGOTIATE_NEVER,
        session_ticket_key: tls_zero_bytes(32),
        session_tickets_disabled: false,
        time: Option.none,
        unwrap_session: Option.none,
        wrap_session: Option.none,
        ticket_keys: empty_ticket_keys)
}

function tls_default_config(server_name: string) -> TlsConfig {
    let mutable certificates: [TlsCertificate] = []
    return tls_config_base(server_name, false, certificates)
}

function tls_insecure_config(server_name: string) -> TlsConfig {
    let mutable certificates: [TlsCertificate] = []
    return tls_config_base(server_name, true, certificates)
}

function tls_server_config(certificates: [TlsCertificate]) -> TlsConfig {
    return tls_config_base("", false, certificates)
}

function tls_config_version_allows_tls13(config: TlsConfig) -> boolean {
    if config.min_version > TLS_VERSION_TLS13 then { return false }
    if config.max_version != 0 and config.max_version < TLS_VERSION_TLS13 then { return false }
    return true
}

function tls_context_background() -> TlsContext {
    return TlsContext(deadline_ms: 0, has_deadline: false, canceled: false)
}

function tls_config_random(config: TlsConfig, count: integer) -> Result<Bytes, Error> {
    when config.rand is {
        Option.some(value: rand_fn) => {
            let fn = rand_fn
            let result = fn(count)
            when result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: data) => {
                    if bytes.length(data) != count then {
                        return Result.error(problem: tls_error("tls: Rand returned wrong number of bytes"))
                    }
                    return Result.ok(value: data)
                }
            }
        }
        Option.none => { }
    }
    return crypto.random_bytes(count)
}

function tls_config_now(config: TlsConfig) -> integer {
    when config.time is {
        Option.some(value: time_fn) => {
            let fn = time_fn
            return fn()
        }
        Option.none => { }
    }
    return 0
}

function tls_config_log_secret(config: TlsConfig, label: string, client_random: Bytes, secret: Bytes) -> Result<unit, Error> {
    when config.key_log_writer is {
        Option.some(value: writer_fn) => {
            let fn = writer_fn
            let line = label + " " + hex.encode(client_random) + " " + hex.encode(secret) + "\n"
            return fn(line)
        }
        Option.none => { }
    }
    return Result.ok(value: ())
}

function tls_ticket_key_from_bytes(key: Bytes) -> Result<TlsTicketKey, Error> {
    if bytes.length(key) != 32 then {
        return Result.error(problem: tls_error("tls: session ticket key must be 32 bytes"))
    }
    let hashed = crypto.sha512(key)
    return Result.ok(value: TlsTicketKey(aes_key: bytes.slice(hashed, 16, 32), hmac_key: bytes.slice(hashed, 32, 48)))
}

function tls_config_ticket_key_list(config: TlsConfig) -> [TlsTicketKey] {
    let mutable keys: [TlsTicketKey] = []
    if config.ticket_keys.length() > 0 then {
        let mutable i = 0
        while i < config.ticket_keys.length() {
            keys.push(config.ticket_keys[i])
            i += 1
        }
        return keys
    }
    let session_key = config.session_ticket_key
    if bytes.length(session_key) == 32 then {
        let mutable nonzero = false
        let mutable j = 0
        while j < 32 {
            if (_runtime_bytes_get(session_key, j) & 255) != 0 then { nonzero = true }
            j += 1
        }
        if nonzero then {
            when tls_ticket_key_from_bytes(session_key) is {
                Result.ok(value: k) => { keys.push(k) }
                Result.error(problem: _) => { }
            }
        }
    }
    return keys
}

function tls_config_set_session_ticket_keys(mutable config: TlsConfig, keys: [Bytes]) -> Result<unit, Error> {
    if keys.length() == 0 then {
        return Result.error(problem: tls_error("tls: keys must have at least one key"))
    }
    let mutable derived: [TlsTicketKey] = []
    let mutable i = 0
    while i < keys.length() {
        let result = tls_ticket_key_from_bytes(keys[i])
        when result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: k) => { derived.push(k) }
        }
        i += 1
    }
    config.ticket_keys = derived
    return Result.ok(value: ())
}

function tls_config_encrypt_ticket(config: TlsConfig, cs: TlsConnectionState, ss: TlsSessionState) -> Result<Bytes, Error> {
    let keys = tls_config_ticket_key_list(config)
    if keys.length() == 0 then {
        return Result.error(problem: tls_error("tls: internal error: session ticket keys unavailable"))
    }
    let state_result = tls_session.session_state_bytes(ss)
    let mutable state_bytes = bytes.new()
    when state_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => { state_bytes = data }
    }
    let iv_result = tls_config_random(config, 16)
    let mutable iv = bytes.new()
    when iv_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => { iv = data }
    }
    let key = keys[0]
    let cipher_result = aes.new_cipher(key.aes_key)
    when cipher_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: block) => {
            let ctr_result = aes.ctr_xor(block, iv, state_bytes)
            let mutable ciphertext = bytes.new()
            when ctr_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: data) => { ciphertext = data }
            }
            let authenticated = bytes.new()
            bytes.append_bytes(authenticated, iv)
            bytes.append_bytes(authenticated, ciphertext)
            let mac = crypto.hmac_sha256(key.hmac_key, authenticated)
            let out = bytes.new()
            bytes.append_bytes(out, authenticated)
            bytes.append_bytes(out, mac)
            return Result.ok(value: out)
        }
    }
    return Result.error(problem: tls_error("tls: failed to create cipher while encrypting ticket"))
}

function tls_config_decrypt_ticket(config: TlsConfig, identity: Bytes, cs: TlsConnectionState) -> Result<Option<TlsSessionState>, Error> {
    if bytes.length(identity) < 48 then {
        return Result.ok(value: Option.none)
    }
    let total = bytes.length(identity)
    let iv = bytes.slice(identity, 0, 16)
    let ciphertext = bytes.slice(identity, 16, total - 32)
    let authenticated = bytes.slice(identity, 0, total - 32)
    let mac = bytes.slice(identity, total - 32, total)
    let keys = tls_config_ticket_key_list(config)
    let mutable found = Option.none
    let mutable idx = 0
    while idx < keys.length() and not tls_option_present(found) {
        let key = keys[idx]
        let expected = crypto.hmac_sha256(key.hmac_key, authenticated)
        if crypto.constant_time_equal(mac, expected) then {
            let cipher_result = aes.new_cipher(key.aes_key)
            when cipher_result is {
                Result.ok(value: block) => {
                    let xor_result = aes.ctr_xor(block, iv, ciphertext)
                    when xor_result is {
                        Result.ok(value: plaintext) => {
                            let parsed = tls_session.parse_session_state(plaintext)
                            when parsed is {
                                Result.ok(value: state) => { found = Option.some(value: state) }
                                Result.error(problem: _) => { }
                            }
                        }
                        Result.error(problem: _) => { }
                    }
                }
                Result.error(problem: _) => { }
            }
        }
        idx += 1
    }
    return Result.ok(value: found)
}

function tls_option_present<T>(value: Option<T>) -> boolean {
    when value is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
    return false
}

function tls_master_secret_from_handshake(handshake_secret: Bytes) -> Result<Bytes, Error> {
    let empty = bytes.new()
    let zeros = tls_zero_bytes(32)
    let derived = tls_derive_secret(handshake_secret, "derived", empty)
    when derived is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: d2) => { return Result.ok(value: crypto.hkdf_extract(d2, zeros)) }
    }
    return Result.error(problem: tls_protocol_error("tls: master secret derivation failed"))
}

function tls_application_keys_with_exporter(handshake_secret: Bytes, transcript: Bytes) -> Result<(Bytes, Bytes, Bytes), Error> {
    let master_result = tls_master_secret_from_handshake(handshake_secret)
    let mutable master_secret = bytes.new()
    when master_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: m) => { master_secret = m }
    }
    let cap = tls_derive_secret(master_secret, "c ap traffic", transcript)
    when cap is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: c_app) => {
            let sap = tls_derive_secret(master_secret, "s ap traffic", transcript)
            when sap is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: s_app) => {
                    let exp = tls_derive_secret(master_secret, "exp master", transcript)
                    when exp is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: exporter_master) => {
                            return Result.ok(value: (c_app, s_app, exporter_master))
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: tls_protocol_error("tls: application key derivation failed"))
}

function tls_resumption_master_secret(handshake_secret: Bytes, transcript: Bytes) -> Result<Bytes, Error> {
    let master_result = tls_master_secret_from_handshake(handshake_secret)
    let mutable master_secret = bytes.new()
    when master_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: m) => { master_secret = m }
    }
    return tls_derive_secret(master_secret, "res master", transcript)
}

// ------------------------------------------------------------- record layer

function tls_read_exact(stream: TcpStream, count: integer) -> Result<Bytes, Error> {
    let out = bytes.new(count)
    let mutable filled = 0
    while filled < count {
        let chunk = network.stream_read(stream, count - filled)
        when chunk is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => {
                let n = bytes.length(data)
                if n == 0 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "tls: unexpected end of stream"))
                }
                bytes.append_bytes(out, data)
                filled += n
            }
        }
    }
    return Result.ok(value: out)
}

function tls_write_record(stream: TcpStream, record_type: integer, version: integer, payload: Bytes) -> Result<unit, Error> {
    let packet = bytes.new(5 + bytes.length(payload))
    bytes.append(packet, record_type & 255)
    tls_append_u16(packet, version)
    tls_append_u16(packet, bytes.length(payload))
    bytes.append_bytes(packet, payload)
    let written = network.stream_write_all(stream, packet)
    when written is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: n) => { }
    }
    return Result.ok(value: ())
}

function tls_build_record_header(record_type: integer, version: integer, length: integer) -> Bytes {
    let header = bytes.new(5)
    bytes.append(header, record_type & 255)
    tls_append_u16(header, version)
    tls_append_u16(header, length)
    return header
}

function tls_read_plaintext_record(stream: TcpStream) -> Result<TlsInner, Error> {
    let header = tls_read_exact(stream, 5)
    when header is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: h) => {
            let record_type = _runtime_bytes_get(h, 0) & 255
            let length = tls_u16(h, 3)
            if length > 18432 then {
                return Result.error(problem: tls_protocol_error("tls: oversized record"))
            }
            let body = tls_read_exact(stream, length)
            when body is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: data) => {
                    return Result.ok(value: TlsInner(content_type: record_type, data: data))
                }
            }
        }
    }
    return Result.error(problem: tls_protocol_error("tls: failed to read record"))
}

function tls_nonce(iv: Bytes, sequence: integer) -> Bytes {
    let nonce = bytes.copy(iv)
    let mutable seq = sequence
    let mutable i = 0
    while i < 8 {
        let shift = (7 - i) * 8
        let seq_byte = (seq >> shift) & 255
        let current = _runtime_bytes_get(nonce, 4 + i) & 255
        bytes.set(nonce, 4 + i, (current ^ seq_byte) & 255)
        i += 1
    }
    return nonce
}

function tls_aead_seal(suite: integer, key: Bytes, nonce: Bytes, plaintext: Bytes, aad: Bytes) -> Result<Bytes, Error> {
    if suite == TLS_CHACHA20_POLY1305_SHA256 then {
        return chacha.aead_seal(key, nonce, plaintext, aad)
    }
    let cipher = aes.new_cipher(key)
    when cipher is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: c) => { return aes.gcm_seal(c, nonce, plaintext, aad) }
    }
    return Result.error(problem: tls_protocol_error("tls: unsupported cipher suite"))
}

function tls_aead_open(suite: integer, key: Bytes, nonce: Bytes, ciphertext: Bytes, aad: Bytes) -> Result<Bytes, Error> {
    if suite == TLS_CHACHA20_POLY1305_SHA256 then {
        return chacha.aead_open(key, nonce, ciphertext, aad)
    }
    let cipher = aes.new_cipher(key)
    when cipher is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: c) => { return aes.gcm_open(c, nonce, ciphertext, aad) }
    }
    return Result.error(problem: tls_protocol_error("tls: unsupported cipher suite"))
}

function tls_write_encrypted_record(stream: TcpStream, suite: integer, key: Bytes, iv: Bytes, sequence: integer, content_type: integer, plaintext: Bytes) -> Result<unit, Error> {
    let inner = bytes.new(bytes.length(plaintext) + 1)
    bytes.append_bytes(inner, plaintext)
    bytes.append(inner, content_type & 255)
    let ciphertext_length = bytes.length(inner) + 16
    let header = tls_build_record_header(TLS_RECORD_APPLICATION_DATA, TLS_VERSION_TLS12, ciphertext_length)
    let nonce = tls_nonce(iv, sequence)
    let sealed = tls_aead_seal(suite, key, nonce, inner, header)
    when sealed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ciphertext) => {
            let packet = bytes.new()
            bytes.append_bytes(packet, header)
            bytes.append_bytes(packet, ciphertext)
            let written = network.stream_write_all(stream, packet)
            when written is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: n) => { }
            }
        }
    }
    return Result.ok(value: ())
}

function tls_open_record(suite: integer, key: Bytes, iv: Bytes, sequence: integer, header: Bytes, ciphertext: Bytes) -> Result<TlsInner, Error> {
    let nonce = tls_nonce(iv, sequence)
    let opened = tls_aead_open(suite, key, nonce, ciphertext, header)
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: tls_protocol_error("tls: bad record authentication")) }
        Result.ok(value: inner) => {
            let count = bytes.length(inner)
            let mutable content_end = count
            while content_end > 0 and (_runtime_bytes_get(inner, content_end - 1) & 255) == 0 {
                content_end -= 1
            }
            if content_end == 0 then {
                return Result.error(problem: tls_protocol_error("tls: empty inner plaintext"))
            }
            let inner_type = _runtime_bytes_get(inner, content_end - 1) & 255
            return Result.ok(value: TlsInner(content_type: inner_type, data: bytes.slice(inner, 0, content_end - 1)))
        }
    }
    return Result.error(problem: tls_protocol_error("tls: record decryption failed"))
}

// ------------------------------------------------------------- key schedule

function tls_hkdf_expand_label(secret: Bytes, label: string, context: Bytes, length: integer) -> Result<Bytes, Error> {
    let full_label = "tls13 " + label
    let info = bytes.new()
    tls_append_u16(info, length)
    bytes.append(info, full_label.length() & 255)
    bytes.append_string(info, full_label)
    bytes.append(info, context.length() & 255)
    bytes.append_bytes(info, context)
    return crypto.hkdf_expand(secret, info, length)
}

function tls_derive_secret(secret: Bytes, label: string, transcript: Bytes) -> Result<Bytes, Error> {
    let hash = crypto.sha256(transcript)
    return tls_hkdf_expand_label(secret, label, hash, 32)
}

function tls_zero_bytes(count: integer) -> Bytes {
    let out = bytes.new(count)
    let mutable i = 0
    while i < count {
        bytes.append(out, 0)
        i += 1
    }
    return out
}

function tls_traffic_keys(secret: Bytes, key_length: integer) -> Result<TlsKeySet, Error> {
    let empty = bytes.new()
    let key_result = tls_hkdf_expand_label(secret, "key", empty, key_length)
    when key_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: key) => {
            let iv_result = tls_hkdf_expand_label(secret, "iv", empty, 12)
            when iv_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: iv) => {
                    return Result.ok(value: TlsKeySet(key: key, iv: iv))
                }
            }
        }
    }
    return Result.error(problem: tls_protocol_error("tls: traffic key derivation failed"))
}

// ------------------------------------------------------------- ClientHello

function tls_build_client_hello_core(config: TlsConfig, server_name: string, client_random: Bytes, public_key: Bytes, ech_extension: Option<Bytes>) -> Bytes {
    let body = bytes.new()
    tls_append_u16(body, TLS_VERSION_TLS12)
    bytes.append_bytes(body, client_random)
    bytes.append(body, 0)
    let mutable suites: [integer] = []
    if config.cipher_suites.length() > 0 then {
        let mutable cs_i = 0
        while cs_i < config.cipher_suites.length() {
            let candidate = config.cipher_suites[cs_i]
            if candidate == TLS_AES_128_GCM_SHA256 or candidate == TLS_CHACHA20_POLY1305_SHA256 then {
                suites.push(candidate)
            }
            cs_i += 1
        }
    }
    if suites.length() == 0 then {
        suites.push(TLS_AES_128_GCM_SHA256)
        suites.push(TLS_CHACHA20_POLY1305_SHA256)
    }
    tls_append_u16(body, suites.length() * 2)
    let mutable cs_j = 0
    while cs_j < suites.length() {
        tls_append_u16(body, suites[cs_j])
        cs_j += 1
    }
    bytes.append(body, 1)
    bytes.append(body, 0)
    let extensions = bytes.new()
    if server_name.length() > 0 then {
        let name_bytes = bytes.from_string(server_name)
        let ext = bytes.new()
        tls_append_u16(ext, bytes.length(name_bytes) + 3)
        bytes.append(ext, 0)
        tls_append_u16(ext, bytes.length(name_bytes))
        bytes.append_bytes(ext, name_bytes)
        tls_append_u16(extensions, 0)
        tls_append_u16(extensions, bytes.length(ext))
        bytes.append_bytes(extensions, ext)
    }
    let groups = bytes.new()
    if config.curve_preferences.length() > 0 then {
        tls_append_u16(groups, config.curve_preferences.length() * 2)
        let mutable gi = 0
        while gi < config.curve_preferences.length() {
            tls_append_u16(groups, config.curve_preferences[gi])
            gi += 1
        }
    } else {
        tls_append_u16(groups, 2)
        tls_append_u16(groups, 29)
    }
    tls_append_u16(extensions, 10)
    tls_append_u16(extensions, bytes.length(groups))
    bytes.append_bytes(extensions, groups)
    let sig_algs = bytes.new()
    let scheme_list = tls_signature_scheme_preferences()
    tls_append_u16(sig_algs, scheme_list.length() * 2)
    let mutable si = 0
    while si < scheme_list.length() {
        tls_append_u16(sig_algs, scheme_list[si])
        si += 1
    }
    tls_append_u16(extensions, 13)
    tls_append_u16(extensions, bytes.length(sig_algs))
    bytes.append_bytes(extensions, sig_algs)
    let versions = bytes.new()
    bytes.append(versions, 2)
    tls_append_u16(versions, TLS_VERSION_TLS13)
    tls_append_u16(extensions, 43)
    tls_append_u16(extensions, bytes.length(versions))
    bytes.append_bytes(extensions, versions)
    if config.next_protos.length() > 0 then {
        let proto_list = bytes.new()
        let mutable pi = 0
        while pi < config.next_protos.length() {
            let proto_bytes = bytes.from_string(config.next_protos[pi])
            bytes.append(proto_list, bytes.length(proto_bytes) & 255)
            bytes.append_bytes(proto_list, proto_bytes)
            pi += 1
        }
        let alpn_ext = bytes.new()
        tls_append_u16(alpn_ext, bytes.length(proto_list))
        bytes.append_bytes(alpn_ext, proto_list)
        tls_append_u16(extensions, 16)
        tls_append_u16(extensions, bytes.length(alpn_ext))
        bytes.append_bytes(extensions, alpn_ext)
    }
    let include_x25519 = config.curve_preferences.length() == 0 or tls_int_in_list(config.curve_preferences, 29)
    if include_x25519 then {
        let share = bytes.new()
        tls_append_u16(share, 36)
        tls_append_u16(share, 29)
        tls_append_u16(share, 32)
        bytes.append_bytes(share, public_key)
        tls_append_u16(extensions, 51)
        tls_append_u16(extensions, bytes.length(share))
        bytes.append_bytes(extensions, share)
    }
    when ech_extension is {
        Option.some(value: ech_data) => {
            tls_append_u16(extensions, 0xfe0d)
            tls_append_u16(extensions, bytes.length(ech_data))
            bytes.append_bytes(extensions, ech_data)
        }
        Option.none => { }
    }
    tls_append_u16(body, bytes.length(extensions))
    bytes.append_bytes(body, extensions)
    let message = bytes.new()
    bytes.append(message, TLS_HANDSHAKE_CLIENT_HELLO)
    tls_append_u24(message, bytes.length(body))
    bytes.append_bytes(message, body)
    return message
}

function tls_build_client_hello(config: TlsConfig, client_random: Bytes, public_key: Bytes) -> Bytes {
    return tls_build_client_hello_core(config, config.server_name, client_random, public_key, Option.none)
}

function tls_build_client_hello_quic(config: TlsConfig, client_random: Bytes, public_key: Bytes, transport_params: Bytes) -> Bytes {
    let body = bytes.new()
    tls_append_u16(body, TLS_VERSION_TLS12)
    bytes.append_bytes(body, client_random)
    bytes.append(body, 0)
    let mutable suites: [integer] = []
    if config.cipher_suites.length() > 0 then {
        let mutable cs_i = 0
        while cs_i < config.cipher_suites.length() {
            let candidate = config.cipher_suites[cs_i]
            if candidate == TLS_AES_128_GCM_SHA256 or candidate == TLS_CHACHA20_POLY1305_SHA256 then {
                suites.push(candidate)
            }
            cs_i += 1
        }
    }
    if suites.length() == 0 then {
        suites.push(TLS_AES_128_GCM_SHA256)
        suites.push(TLS_CHACHA20_POLY1305_SHA256)
    }
    tls_append_u16(body, suites.length() * 2)
    let mutable cs_j = 0
    while cs_j < suites.length() {
        tls_append_u16(body, suites[cs_j])
        cs_j += 1
    }
    bytes.append(body, 1)
    bytes.append(body, 0)
    let extensions = bytes.new()
    if config.server_name.length() > 0 then {
        let name_bytes = bytes.from_string(config.server_name)
        let ext = bytes.new()
        tls_append_u16(ext, bytes.length(name_bytes) + 3)
        bytes.append(ext, 0)
        tls_append_u16(ext, bytes.length(name_bytes))
        bytes.append_bytes(ext, name_bytes)
        tls_append_u16(extensions, 0)
        tls_append_u16(extensions, bytes.length(ext))
        bytes.append_bytes(extensions, ext)
    }
    let groups = bytes.new()
    if config.curve_preferences.length() > 0 then {
        tls_append_u16(groups, config.curve_preferences.length() * 2)
        let mutable gi = 0
        while gi < config.curve_preferences.length() {
            tls_append_u16(groups, config.curve_preferences[gi])
            gi += 1
        }
    } else {
        tls_append_u16(groups, 2)
        tls_append_u16(groups, 29)
    }
    tls_append_u16(extensions, 10)
    tls_append_u16(extensions, bytes.length(groups))
    bytes.append_bytes(extensions, groups)
    let sig_algs = bytes.new()
    let scheme_list = tls_signature_scheme_preferences()
    tls_append_u16(sig_algs, scheme_list.length() * 2)
    let mutable si = 0
    while si < scheme_list.length() {
        tls_append_u16(sig_algs, scheme_list[si])
        si += 1
    }
    tls_append_u16(extensions, 13)
    tls_append_u16(extensions, bytes.length(sig_algs))
    bytes.append_bytes(extensions, sig_algs)
    let versions = bytes.new()
    bytes.append(versions, 2)
    tls_append_u16(versions, TLS_VERSION_TLS13)
    tls_append_u16(extensions, 43)
    tls_append_u16(extensions, bytes.length(versions))
    bytes.append_bytes(extensions, versions)
    if config.next_protos.length() > 0 then {
        let proto_list = bytes.new()
        let mutable pi = 0
        while pi < config.next_protos.length() {
            let proto_bytes = bytes.from_string(config.next_protos[pi])
            bytes.append(proto_list, bytes.length(proto_bytes) & 255)
            bytes.append_bytes(proto_list, proto_bytes)
            pi += 1
        }
        let alpn_ext = bytes.new()
        tls_append_u16(alpn_ext, bytes.length(proto_list))
        bytes.append_bytes(alpn_ext, proto_list)
        tls_append_u16(extensions, 16)
        tls_append_u16(extensions, bytes.length(alpn_ext))
        bytes.append_bytes(extensions, alpn_ext)
    }
    let share = bytes.new()
    tls_append_u16(share, 36)
    tls_append_u16(share, 29)
    tls_append_u16(share, 32)
    bytes.append_bytes(share, public_key)
    tls_append_u16(extensions, 51)
    tls_append_u16(extensions, bytes.length(share))
    bytes.append_bytes(extensions, share)
    tls_append_u16(extensions, 57)
    tls_append_u16(extensions, bytes.length(transport_params))
    bytes.append_bytes(extensions, transport_params)
    tls_append_u16(body, bytes.length(extensions))
    bytes.append_bytes(body, extensions)
    let message = bytes.new()
    bytes.append(message, TLS_HANDSHAKE_CLIENT_HELLO)
    tls_append_u24(message, bytes.length(body))
    bytes.append_bytes(message, body)
    return message
}

function tls_parse_server_hello(body: Bytes) -> Result<TlsServerHello, Error> {
    if bytes.length(body) < 38 then {
        return Result.error(problem: tls_protocol_error("tls: truncated ServerHello"))
    }
    let legacy_version = tls_u16(body, 0)
    let mutable pos = 34
    let session_id_length = _runtime_bytes_get(body, pos) & 255
    if session_id_length > 32 then {
        return Result.error(problem: tls_protocol_error("tls: invalid ServerHello session ID"))
    }
    pos += 1 + session_id_length
    if pos + 5 > bytes.length(body) then {
        return Result.error(problem: tls_protocol_error("tls: truncated ServerHello"))
    }
    let cipher_suite = tls_u16(body, pos)
    pos += 3
    let extensions_length = tls_u16(body, pos)
    pos += 2
    let mutable selected_version = 0
    let mutable seen_supported_version = false
    let mutable key_share = bytes.new()
    let mutable seen_key_share = false
    let mutable selected_protocol = ""
    let mutable seen_alpn = false
    let end = pos + extensions_length
    if end > bytes.length(body) then {
        return Result.error(problem: tls_protocol_error("tls: truncated ServerHello extensions"))
    }
    if end != bytes.length(body) then {
        return Result.error(problem: tls_protocol_error("tls: malformed ServerHello extensions"))
    }
    while pos + 4 <= end {
        let ext_type = tls_u16(body, pos)
        let ext_length = tls_u16(body, pos + 2)
        pos += 4
        if pos + ext_length > end then {
            return Result.error(problem: tls_protocol_error("tls: malformed ServerHello extension"))
        }
        if ext_type == 43 then {
            if seen_supported_version then {
                return Result.error(problem: tls_protocol_error("tls: duplicate ServerHello supported_versions extension"))
            }
            seen_supported_version = true
            if ext_length != 2 then {
                return Result.error(problem: tls_protocol_error("tls: malformed supported_versions extension"))
            }
            selected_version = tls_u16(body, pos)
        }
        if ext_type == 51 then {
            if seen_key_share then {
                return Result.error(problem: tls_protocol_error("tls: duplicate ServerHello key_share extension"))
            }
            seen_key_share = true
            if ext_length < 4 then {
                return Result.error(problem: tls_protocol_error("tls: malformed key_share extension"))
            }
            let group = tls_u16(body, pos)
            let key_length = tls_u16(body, pos + 2)
            if 4 + key_length != ext_length then {
                return Result.error(problem: tls_protocol_error("tls: malformed key_share extension"))
            }
            if group == 29 and key_length == 32 then {
                key_share = bytes.slice(body, pos + 4, pos + 4 + key_length)
            } else {
                return Result.error(problem: tls_protocol_error("tls: server did not provide an X25519 key share"))
            }
        }
        if ext_type == 16 then {
            if seen_alpn then {
                return Result.error(problem: tls_protocol_error("tls: duplicate ServerHello ALPN extension"))
            }
            seen_alpn = true
            if ext_length < 3 then {
                return Result.error(problem: tls_protocol_error("tls: malformed ALPN extension"))
            }
            let list_length = tls_u16(body, pos)
            let name_len = _runtime_bytes_get(body, pos + 2) & 255
            if name_len == 0 or list_length + 2 != ext_length or 1 + name_len != list_length then {
                return Result.error(problem: tls_protocol_error("tls: malformed ALPN extension"))
            }
            let chosen = bytes.slice(body, pos + 3, pos + 3 + name_len)
            when bytes.to_string(chosen) is {
                Result.ok(value: text) => { selected_protocol = text }
                Result.error(problem: _) => { return Result.error(problem: tls_protocol_error("tls: malformed ALPN protocol")) }
            }
        }
        pos += ext_length
    }
    if pos != end then {
        return Result.error(problem: tls_protocol_error("tls: malformed ServerHello extensions"))
    }
    if not seen_supported_version then {
        return Result.error(problem: tls_protocol_error("tls: server does not support TLS 1.3"))
    }
    if selected_version != TLS_VERSION_TLS13 then {
        return Result.error(problem: tls_protocol_error("tls: server does not support TLS 1.3"))
    }
    if not seen_key_share or bytes.length(key_share) != 32 then {
        return Result.error(problem: tls_protocol_error("tls: server did not provide an X25519 key share"))
    }
    if cipher_suite != TLS_AES_128_GCM_SHA256 and cipher_suite != TLS_CHACHA20_POLY1305_SHA256 then {
        return Result.error(problem: tls_protocol_error("tls: server selected an unsupported cipher suite"))
    }
    return Result.ok(value: TlsServerHello(cipher_suite: cipher_suite, key_share: key_share, legacy_version: legacy_version, negotiated_protocol: selected_protocol))
}

// ------------------------------------------------------------- handshake messages

function tls_next_message(mutable buffer: Bytes) -> Option<Bytes> {
    if bytes.length(buffer) < 4 then {
        return Option.none
    }
    let message_length = tls_u24(buffer, 1)
    let total = 4 + message_length
    if bytes.length(buffer) < total then {
        return Option.none
    }
    let message = bytes.slice(buffer, 0, total)
    buffer = bytes.slice(buffer, total, bytes.length(buffer))
    return Option.some(value: message)
}

function tls_message_type(message: Bytes) -> integer {
    return _runtime_bytes_get(message, 0) & 255
}

function tls_parse_certificates(body: Bytes) -> Result<TlsCertificateMessage, Error> {
    if bytes.length(body) < 4 then {
        return Result.error(problem: tls_protocol_error("tls: truncated Certificate message"))
    }
    let context_length = _runtime_bytes_get(body, 0) & 255
    let list_start = 1 + context_length
    if list_start + 3 > bytes.length(body) then {
        return Result.error(problem: tls_protocol_error("tls: truncated Certificate message"))
    }
    let list_length = tls_u24(body, list_start)
    let mutable pos = list_start + 3
    let end = pos + list_length
    if end > bytes.length(body) then {
        return Result.error(problem: tls_protocol_error("tls: truncated certificate list"))
    }
    if end != bytes.length(body) then {
        return Result.error(problem: tls_protocol_error("tls: malformed certificate list"))
    }
    let mutable certificates: [X509Certificate] = []
    let mutable ocsp_response = bytes.new()
    let mutable scts: [[Bytes]] = []
    while pos + 3 <= end {
        let cert_length = tls_u24(body, pos)
        pos += 3
        if cert_length == 0 then {
            return Result.error(problem: tls_protocol_error("tls: empty certificate entry"))
        }
        if pos + cert_length > end then {
            return Result.error(problem: tls_protocol_error("tls: truncated certificate entry"))
        }
        let der = bytes.slice(body, pos, pos + cert_length)
        let parsed = x509.parse_certificate(der)
        when parsed is {
            Result.error(problem: e) => { return Result.error(problem: tls_protocol_error("tls: invalid server certificate: " + e.message)) }
            Result.ok(value: cert) => { certificates.push(cert) }
        }
        pos += cert_length
        if pos + 2 > end then {
            return Result.error(problem: tls_protocol_error("tls: truncated certificate extensions"))
        }
        let ext_length = tls_u16(body, pos)
        pos += 2
        if pos + ext_length > end then {
            return Result.error(problem: tls_protocol_error("tls: truncated certificate extensions"))
        }
        let ext_end = pos + ext_length
        let is_leaf = certificates.length() == 1
        let mutable ep = pos
        while ep + 4 <= ext_end {
            let ext_type = tls_u16(body, ep)
            let elen = tls_u16(body, ep + 2)
            ep += 4
            if ep + elen > ext_end then {
                return Result.error(problem: tls_protocol_error("tls: truncated certificate extension"))
            }
            if is_leaf then {
                if ext_type == 5 then {
                    if elen < 4 then {
                        return Result.error(problem: tls_protocol_error("tls: malformed status_request extension"))
                    }
                    let status_type = _runtime_bytes_get(body, ep) & 255
                    let resp_len = tls_u24(body, ep + 1)
                    if status_type != 1 or resp_len == 0 or 4 + resp_len != elen then {
                        return Result.error(problem: tls_protocol_error("tls: malformed status_request extension"))
                    }
                    ocsp_response = bytes.slice(body, ep + 4, ep + 4 + resp_len)
                } else if ext_type == 18 then {
                    if elen < 2 then {
                        return Result.error(problem: tls_protocol_error("tls: malformed SCT extension"))
                    }
                    let list_len = tls_u16(body, ep)
                    if 2 + list_len != elen or list_len == 0 then {
                        return Result.error(problem: tls_protocol_error("tls: malformed SCT extension"))
                    }
                    let mutable sp = ep + 2
                    let sct_end = ep + 2 + list_len
                    while sp + 2 <= sct_end {
                        let sct_len = tls_u16(body, sp)
                        sp += 2
                        if sp + sct_len > sct_end or sct_len == 0 then {
                            return Result.error(problem: tls_protocol_error("tls: malformed SCT entry"))
                        }
                        scts.push(bytes.slice(body, sp, sp + sct_len))
                        sp += sct_len
                    }
                    if sp != sct_end then {
                        return Result.error(problem: tls_protocol_error("tls: malformed SCT extension"))
                    }
                }
            }
            ep += elen
        }
        if ep != ext_end then {
            return Result.error(problem: tls_protocol_error("tls: malformed certificate extensions"))
        }
        pos = ext_end
    }
    if pos != end then {
        return Result.error(problem: tls_protocol_error("tls: malformed certificate list"))
    }
    if certificates.length() == 0 then {
        return Result.error(problem: tls_protocol_error("tls: server sent no certificates"))
    }
    return Result.ok(value: TlsCertificateMessage(certificates: certificates, ocsp_response: ocsp_response, signed_certificate_timestamps: scts))
}

function tls_parse_certificate_request(body: Bytes, version: integer) -> Result<TlsCertificateRequestInfo, Error> {
    if bytes.length(body) < 3 then {
        return Result.error(problem: tls_protocol_error("tls: truncated CertificateRequest"))
    }
    let context_len = _runtime_bytes_get(body, 0) & 255
    let mutable pos = 1 + context_len
    if pos + 2 > bytes.length(body) then {
        return Result.error(problem: tls_protocol_error("tls: truncated CertificateRequest"))
    }
    let extensions_len = tls_u16(body, pos)
    pos += 2
    let end = pos + extensions_len
    if end > bytes.length(body) then {
        return Result.error(problem: tls_protocol_error("tls: truncated CertificateRequest extensions"))
    }
    if end != bytes.length(body) then {
        return Result.error(problem: tls_protocol_error("tls: malformed CertificateRequest extensions"))
    }
    let mutable acceptable_cas: [[Bytes]] = []
    let mutable schemes: [integer] = []
    while pos + 4 <= end {
        let ext_type = tls_u16(body, pos)
        let ext_len = tls_u16(body, pos + 2)
        pos += 4
        if pos + ext_len > end then {
            return Result.error(problem: tls_protocol_error("tls: truncated CertificateRequest extension"))
        }
        let ext_data = bytes.slice(body, pos, pos + ext_len)
        pos += ext_len
        if ext_type == 13 and ext_len >= 2 then {
            let list_len = tls_u16(ext_data, 0)
            let mutable p = 2
            let mutable list_end = 2 + list_len
            if list_end > ext_len then { list_end = ext_len }
            while p + 2 <= list_end {
                schemes.push(tls_u16(ext_data, p))
                p += 2
            }
        } else if ext_type == 47 and ext_len >= 2 then {
            let list_len = tls_u16(ext_data, 0)
            let mutable p = 2
            let mutable list_end = 2 + list_len
            if list_end > ext_len then { list_end = ext_len }
            while p + 2 <= list_end {
                let dn_len = tls_u16(ext_data, p)
                p += 2
                if p + dn_len > list_end then {
                    p = list_end
                } else {
                    acceptable_cas.push(bytes.slice(ext_data, p, p + dn_len))
                    p += dn_len
                }
            }
        }
    }
    if pos != end then {
        return Result.error(problem: tls_protocol_error("tls: malformed CertificateRequest extensions"))
    }
    return Result.ok(value: TlsCertificateRequestInfo(acceptable_cas: acceptable_cas, signature_schemes: schemes, version: version, context: tls_context_background()))
}

function tls_parse_client_certificates(body: Bytes) -> Result<TlsCertificateMessage, Error> {
    if bytes.length(body) < 4 then {
        return Result.error(problem: tls_protocol_error("tls: truncated client Certificate message"))
    }
    let context_length = _runtime_bytes_get(body, 0) & 255
    if context_length != 0 then {
        return Result.error(problem: tls_protocol_error("tls: client Certificate message context mismatch"))
    }
    let list_length = tls_u24(body, 1)
    let mutable pos = 4
    let end = pos + list_length
    if end > bytes.length(body) then {
        return Result.error(problem: tls_protocol_error("tls: truncated client certificate list"))
    }
    if end != bytes.length(body) then {
        return Result.error(problem: tls_protocol_error("tls: malformed client certificate list"))
    }
    let mutable certificates: [X509Certificate] = []
    while pos + 3 <= end {
        let cert_length = tls_u24(body, pos)
        pos += 3
        if cert_length == 0 or pos + cert_length > end then {
            return Result.error(problem: tls_protocol_error("tls: truncated client certificate entry"))
        }
        let der = bytes.slice(body, pos, pos + cert_length)
        let parsed = x509.parse_certificate(der)
        when parsed is {
            Result.error(problem: e) => { return Result.error(problem: tls_protocol_error("tls: invalid client certificate: " + e.message)) }
            Result.ok(value: cert) => { certificates.push(cert) }
        }
        pos += cert_length
        if pos + 2 > end then {
            return Result.error(problem: tls_protocol_error("tls: truncated client certificate extensions"))
        }
        let ext_length = tls_u16(body, pos)
        pos += 2
        if pos + ext_length > end then {
            return Result.error(problem: tls_protocol_error("tls: truncated client certificate extensions"))
        }
        pos += ext_length
    }
    if pos != end then {
        return Result.error(problem: tls_protocol_error("tls: malformed client certificate list"))
    }
    return Result.ok(value: TlsCertificateMessage(certificates: certificates, ocsp_response: bytes.new(), signed_certificate_timestamps: []))
}

function tls_certificate_request_info_context(info: TlsCertificateRequestInfo) -> TlsContext {
    return info.context
}

function tls_client_hello_info_context(hello: TlsClientHello) -> TlsContext {
    return tls_context_background()
}

function tls_cert_leaf_signature_schemes(leaf: X509Certificate) -> [integer] {
    let mutable schemes: [integer] = []
    if leaf.public_key.algorithm == "Ed25519" then {
        schemes.push(0x0807)
    } else if leaf.public_key.algorithm == "ECDSA" then {
        if leaf.public_key.curve == "P-256" then { schemes.push(0x0403) }
        if leaf.public_key.curve == "P-384" then { schemes.push(0x0503) }
        if leaf.public_key.curve == "P-521" then { schemes.push(0x0603) }
    } else if leaf.public_key.algorithm == "RSA" then {
        schemes.push(0x0401)
        schemes.push(0x0501)
        schemes.push(0x0601)
        schemes.push(0x0804)
        schemes.push(0x0805)
        schemes.push(0x0806)
    }
    return schemes
}

function tls_int_lists_intersect(first: [integer], second: [integer]) -> boolean {
    let mutable i = 0
    while i < first.length() {
        if tls_int_in_list(second, first[i]) then { return true }
        i += 1
    }
    return false
}

function tls_certificate_request_info_supports_certificate(info: TlsCertificateRequestInfo, cert: TlsCertificate) -> Result<unit, Error> {
    if not tls_key_matches_certificate(cert) then {
        return Result.error(problem: tls_error("tls: certificate private key does not match public key"))
    }
    let leaf_schemes = tls_cert_leaf_signature_schemes(cert.leaf)
    let mutable allowed = leaf_schemes
    if cert.supported_signature_algorithms.length() > 0 then {
        allowed = cert.supported_signature_algorithms
    }
    if info.signature_schemes.length() == 0 or not tls_int_lists_intersect(allowed, info.signature_schemes) then {
        return Result.error(problem: tls_error("tls: certificate does not support any requested signature scheme"))
    }
    if info.acceptable_cas.length() > 0 then {
        let mutable issuer_ok = false
        let mutable i = 0
        while i < info.acceptable_cas.length() {
            let ca = info.acceptable_cas[i]
            if bytes.equal(cert.leaf.issuer_raw, ca) then { issuer_ok = true }
            let mutable ci = 0
            while ci < cert.chain.length() {
                if bytes.equal(cert.chain[ci].subject_raw, ca) then { issuer_ok = true }
                ci += 1
            }
            i += 1
        }
        if not issuer_ok then {
            return Result.error(problem: tls_error("tls: certificate issuer is not in acceptable CAs"))
        }
    }
    return Result.ok(value: ())
}

function tls_client_hello_info_supports_certificate(hello: TlsClientHello, cert: TlsCertificate) -> Result<unit, Error> {
    let mutable empty_cas: [[Bytes]] = []
    let info = TlsCertificateRequestInfo(acceptable_cas: empty_cas, signature_schemes: hello.signature_schemes, version: TLS_VERSION_TLS13, context: tls_context_background())
    return tls_certificate_request_info_supports_certificate(info, cert)
}

// Signature schemes offered in the ClientHello signature_algorithms
// extension, mirroring what this implementation can verify.  TLS 1.3
// CertificateVerify permits ECDSA (P-256/P-384/P-521), Ed25519, and RSASSA-PSS
// with SHA-256/384/512 (the certificate's SPKI algorithm must be RSA or
// RSASSA-PSS); legacy PKCS#1 v1.5 schemes are not valid in TLS 1.3
// CertificateVerify but are retained for parsing client hellos that include
// them.
function tls_signature_scheme_preferences() -> [integer] {
    let mutable schemes: [integer] = []
    schemes.push(0x0807)
    schemes.push(0x0804)
    schemes.push(0x0805)
    schemes.push(0x0806)
    schemes.push(0x0403)
    schemes.push(0x0503)
    schemes.push(0x0603)
    return schemes
}

function tls_scheme_is_pss(scheme: integer) -> boolean {
    return scheme == 0x0804 or scheme == 0x0805 or scheme == 0x0806 or scheme == 0x0809 or scheme == 0x080a or scheme == 0x080b
}

function tls_scheme_is_rsa_pkcs1(scheme: integer) -> boolean {
    return scheme == 0x0401 or scheme == 0x0501 or scheme == 0x0601
}

function tls_scheme_hash_name(scheme: integer) -> string {
    if scheme == 0x0805 or scheme == 0x0501 or scheme == 0x0503 or scheme == 0x080a then { return "SHA-384" }
    if scheme == 0x0806 or scheme == 0x0601 or scheme == 0x0603 or scheme == 0x080b then { return "SHA-512" }
    return "SHA-256"
}

function tls_scheme_cert_algorithm(scheme: integer) -> string {
    if scheme == 0x0804 or scheme == 0x0805 or scheme == 0x0806 then { return "RSASSA-PSS" }
    if scheme == 0x0809 or scheme == 0x080a or scheme == 0x080b then { return "RSASSA-PSS-PSS" }
    if scheme == 0x0807 then { return "Ed25519" }
    if scheme == 0x0403 or scheme == 0x0503 or scheme == 0x0603 then { return "ECDSA" }
    if tls_scheme_is_rsa_pkcs1(scheme) then { return "RSA-PKCS1" }
    return ""
}

// Reports whether a certificate public key can produce the scheme's
// signature: rsa_pss_rsae_* require an rsaEncryption key, rsa_pss_pss_*
// require an RSASSA-PSS key, ecdsa_* require an ECDSA key on the matching
// curve.
function tls_scheme_matches_key(scheme: integer, leaf: X509Certificate) -> boolean {
    let pk = leaf.public_key
    if scheme == 0x0804 or scheme == 0x0805 or scheme == 0x0806 then {
        return pk.algorithm == "RSA" or pk.algorithm == "RSAPSS"
    }
    if scheme == 0x0809 or scheme == 0x080a or scheme == 0x080b then {
        return pk.algorithm == "RSAPSS"
    }
    if tls_scheme_is_rsa_pkcs1(scheme) then {
        return pk.algorithm == "RSA"
    }
    if scheme == 0x0807 then { return pk.algorithm == "Ed25519" }
    if scheme == 0x0403 then { return pk.algorithm == "ECDSA" and pk.curve == "P-256" }
    if scheme == 0x0503 then { return pk.algorithm == "ECDSA" and pk.curve == "P-384" }
    if scheme == 0x0603 then { return pk.algorithm == "ECDSA" and pk.curve == "P-521" }
    return false
}

function tls_verify_certificate_verify_digest(leaf: X509Certificate, scheme: integer, signature: Bytes, content: Bytes) -> boolean {
    let pk = leaf.public_key
    let hash_kind = tls_scheme_hash_name(scheme)
    if scheme == 0x0807 then {
        if pk.algorithm != "Ed25519" then { return false }
        return ed25519.verify(pk.raw, content, signature)
    }
    if scheme == 0x0403 or scheme == 0x0503 or scheme == 0x0603 then {
        if pk.algorithm != "ECDSA" then { return false }
        let mutable curve_name = "P-256"
        if scheme == 0x0503 then { curve_name = "P-384" }
        if scheme == 0x0603 then { curve_name = "P-521" }
        if pk.curve != curve_name then { return false }
        let digest = x509.hash_data(hash_kind, content)
        return x509.ecdsa_verify_digest(curve_name, pk.ec_x, pk.ec_y, digest, signature)
    }
    if tls_scheme_is_pss(scheme) then {
        if not tls_scheme_matches_key(scheme, leaf) then { return false }
        let pub = rsa.public_key(pk.rsa_n, pk.rsa_e)
        let digest = x509.hash_data(hash_kind, content)
        let verified = rsa.verify_pss(pub, hash_kind, digest, signature, RSA_PSS_SALT_LENGTH_AUTO)
        when verified is {
            Result.ok(value: u) => { return true }
            Result.error(problem: e) => { return false }
        }
    }
    if tls_scheme_is_rsa_pkcs1(scheme) then {
        if pk.algorithm != "RSA" then { return false }
        let pub = rsa.public_key(pk.rsa_n, pk.rsa_e)
        let verified = rsa.verify_hash(pub, hash_kind, content, signature)
        when verified is {
            Result.ok(value: u) => { return true }
            Result.error(problem: e) => { return false }
        }
    }
    return false
}

function tls_verify_certificate_verify(leaf: X509Certificate, scheme: integer, signature: Bytes, content: Bytes) -> boolean {
    return tls_verify_certificate_verify_digest(leaf, scheme, signature, content)
}

function tls_certificate_verify_content(transcript: Bytes) -> Bytes {
    let content = bytes.new()
    let mutable i = 0
    while i < 64 {
        bytes.append(content, 32)
        i += 1
    }
    bytes.append_string(content, "TLS 1.3, server CertificateVerify")
    bytes.append(content, 0)
    bytes.append_bytes(content, crypto.sha256(transcript))
    return content
}

function tls_client_certificate_verify_content(transcript: Bytes) -> Bytes {
    let content = bytes.new()
    let mutable i = 0
    while i < 64 {
        bytes.append(content, 32)
        i += 1
    }
    bytes.append_string(content, "TLS 1.3, client CertificateVerify")
    bytes.append(content, 0)
    bytes.append_bytes(content, crypto.sha256(transcript))
    return content
}

function tls_handshake_keys(shared_secret: Bytes, transcript: Bytes) -> Result<(Bytes, Bytes), Error> {
    let empty = bytes.new()
    let zeros = tls_zero_bytes(32)
    let early_secret = crypto.hkdf_extract(empty, zeros)
    let derived_early = tls_derive_secret(early_secret, "derived", empty)
    when derived_early is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: d1) => {
            let handshake_secret = crypto.hkdf_extract(d1, shared_secret)
            let chs = tls_derive_secret(handshake_secret, "c hs traffic", transcript)
            let shs = tls_derive_secret(handshake_secret, "s hs traffic", transcript)
            when chs is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: client_secret) => {
                    when shs is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: server_secret) => {
                            return Result.ok(value: (client_secret, server_secret))
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: tls_protocol_error("tls: handshake key derivation failed"))
}

function tls_application_keys(handshake_secret: Bytes, transcript: Bytes) -> Result<(Bytes, Bytes), Error> {
    let empty = bytes.new()
    let zeros = tls_zero_bytes(32)
    let derived = tls_derive_secret(handshake_secret, "derived", empty)
    when derived is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: d2) => {
            let master_secret = crypto.hkdf_extract(d2, zeros)
            let cap = tls_derive_secret(master_secret, "c ap traffic", transcript)
            let sap = tls_derive_secret(master_secret, "s ap traffic", transcript)
            when cap is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: c_app) => {
                    when sap is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: s_app) => { return Result.ok(value: (c_app, s_app)) }
                    }
                }
            }
        }
    }
    return Result.error(problem: tls_protocol_error("tls: application key derivation failed"))
}

// Validates the leaf certificate validity window.  Uses config.time (unix
// seconds) when supplied; otherwise the current UTC time from the runtime.
function tls_certificate_time_check(leaf: X509Certificate, config: TlsConfig) -> Result<unit, Error> {
    let mutable now_sec = 0
    let has_fixed = config.time != Option.none
    if has_fixed then {
        now_sec = tls_config_now(config)
    } else {
        let wall = _runtime_time_wall_ns() as integer
        now_sec = wall / 1000000000
    }
    if now_sec == 0 then {
        return Result.ok(value: ())
    }
    let (year, month, day, hour, minute, second, offset) = _runtime_time_utc_parts(now_sec)
    let now_text = tls_format_utc_seconds(year, month, day, hour, minute, second)
    if now_text < leaf.not_before or now_text > leaf.not_after then {
        return Result.error(problem: tls_error("x509: certificate has expired or is not yet valid"))
    }
    return Result.ok(value: ())
}

function tls_format_utc_seconds(year: integer, month: integer, day: integer, hour: integer, minute: integer, second: integer) -> string {
    let y = string(year)
    let mutable out = ""
    if y.length() < 4 then {
        let mutable pad = 4 - y.length()
        while pad > 0 {
            out = out + "0"
            pad -= 1
        }
    }
    out = out + y + "-" + tls_two_digits(month) + "-" + tls_two_digits(day) + "T" + tls_two_digits(hour) + ":" + tls_two_digits(minute) + ":" + tls_two_digits(second) + "Z"
    return out
}

function tls_two_digits(value: integer) -> string {
    if value < 10 then {
        return "0" + string(value)
    }
    return string(value)
}

function tls_verify_finished(secret: Bytes, transcript: Bytes, verify_data: Bytes) -> boolean {
    let empty = bytes.new()
    let key_result = tls_hkdf_expand_label(secret, "finished", empty, 32)
    when key_result is {
        Result.ok(value: finished_key) => {
            let expected = crypto.hmac_sha256(finished_key, crypto.sha256(transcript))
            return crypto.constant_time_equal(expected, verify_data)
        }
        Result.error(problem: e) => { return false }
    }
    return false
}

function tls_verify_server_certificate_chain(certificates: [X509Certificate], roots_config: X509CertPool, server_name: string, config: TlsConfig) -> Result<unit, Error> {
    let mutable roots = roots_config
    if roots.certs.length() == 0 then {
        when x509.system_cert_pool() is {
            Result.ok(value: system_pool) => { roots = system_pool }
            Result.error(problem: e) => {
                return Result.error(problem: tls_certificate_verification_error(certificates, "x509: no trusted CA certificates configured; " + e.message))
            }
        }
    }
    let mutable intermediates = x509.new_cert_pool()
    let mutable idx = 1
    while idx < certificates.length() {
        x509.cert_pool_add_cert(intermediates, certificates[idx])
        idx += 1
    }
    let not_after_check = tls_certificate_time_check(certificates[0], config)
    when not_after_check is {
        Result.error(problem: e) => { return Result.error(problem: tls_certificate_verification_error(certificates, e.message)) }
        Result.ok(value: _) => { }
    }
    let mutable verify_opts = x509.verify_options()
    verify_opts.roots = roots
    verify_opts.intermediates = intermediates
    verify_opts.dns_name = server_name
    verify_opts.current_time = ""
    let mutable verify_usages: [integer] = []
    verify_usages.push(x509.EXT_KEY_USAGE_SERVER_AUTH)
    verify_opts.key_usages = verify_usages
    let verified_chain = x509.certificate_verify_with_options(certificates[0], verify_opts)
    when verified_chain is {
        Result.error(problem: e) => { return Result.error(problem: tls_certificate_verification_error(certificates, "x509: " + e.message)) }
        Result.ok(value: _) => { }
    }
    return Result.ok(value: ())
}

function tls_client_handshake(stream: TcpStream, config: TlsConfig) -> Result<TlsConn, Error> {
    if not tls_config_version_allows_tls13(config) then {
        return Result.error(problem: tls_protocol_error("tls: no supported versions satisfy MinVersion and MaxVersion"))
    }
    let ech_check = tls_config_validate_client_ech(config)
    when ech_check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let random_result = tls_config_random(config, 32)
    let scalar_result = tls_config_random(config, 32)
    let mutable client_random = bytes.new()
    let mutable scalar = bytes.new()
    when random_result is {
        Result.ok(value: r) => { client_random = r }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when scalar_result is {
        Result.ok(value: r) => { scalar = r }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let public_result = x25519.scalarmult_base(scalar)
    when public_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: public_key) => {
            let mutable ech_attempted = false
            let mutable ech_accepted = false
            let mutable ech_rejected = false
            let mutable ech_inner_message = bytes.new()
            let mutable ech_inner_random = bytes.new()
            let mutable ech_outer_message = bytes.new()
            let mutable ech_public_name = ""
            let mutable ech_retry_config_list = bytes.new()
            let mutable client_hello = bytes.new()
            if bytes.length(config.encrypted_client_hello_config_list) > 0 then {
                let configs_result = tls_ech.parse_config_list_valid(config.encrypted_client_hello_config_list)
                let mutable ech_configs: [TlsECHConfig] = []
                when configs_result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: configs) => { ech_configs = configs }
                }
                let selected = tls_ech.select_config(ech_configs)
                when selected is {
                    Option.none => { return Result.error(problem: tls_error("tls: no supported ECHConfig")) }
                    Option.some(value: selection) => {
                        ech_attempted = true
                        let ech_config = selection.config
                        ech_public_name = ech_config.public_name
                        let inner_random_result = tls_config_random(config, 32)
                        let mutable inner_random = bytes.new()
                        when inner_random_result is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: r) => { inner_random = r }
                        }
                        ech_inner_random = inner_random
                        let inner_message = tls_build_client_hello_core(config, config.server_name, inner_random, public_key, Option.some(value: tls_ech.extension_inner()))
                        ech_inner_message = inner_message
                        let inner_body = bytes.slice(inner_message, 4, bytes.length(inner_message))
                        let server_name_length = config.server_name.length()
                        let padded = tls_ech.pad_inner_hello(inner_body, ech_config.max_name_length, server_name_length, server_name_length > 0)
                        let sender_result = tls_ech.new_sender(selection)
                        let mutable sender_ctx = TlsECHClientSender(config_id: 0, kdf_id: 0, aead_id: 0, enc: bytes.new(), sender: HpkeSender(ctx: HpkeContext(suite_id: bytes.new(), kem_id: 0, kdf_id: 0, aead_id: 0, key: bytes.new(), base_nonce: bytes.new(), exporter_secret: bytes.new()), seq: 0))
                        when sender_result is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: s) => { sender_ctx = s }
                        }
                        let placeholder = tls_ech.zeros(bytes.length(padded) + 16)
                        let outer_extension = tls_ech.extension_outer(ech_config.config_id, selection.kdf_id, selection.aead_id, sender_ctx.enc, placeholder)
                        let outer_message = tls_build_client_hello_core(config, ech_config.public_name, client_random, public_key, Option.some(value: outer_extension))
                        let outer_body = bytes.slice(outer_message, 4, bytes.length(outer_message))
                        let aad_result = tls_ech.outer_aad(outer_body)
                        let mutable aad = bytes.new()
                        when aad_result is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: a) => { aad = a }
                        }
                        let sealed_result = tls_ech.seal(sender_ctx, aad, padded)
                        let mutable sealed = bytes.new()
                        when sealed_result is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: s) => { sealed = s }
                        }
                        let installed_result = tls_ech.install_outer_payload(outer_body, sealed)
                        let mutable installed = bytes.new()
                        when installed_result is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: b) => { installed = b }
                        }
                        let final_message = bytes.new()
                        bytes.append(final_message, TLS_HANDSHAKE_CLIENT_HELLO)
                        tls_append_u24(final_message, bytes.length(installed))
                        bytes.append_bytes(final_message, installed)
                        client_hello = final_message
                        ech_outer_message = final_message
                    }
                }
            } else {
                client_hello = tls_build_client_hello(config, client_random, public_key)
            }
            let sent = tls_write_record(stream, TLS_RECORD_HANDSHAKE, TLS_VERSION_TLS10, client_hello)
            when sent is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: u) => { }
            }
            let mutable transcript = bytes.copy(client_hello)
            let mutable hs_buffer = bytes.new()
            let mutable server_hello = TlsServerHello(cipher_suite: 0, key_share: bytes.new(), legacy_version: 0, negotiated_protocol: "")
            let mutable got_server_hello = false
            let mutable attempts = 0
            while not got_server_hello and attempts < 32 {
                let rec_result = tls_read_plaintext_record(stream)
                when rec_result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: rec) => {
                        if rec.content_type == TLS_RECORD_HANDSHAKE then {
                            bytes.append_bytes(hs_buffer, rec.data)
                            while not got_server_hello {
                                let next = tls_next_message(hs_buffer)
                                when next is {
                                    Option.some(value: message) => {
                                        hs_buffer = next_remainder(hs_buffer, message)
                                        if tls_message_type(message) == TLS_HANDSHAKE_SERVER_HELLO then {
                                            let body = bytes.slice(message, 4, bytes.length(message))
                                            let parsed = tls_parse_server_hello(body)
                                            when parsed is {
                                                Result.error(problem: e) => { return Result.error(problem: e) }
                                                Result.ok(value: sh) => {
                                                    server_hello = sh
                                                    got_server_hello = true
                                                    if ech_attempted then {
                                                        let modified = bytes.copy(message)
                                                        let mutable zi = 30
                                                        while zi < 38 {
                                                            _runtime_bytes_set(modified, zi, 0)
                                                            zi += 1
                                                        }
                                                        let conf_input = bytes.new()
                                                        bytes.append_bytes(conf_input, ech_inner_message)
                                                        bytes.append_bytes(conf_input, modified)
                                                        let conf_hash = crypto.sha256(conf_input)
                                                        let conf_result = tls_ech.accept_confirmation(ech_inner_random, conf_hash, false)
                                                        let mutable confirmation = bytes.new()
                                                        let mutable conf_ok = false
                                                        when conf_result is {
                                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                                            Result.ok(value: c) => { confirmation = c }
                                                        }
                                                        if bytes.length(confirmation) == 8 then {
                                                            let received = bytes.slice(message, 30, 38)
                                                            if crypto.constant_time_equal(confirmation, received) then { conf_ok = true }
                                                        }
                                                        if conf_ok then {
                                                            ech_accepted = true
                                                            client_random = ech_inner_random
                                                            transcript = bytes.copy(ech_inner_message)
                                                        } else {
                                                            ech_rejected = true
                                                        }
                                                    }
                                                    bytes.append_bytes(transcript, message)
                                                }
                                            }
                                        }
                                    }
                                    Option.none => { break }
                                }
                            }
                        } else {
                            if rec.content_type == TLS_RECORD_ALERT then {
                                return Result.error(problem: tls_protocol_error("tls: server sent alert during handshake"))
                            }
                        }
                    }
                }
                attempts += 1
            }
            if not got_server_hello then {
                return Result.error(problem: tls_protocol_error("tls: server did not send ServerHello"))
            }
            let shared_result = x25519.scalarmult(scalar, server_hello.key_share)
            when shared_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: shared_secret) => {
                    let hs_keys = tls_handshake_keys(shared_secret, transcript)
                    when hs_keys is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: pair) => {
                            let (client_hs_secret, server_hs_secret) = pair
                            let log_chs = tls_config_log_secret(config, "CLIENT_HANDSHAKE_TRAFFIC_SECRET", client_random, client_hs_secret)
                            when log_chs is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: _) => { }
                            }
                            let log_shs = tls_config_log_secret(config, "SERVER_HANDSHAKE_TRAFFIC_SECRET", client_random, server_hs_secret)
                            when log_shs is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: _) => { }
                            }
                            let mutable key_length = 16
                            if server_hello.cipher_suite == TLS_CHACHA20_POLY1305_SHA256 then {
                                key_length = 32
                            }
                            let server_keys_result = tls_traffic_keys(server_hs_secret, key_length)
                            let client_keys_result = tls_traffic_keys(client_hs_secret, key_length)
                            let mutable server_keys = TlsKeySet(key: bytes.new(), iv: bytes.new())
                            let mutable client_keys = TlsKeySet(key: bytes.new(), iv: bytes.new())
                            when server_keys_result is { Result.ok(value: k) => { server_keys = k }
                            Result.error(problem: e) => { return Result.error(problem: e) } }
                            when client_keys_result is { Result.ok(value: k) => { client_keys = k }
                            Result.error(problem: e) => { return Result.error(problem: e) } }
                            let mutable recv_seq = 0
                            let mutable got_encrypted_extensions = false
                            let mutable got_certificate = false
                            let mutable got_certificate_verify = false
                            let mutable got_finished = false
                            let mutable certificates: [X509Certificate] = []
                            let mutable certificate_ocsp = bytes.new()
                            let mutable certificate_scts: [[Bytes]] = []
                            let mutable verified = false
                            let mutable negotiated_protocol = server_hello.negotiated_protocol
                            let mutable cert_requested = false
                            let mutable cert_request_schemes: [integer] = []
                            let mutable cert_request_cas: [[Bytes]] = []
                            let mutable cert_request_context = bytes.new()
                            let mutable flight_attempts = 0
                            while not got_finished and flight_attempts < 64 {
                                let header = tls_read_exact(stream, 5)
                                when header is {
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                    Result.ok(value: h) => {
                                        let record_type = _runtime_bytes_get(h, 0) & 255
                                        let length = tls_u16(h, 3)
                                        let body = tls_read_exact(stream, length)
                                        when body is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: ciphertext) => {
                                                if record_type == TLS_RECORD_CHANGE_CIPHER_SPEC then {
                                                    // compatibility ChangeCipherSpec, ignore
                                                } else {
                                                    if record_type == TLS_RECORD_APPLICATION_DATA then {
                                                        let opened = tls_open_record(server_hello.cipher_suite, server_keys.key, server_keys.iv, recv_seq, h, ciphertext)
                                                        when opened is {
                                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                                            Result.ok(value: inner) => {
                                                                recv_seq += 1
                                                                if inner.content_type == TLS_RECORD_HANDSHAKE then {
                                                                    bytes.append_bytes(hs_buffer, inner.data)
                                                                } else {
                                                                    if inner.content_type == TLS_RECORD_ALERT then {
                                                                        return Result.error(problem: tls_protocol_error("tls: server alert during handshake"))
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                while not got_finished {
                                    let next = tls_next_message(hs_buffer)
                                    when next is {
                                        Option.some(value: message) => {
                                            hs_buffer = next_remainder(hs_buffer, message)
                                            let mtype = tls_message_type(message)
                                            if mtype == TLS_HANDSHAKE_ENCRYPTED_EXTENSIONS then {
                                                bytes.append_bytes(transcript, message)
                                                got_encrypted_extensions = true
                                                let ee_body = bytes.slice(message, 4, bytes.length(message))
                                                if bytes.length(ee_body) >= 2 then {
                                                    let ee_len = tls_u16(ee_body, 0)
                                                    let mutable ep = 2
                                                    let mutable ee_end = 2 + ee_len
                                                    if ee_end > bytes.length(ee_body) then { ee_end = bytes.length(ee_body) }
                                                    while ep + 4 <= ee_end {
                                                        let etype = tls_u16(ee_body, ep)
                                                        let elen = tls_u16(ee_body, ep + 2)
                                                        ep += 4
                                                        if ep + elen <= ee_end then {
                                                            if etype == 16 and elen >= 3 then {
                                                                let nl = _runtime_bytes_get(ee_body, ep + 2) & 255
                                                                if nl + 3 <= elen then {
                                                                    when bytes.to_string(bytes.slice(ee_body, ep + 3, ep + 3 + nl)) is {
                                                                        Result.ok(value: text) => { negotiated_protocol = text }
                                                                        Result.error(problem: _) => { }
                                                                    }
                                                                }
                                                            } else if etype == 0xfe0d then {
                                                                if ech_attempted and ech_rejected then {
                                                                    ech_retry_config_list = bytes.slice(ee_body, ep, ep + elen)
                                                                    if bytes.length(ech_retry_config_list) > 0 then {
                                                                        let retry_syntax = tls_ech.parse_config_list(ech_retry_config_list)
                                                                        when retry_syntax is {
                                                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                                                            Result.ok(value: _) => { }
                                                                        }
                                                                    }
                                                                } else {
                                                                    return Result.error(problem: tls_protocol_error("tls: unsolicited encrypted client hello retry configs"))
                                                                }
                                                            }
                                                            ep += elen
                                                        } else { ep = ee_end }
                                                    }
                                                }
                                            } else if mtype == TLS_HANDSHAKE_CERTIFICATE_REQUEST then {
                                                let body_bytes = bytes.slice(message, 4, bytes.length(message))
                                                let parsed = tls_parse_certificate_request(body_bytes, TLS_VERSION_TLS13)
                                                when parsed is {
                                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                                    Result.ok(value: info) => {
                                                        let ctx_len = _runtime_bytes_get(body_bytes, 0) & 255
                                                        if 1 + ctx_len > bytes.length(body_bytes) then {
                                                            return Result.error(problem: tls_protocol_error("tls: truncated CertificateRequest context"))
                                                        }
                                                        cert_request_context = bytes.slice(body_bytes, 1, 1 + ctx_len)
                                                        cert_request_schemes = info.signature_schemes
                                                        cert_request_cas = info.acceptable_cas
                                                        cert_requested = true
                                                        bytes.append_bytes(transcript, message)
                                                    }
                                                }
                                            } else {
                                                if mtype == TLS_HANDSHAKE_CERTIFICATE then {
                                                    let body_bytes = bytes.slice(message, 4, bytes.length(message))
                                                    let parsed = tls_parse_certificates(body_bytes)
                                                    when parsed is {
                                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                                        Result.ok(value: cert_msg) => {
                                                            certificates = cert_msg.certificates
                                                            certificate_ocsp = cert_msg.ocsp_response
                                                            certificate_scts = cert_msg.signed_certificate_timestamps
                                                            got_certificate = true
                                                            bytes.append_bytes(transcript, message)
                                                        }
                                                    }
                                                } else {
                                                    if mtype == TLS_HANDSHAKE_CERTIFICATE_VERIFY then {
                                                        if not got_certificate or certificates.length() == 0 then {
                                                            return Result.error(problem: tls_protocol_error("tls: CertificateVerify before Certificate"))
                                                        }
                                                        let body_bytes = bytes.slice(message, 4, bytes.length(message))
                                                        if bytes.length(body_bytes) < 4 then {
                                                            return Result.error(problem: tls_protocol_error("tls: truncated CertificateVerify"))
                                                        }
                                                        let scheme = tls_u16(body_bytes, 0)
                                                        let sig_len = tls_u16(body_bytes, 2)
                                                        if 4 + sig_len > bytes.length(body_bytes) then {
                                                            return Result.error(problem: tls_protocol_error("tls: truncated CertificateVerify signature"))
                                                        }
                                                        let signature = bytes.slice(body_bytes, 4, 4 + sig_len)
                                                        let content = tls_certificate_verify_content(transcript)
                                                        if not tls_verify_certificate_verify(certificates[0], scheme, signature, content) then {
                                                            return Result.error(problem: tls_protocol_error("tls: CertificateVerify signature validation failed"))
                                                        }
                                                        got_certificate_verify = true
                                                        bytes.append_bytes(transcript, message)
                                                    } else {
                                                        if mtype == TLS_HANDSHAKE_FINISHED then {
                                                            if not got_certificate_verify then {
                                                                return Result.error(problem: tls_protocol_error("tls: Finished before CertificateVerify"))
                                                            }
                                                            let body_bytes = bytes.slice(message, 4, bytes.length(message))
                                                            if not tls_verify_finished(server_hs_secret, transcript, body_bytes) then {
                                                                return Result.error(problem: tls_protocol_error("tls: server Finished verification failed"))
                                                            }
                                                            bytes.append_bytes(transcript, message)
                                                            got_finished = true
                                                        } else {
                                                            return Result.error(problem: tls_protocol_error("tls: unexpected handshake message"))
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        Option.none => { break }
                                    }
                                }
                                flight_attempts += 1
                            }
                            if not got_finished then {
                                return Result.error(problem: tls_protocol_error("tls: incomplete server handshake"))
                            }
                            if ech_rejected then {
                                when config.encrypted_client_hello_rejection_verify is {
                                    Option.some(value: callback_value) => {
                                        let callback_fn = callback_value
                                        let rejection_state = TlsConnectionState(
                                            version: TLS_VERSION_TLS13,
                                            cipher_suite: server_hello.cipher_suite,
                                            handshake_complete: false,
                                            server_name: ech_public_name,
                                            peer_certificates: certificates,
                                            verified_chains: false,
                                            did_resume: false,
                                            curve_id: TLS_X25519,
                                            negotiated_protocol: negotiated_protocol,
                                            local_certificate: Option.none,
                                            negotiated_protocol_is_mutual: negotiated_protocol.length() > 0,
                                            ech_accepted: false,
                                            hello_retry_request: false,
                                            ocsp_response: certificate_ocsp,
                                            signed_certificate_timestamps: certificate_scts,
                                            tls_unique: bytes.new(),
                                            exporter_master_secret: bytes.new())
                                        let callback_result = callback_fn(rejection_state)
                                        when callback_result is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: _) => { }
                                        }
                                    }
                                    Option.none => {
                                        let rejection_verify = tls_verify_server_certificate_chain(certificates, config.ca_certs, ech_public_name, config)
                                        when rejection_verify is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: _) => { verified = true }
                                        }
                                    }
                                }
                            } else {
                                if not config.insecure_skip_verify then {
                                    let chain_verify = tls_verify_server_certificate_chain(certificates, config.ca_certs, config.server_name, config)
                                    when chain_verify is {
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                        Result.ok(value: _) => { verified = true }
                                    }
                                }
                            }
                            let mutable raw_certs: [Bytes] = []
                            let mutable ci = 0
                            while ci < certificates.length() {
                                raw_certs.push(certificates[ci].raw)
                                ci += 1
                            }
                            let mutable verified_chains: [[X509Certificate]] = []
                            if verified then { verified_chains.push(certificates) }
                            when config.verify_peer_certificate is {
                                Option.some(value: callback_value) => {
                                    if not ech_rejected then {
                                        let callback_fn = callback_value
                                        let callback_result = callback_fn(raw_certs, verified_chains)
                                        when callback_result is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: _) => { }
                                        }
                                    }
                                }
                                Option.none => { }
                            }
                            let server_flight_transcript = bytes.copy(transcript)
                            let mutable client_send_seq = 0
                            let mutable local_certificate: Option<X509Certificate> = Option.none
                            let mutable client_cert_chain: [X509Certificate] = []
                            let mutable empty_scts: [[Bytes]] = []
                            if cert_requested then {
                                if ech_rejected then {
                                    let empty_cert = tls_build_certificate_message_with_context(client_cert_chain, bytes.new(), empty_scts, cert_request_context)
                                    bytes.append_bytes(transcript, empty_cert)
                                    let sent_cert = tls_write_encrypted_record(stream, server_hello.cipher_suite, client_keys.key, client_keys.iv, client_send_seq, TLS_RECORD_HANDSHAKE, empty_cert)
                                    when sent_cert is {
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                        Result.ok(value: _) => { }
                                    }
                                    client_send_seq += 1
                                } else {
                                    let info = TlsCertificateRequestInfo(acceptable_cas: cert_request_cas, signature_schemes: cert_request_schemes, version: TLS_VERSION_TLS13, context: tls_context_background())
                                    let selected_cert = tls_client_select_certificate(config, info)
                                    let mutable maybe_cert = Option.none
                                    when selected_cert is {
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                        Result.ok(value: m) => { maybe_cert = m }
                                    }
                                    let mutable have_cert = false
                                    let mutable client_cert = TlsCertificate(certificate_der: [], leaf: x509.dummy_certificate(), chain: [], private_key: x509.dummy_private_key(), ocsp_staple: bytes.new(), signed_certificate_timestamps: [], supported_signature_algorithms: [])
                                    when maybe_cert is {
                                        Option.some(value: c) => {
                                            client_cert = c
                                            have_cert = true
                                        }
                                        Option.none => { }
                                    }
                                    if have_cert then {
                                        let cert_msg = tls_build_certificate_message_with_context(client_cert.chain, client_cert.ocsp_staple, client_cert.signed_certificate_timestamps, cert_request_context)
                                        bytes.append_bytes(transcript, cert_msg)
                                        let sent_cert = tls_write_encrypted_record(stream, server_hello.cipher_suite, client_keys.key, client_keys.iv, client_send_seq, TLS_RECORD_HANDSHAKE, cert_msg)
                                        when sent_cert is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: _) => { }
                                        }
                                        client_send_seq += 1
                                        let mutable scheme = 0
                                        if cert_request_schemes.length() > 0 then {
                                            scheme = tls_choose_signature_scheme(client_cert.leaf, cert_request_schemes)
                                        } else {
                                            scheme = tls_choose_signature_scheme(client_cert.leaf, tls_cert_leaf_signature_schemes(client_cert.leaf))
                                        }
                                        if scheme == 0 then {
                                            return Result.error(problem: tls_protocol_error("tls: client certificate does not support any requested signature scheme"))
                                        }
                                        let verify_content = tls_client_certificate_verify_content(transcript)
                                        let signature_result = tls_sign_server_content(client_cert, scheme, verify_content)
                                        let mutable signature = bytes.new()
                                        when signature_result is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: s) => { signature = s }
                                        }
                                        let cv_msg = tls_build_certificate_verify_message(scheme, signature)
                                        bytes.append_bytes(transcript, cv_msg)
                                        let sent_cv = tls_write_encrypted_record(stream, server_hello.cipher_suite, client_keys.key, client_keys.iv, client_send_seq, TLS_RECORD_HANDSHAKE, cv_msg)
                                        when sent_cv is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: _) => { }
                                        }
                                        client_send_seq += 1
                                        local_certificate = Option.some(value: client_cert.leaf)
                                    } else {
                                        let cert_msg = tls_build_certificate_message_with_context(client_cert_chain, bytes.new(), empty_scts, cert_request_context)
                                        bytes.append_bytes(transcript, cert_msg)
                                        let sent_cert = tls_write_encrypted_record(stream, server_hello.cipher_suite, client_keys.key, client_keys.iv, client_send_seq, TLS_RECORD_HANDSHAKE, cert_msg)
                                        when sent_cert is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: _) => { }
                                        }
                                        client_send_seq += 1
                                    }
                                }
                            }
                            // Client Finished
                            let empty = bytes.new()
                            let client_finished_key_result = tls_hkdf_expand_label(client_hs_secret, "finished", empty, 32)
                            when client_finished_key_result is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: client_finished_key) => {
                                    let verify_data = crypto.hmac_sha256(client_finished_key, crypto.sha256(transcript))
                                    let client_finished = bytes.new()
                                    bytes.append(client_finished, TLS_HANDSHAKE_FINISHED)
                                    tls_append_u24(client_finished, 32)
                                    bytes.append_bytes(client_finished, verify_data)
                                    let sent_finished = tls_write_encrypted_record(stream, server_hello.cipher_suite, client_keys.key, client_keys.iv, client_send_seq, TLS_RECORD_HANDSHAKE, client_finished)
                                    when sent_finished is {
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                        Result.ok(value: u) => { }
                                    }
                                    client_send_seq += 1
                                }
                            }
                            if ech_rejected then {
                                let alert = bytes.new()
                                bytes.append(alert, 2)
                                bytes.append(alert, 120)
                                let sent_alert = tls_write_encrypted_record(stream, server_hello.cipher_suite, client_keys.key, client_keys.iv, client_send_seq, TLS_RECORD_ALERT, alert)
                                when sent_alert is {
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                    Result.ok(value: _) => { }
                                }
                                return Result.error(problem: tls_protocol_error("tls: server rejected ECH"))
                            }
                            let handshake_secret_result = tls_handshake_secret(shared_secret)
                            let mutable client_app = TlsKeySet(key: bytes.new(), iv: bytes.new())
                            let mutable server_app = TlsKeySet(key: bytes.new(), iv: bytes.new())
                            let mutable exporter_master_secret = bytes.new()
                            when handshake_secret_result is {
                                Result.ok(value: hs_secret) => {
                                    let app = tls_application_keys_with_exporter(hs_secret, server_flight_transcript)
                                    when app is {
                                        Result.ok(value: app_triple) => {
                                            let (c_secret, s_secret, exp_secret) = app_triple
                                            exporter_master_secret = exp_secret
                                            let ck = tls_traffic_keys(c_secret, key_length)
                                            let sk = tls_traffic_keys(s_secret, key_length)
                                            when ck is { Result.ok(value: k) => { client_app = k }
                                            Result.error(problem: e) => { return Result.error(problem: e) } }
                                            when sk is { Result.ok(value: k) => { server_app = k }
                                            Result.error(problem: e) => { return Result.error(problem: e) } }
                                            let log_ca = tls_config_log_secret(config, "CLIENT_TRAFFIC_SECRET_0", client_random, c_secret)
                                            when log_ca is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
                                            let log_sa = tls_config_log_secret(config, "SERVER_TRAFFIC_SECRET_0", client_random, s_secret)
                                            when log_sa is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
                                            let log_exp = tls_config_log_secret(config, "EXPORTER_SECRET", client_random, exp_secret)
                                            when log_exp is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
                                        }
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                    }
                                }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                            let state = TlsConnectionState(
                                version: TLS_VERSION_TLS13,
                                cipher_suite: server_hello.cipher_suite,
                                handshake_complete: true,
                                server_name: config.server_name,
                                peer_certificates: certificates,
                                verified_chains: verified,
                                did_resume: false,
                                curve_id: TLS_X25519,
                                negotiated_protocol: negotiated_protocol,
                                local_certificate: local_certificate,
                                negotiated_protocol_is_mutual: negotiated_protocol.length() > 0,
                                ech_accepted: ech_accepted,
                                hello_retry_request: false,
                                ocsp_response: certificate_ocsp,
                                signed_certificate_timestamps: certificate_scts,
                                tls_unique: bytes.new(),
                                exporter_master_secret: exporter_master_secret)
                            when config.verify_connection is {
                                Option.some(value: callback_value) => {
                                    let callback_fn = callback_value
                                    let callback_result = callback_fn(state)
                                    when callback_result is {
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                        Result.ok(value: _) => { }
                                    }
                                }
                                Option.none => { }
                            }
                            return Result.ok(value: TlsConn(
                                stream: stream,
                                cipher_suite: server_hello.cipher_suite,
                                send_key: client_app.key,
                                send_iv: client_app.iv,
                                recv_key: server_app.key,
                                recv_iv: server_app.iv,
                                send_seq: 0,
                                recv_seq: 0,
                                pending: bytes.new(),
                                state: state,
                                local_addr: Option.none,
                                remote_addr: Option.none))
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: tls_protocol_error("tls: handshake failed"))
}

function next_remainder(buffer: Bytes, message: Bytes) -> Bytes {
    let total = bytes.length(message)
    return bytes.slice(buffer, total, bytes.length(buffer))
}

function tls_handshake_secret(shared_secret: Bytes) -> Result<Bytes, Error> {
    let empty = bytes.new()
    let zeros = tls_zero_bytes(32)
    let early_secret = crypto.hkdf_extract(empty, zeros)
    let derived = tls_derive_secret(early_secret, "derived", empty)
    when derived is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: d1) => {
            return Result.ok(value: crypto.hkdf_extract(d1, shared_secret))
        }
    }
    return Result.error(problem: tls_protocol_error("tls: handshake secret failed"))
}

// ------------------------------------------------------------- connection API

function tls_dial(host: string, port: integer, config: TlsConfig) -> Result<TlsConn, Error> {
    let resolved = network.resolve(host, port)
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: addresses) => {
            if addresses.length() == 0 then {
                return Result.error(problem: tls_error("tls: host resolved to no addresses"))
            }
            let stream = network.tcp_connect(addresses[0])
            when stream is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: s) => {
                    let handshake = tls_client(s, config)
                    when handshake is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: conn_value) => {
                            let mutable conn = conn_value
                            conn.remote_addr = Option.some(value: addresses[0])
                            return Result.ok(value: conn)
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: tls_error("tls: dial failed"))
}

function tls_client(stream: TcpStream, config: TlsConfig) -> Result<TlsConn, Error> {
    return tls_client_handshake(stream, config)
}

function tls_conn_write(mutable conn: TlsConn, data: Bytes) -> Result<integer, Error> {
    let total = bytes.length(data)
    let mutable offset = 0
    while offset < total {
        let mutable chunk_end = offset + 16384
        if chunk_end > total then {
            chunk_end = total
        }
        let chunk = bytes.slice(data, offset, chunk_end)
        let sent = tls_write_encrypted_record(conn.stream, conn.cipher_suite, conn.send_key, conn.send_iv, conn.send_seq, TLS_RECORD_APPLICATION_DATA, chunk)
        when sent is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { }
        }
        conn.send_seq += 1
        offset = chunk_end
    }
    return Result.ok(value: total)
}

function tls_conn_read(mutable conn: TlsConn, max_bytes: integer) -> Result<Bytes, Error> {
    if bytes.length(conn.pending) > 0 then {
        let mutable take = max_bytes
        if take > bytes.length(conn.pending) then {
            take = bytes.length(conn.pending)
        }
        let out = bytes.slice(conn.pending, 0, take)
        conn.pending = bytes.slice(conn.pending, take, bytes.length(conn.pending))
        return Result.ok(value: out)
    }
    let mutable finished = false
    while not finished {
        let header_result = tls_read_exact(conn.stream, 5)
        when header_result is {
            Result.error(problem: e) => {
                if e.message == "tls: unexpected end of stream" then {
                    return Result.ok(value: bytes.new())
                }
                return Result.error(problem: e)
            }
            Result.ok(value: header) => {
                let record_type = _runtime_bytes_get(header, 0) & 255
                let length = tls_u16(header, 3)
                let body_result = tls_read_exact(conn.stream, length)
                when body_result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: ciphertext) => {
                        if record_type == TLS_RECORD_CHANGE_CIPHER_SPEC then {
                            // ignore compatibility CCS
                        } else {
                            if record_type == TLS_RECORD_APPLICATION_DATA then {
                                let opened = tls_open_record(conn.cipher_suite, conn.recv_key, conn.recv_iv, conn.recv_seq, header, ciphertext)
                                when opened is {
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                    Result.ok(value: inner) => {
                                        conn.recv_seq += 1
                                        if inner.content_type == TLS_RECORD_APPLICATION_DATA then {
                                            conn.pending = inner.data
                                            if bytes.length(conn.pending) == 0 then {
                                                return Result.ok(value: bytes.new())
                                            }
                                            let mutable take = max_bytes
                                            if take > bytes.length(conn.pending) then {
                                                take = bytes.length(conn.pending)
                                            }
                                            let out = bytes.slice(conn.pending, 0, take)
                                            conn.pending = bytes.slice(conn.pending, take, bytes.length(conn.pending))
                                            return Result.ok(value: out)
                                        } else {
                                            if inner.content_type == TLS_RECORD_ALERT then {
                                                if bytes.length(inner.data) >= 2 and (_runtime_bytes_get(inner.data, 1) & 255) == 0 then {
                                                    return Result.ok(value: bytes.new())
                                                }
                                                return Result.error(problem: tls_protocol_error("tls: remote alert"))
                                            }
                                            // ignore post-handshake messages (NewSessionTicket etc.)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return Result.ok(value: bytes.new())
}

function tls_conn_close(mutable conn: TlsConn) -> Result<unit, Error> {
    let alert = bytes.new(2)
    bytes.append(alert, 1)
    bytes.append(alert, 0)
    let sent = tls_write_encrypted_record(conn.stream, conn.cipher_suite, conn.send_key, conn.send_iv, conn.send_seq, TLS_RECORD_ALERT, alert)
    conn.send_seq += 1
    let closed = network.stream_close(conn.stream)
    when closed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return Result.ok(value: ())
}

function tls_conn_connection_state(conn: TlsConn) -> TlsConnectionState {
    return conn.state
}

function tls_conn_cipher_suite(conn: TlsConn) -> integer {
    return conn.cipher_suite
}

function tls_conn_server_name(conn: TlsConn) -> string {
    return conn.state.server_name
}

function tls_conn_peer_certificates(conn: TlsConn) -> [X509Certificate] {
    return conn.state.peer_certificates
}


// ------------------------------------------------------------- server support

function tls_int_in_list(items: [integer], wanted: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == wanted then { return true }
        i += 1
    }
    return false
}

function tls_parse_client_hello(body: Bytes) -> Result<TlsClientHello, Error> {
    let total = bytes.length(body)
    if total < 40 then {
        return Result.error(problem: tls_protocol_error("tls: truncated ClientHello"))
    }
    let legacy_version = tls_u16(body, 0)
    let random = bytes.slice(body, 2, 34)
    let mutable pos = 34
    let session_id_length = _runtime_bytes_get(body, pos) & 255
    pos += 1
    if session_id_length > 32 then {
        return Result.error(problem: tls_protocol_error("tls: ClientHello session id too long"))
    }
    if pos + session_id_length + 2 > total then {
        return Result.error(problem: tls_protocol_error("tls: truncated ClientHello session id"))
    }
    let session_id = bytes.slice(body, pos, pos + session_id_length)
    pos += session_id_length
    let suites_length = tls_u16(body, pos)
    pos += 2
    if suites_length < 2 or suites_length % 2 != 0 or pos + suites_length > total then {
        return Result.error(problem: tls_protocol_error("tls: invalid ClientHello cipher suites"))
    }
    let mutable cipher_suites: [integer] = []
    let mutable i = 0
    while i < suites_length {
        cipher_suites.push(tls_u16(body, pos + i))
        i += 2
    }
    pos += suites_length
    if pos + 1 > total then {
        return Result.error(problem: tls_protocol_error("tls: truncated ClientHello compression"))
    }
    let compression_length = _runtime_bytes_get(body, pos) & 255
    if compression_length == 0 then {
        return Result.error(problem: tls_protocol_error("tls: ClientHello has empty compression methods"))
    }
    if pos + 1 + compression_length + 2 > total then {
        return Result.error(problem: tls_protocol_error("tls: truncated ClientHello compression methods"))
    }
    pos += 1 + compression_length
    if pos + 2 > total then {
        return Result.error(problem: tls_protocol_error("tls: ClientHello has no extensions"))
    }
    let extensions_length = tls_u16(body, pos)
    pos += 2
    let end = pos + extensions_length
    if end > total then {
        return Result.error(problem: tls_protocol_error("tls: truncated ClientHello extensions"))
    }
    let mutable supported_tls13 = false
    let mutable key_share = bytes.new()
    let mutable schemes: [integer] = []
    let mutable server_name = ""
    let mutable supported_protos: [string] = []
    let mutable extensions: [integer] = []
    let mutable supported_curves: [integer] = []
    let mutable supported_points: [integer] = []
    let mutable supported_versions: [integer] = []
    let mutable transport_parameters = bytes.new()
    let mutable transport_parameters_present = false
    if end != total then {
        return Result.error(problem: tls_protocol_error("tls: trailing ClientHello data"))
    }
    while pos + 4 <= end {
        let ext_type = tls_u16(body, pos)
        let ext_length = tls_u16(body, pos + 2)
        pos += 4
        if pos + ext_length > end then {
            return Result.error(problem: tls_protocol_error("tls: truncated ClientHello extension"))
        }
        extensions.push(ext_type)
        let ext_data = bytes.slice(body, pos, pos + ext_length)
        pos += ext_length
        if ext_type == 0 then {
            if ext_length < 2 then {
                return Result.error(problem: tls_protocol_error("tls: malformed server_name extension"))
            }
            let list_length = tls_u16(ext_data, 0)
            if list_length == 0 or 2 + list_length != ext_length then {
                return Result.error(problem: tls_protocol_error("tls: malformed server_name extension"))
            }
            let mutable p = 2
            let list_end = 2 + list_length
            while p + 3 <= list_end {
                let name_type = _runtime_bytes_get(ext_data, p) & 255
                let name_length = tls_u16(ext_data, p + 1)
                p += 3
                if name_length == 0 or p + name_length > list_end then {
                    return Result.error(problem: tls_protocol_error("tls: malformed server_name entry"))
                }
                if name_type == 0 and server_name.length() == 0 then {
                    let name_bytes = bytes.slice(ext_data, p, p + name_length)
                    let converted = bytes.to_string(name_bytes)
                    when converted is {
                        Result.ok(value: s) => { server_name = s }
                        Result.error(problem: e) => { return Result.error(problem: tls_protocol_error("tls: malformed server_name value")) }
                    }
                }
                p += name_length
            }
            if p != list_end then {
                return Result.error(problem: tls_protocol_error("tls: malformed server_name list"))
            }
        } else if ext_type == 13 then {
            if ext_length < 2 then {
                return Result.error(problem: tls_protocol_error("tls: malformed supported_groups extension"))
            }
            let list_length = tls_u16(ext_data, 0)
            if list_length % 2 != 0 or 2 + list_length != ext_length then {
                return Result.error(problem: tls_protocol_error("tls: malformed supported_groups extension"))
            }
            let mutable p = 2
            let list_end = 2 + list_length
            while p + 2 <= list_end {
                schemes.push(tls_u16(ext_data, p))
                p += 2
            }
        } else if ext_type == 16 then {
            if ext_length < 2 then {
                return Result.error(problem: tls_protocol_error("tls: malformed ALPN extension"))
            }
            let list_length = tls_u16(ext_data, 0)
            if 2 + list_length != ext_length then {
                return Result.error(problem: tls_protocol_error("tls: malformed ALPN extension"))
            }
            let mutable p = 2
            let list_end = 2 + list_length
            while p + 1 <= list_end {
                let proto_len = _runtime_bytes_get(ext_data, p) & 255
                p += 1
                if proto_len == 0 or p + proto_len > list_end then {
                    return Result.error(problem: tls_protocol_error("tls: malformed ALPN entry"))
                }
                if p + proto_len <= list_end then {
                    let proto_bytes = bytes.slice(ext_data, p, p + proto_len)
                    when bytes.to_string(proto_bytes) is {
                        Result.ok(value: text) => { supported_protos.push(text) }
                        Result.error(problem: _) => { }
                    }
                    p += proto_len
                } else { p = list_end }
            }
        } else if ext_type == 43 then {
            if ext_length < 1 then {
                return Result.error(problem: tls_protocol_error("tls: malformed supported_versions extension"))
            }
            let versions_length = _runtime_bytes_get(ext_data, 0) & 255
            if versions_length == 0 or versions_length % 2 != 0 or 1 + versions_length != ext_length then {
                return Result.error(problem: tls_protocol_error("tls: malformed supported_versions extension"))
            }
            let mutable p = 1
            let versions_end = 1 + versions_length
            while p + 2 <= versions_end {
                let version = tls_u16(ext_data, p)
                supported_versions.push(version)
                if version == TLS_VERSION_TLS13 then { supported_tls13 = true }
                p += 2
            }
        } else if ext_type == 10 then {
            if ext_length < 2 then {
                return Result.error(problem: tls_protocol_error("tls: malformed supported_groups extension"))
            }
            let curves_length = tls_u16(ext_data, 0)
            if curves_length % 2 != 0 or 2 + curves_length != ext_length then {
                return Result.error(problem: tls_protocol_error("tls: malformed supported_groups extension"))
            }
            let mutable p = 2
            let curves_end = 2 + curves_length
            while p + 2 <= curves_end {
                supported_curves.push(tls_u16(ext_data, p))
                p += 2
            }
        } else if ext_type == 11 then {
            if ext_length < 1 then {
                return Result.error(problem: tls_protocol_error("tls: malformed ec_point_formats extension"))
            }
            let points_length = _runtime_bytes_get(ext_data, 0) & 255
            if 1 + points_length != ext_length then {
                return Result.error(problem: tls_protocol_error("tls: malformed ec_point_formats extension"))
            }
            let mutable p = 1
            let points_end = 1 + points_length
            while p < points_end {
                supported_points.push(_runtime_bytes_get(ext_data, p) & 255)
                p += 1
            }
        } else if ext_type == 57 then {
            if transport_parameters_present then {
                return Result.error(problem: tls_protocol_error("tls: duplicate quic_transport_parameters extension"))
            }
            transport_parameters = bytes.copy(ext_data)
            transport_parameters_present = true
        } else if ext_type == 51 then {
            if ext_length < 2 then {
                return Result.error(problem: tls_protocol_error("tls: malformed key_share extension"))
            }
            let shares_length = tls_u16(ext_data, 0)
            if shares_length % 2 != 0 and shares_length < 4 then {
                return Result.error(problem: tls_protocol_error("tls: malformed key_share extension"))
            }
            if 2 + shares_length != ext_length then {
                return Result.error(problem: tls_protocol_error("tls: malformed key_share extension"))
            }
            let mutable p = 2
            let shares_end = 2 + shares_length
            while p + 4 <= shares_end {
                let group = tls_u16(ext_data, p)
                let key_length = tls_u16(ext_data, p + 2)
                p += 4
                if p + key_length > shares_end then {
                    return Result.error(problem: tls_protocol_error("tls: malformed key_share entry"))
                }
                if group == TLS_X25519 and key_length == 32 and bytes.length(key_share) == 0 then {
                    key_share = bytes.slice(ext_data, p, p + key_length)
                }
                p += key_length
            }
            if p != shares_end then {
                return Result.error(problem: tls_protocol_error("tls: malformed key_share list"))
            }
        }
    }
    if supported_versions.length() == 0 then {
        supported_versions.push(legacy_version)
    }
    return Result.ok(value: TlsClientHello(
        random: random,
        session_id: session_id,
        cipher_suites: cipher_suites,
        x25519_key_share: key_share,
        server_name: server_name,
        signature_schemes: schemes,
        supported_tls13: supported_tls13,
        supported_protos: supported_protos,
        conn: Option.none,
        extensions: extensions,
        hello_retry_request: false,
        supported_curves: supported_curves,
        supported_points: supported_points,
        supported_versions: supported_versions,
        transport_parameters: transport_parameters,
        transport_parameters_present: transport_parameters_present))
}

function tls_choose_cipher_suite(suites: [integer]) -> integer {
    if tls_int_in_list(suites, TLS_AES_128_GCM_SHA256) then { return TLS_AES_128_GCM_SHA256 }
    if tls_int_in_list(suites, TLS_CHACHA20_POLY1305_SHA256) then { return TLS_CHACHA20_POLY1305_SHA256 }
    return 0
}

function tls_choose_signature_scheme(leaf: X509Certificate, schemes: [integer]) -> integer {
    // Prefer the strongest scheme supported for the leaf key, but respect the
    // client's advertised order: walk the client's list and return the first
    // scheme this implementation can produce for the leaf.
    let mutable i = 0
    while i < schemes.length() {
        let candidate = schemes[i]
        if tls_scheme_matches_key(candidate, leaf) and not tls_scheme_is_rsa_pkcs1(candidate) then {
            return candidate
        }
        i += 1
    }
    return 0
}

function tls_build_server_hello(client_hello: TlsClientHello, cipher_suite: integer, server_random: Bytes, public_key: Bytes) -> Bytes {
    let body = bytes.new()
    tls_append_u16(body, TLS_VERSION_TLS12)
    bytes.append_bytes(body, server_random)
    bytes.append(body, bytes.length(client_hello.session_id))
    bytes.append_bytes(body, client_hello.session_id)
    tls_append_u16(body, cipher_suite)
    bytes.append(body, 0)
    let extensions = bytes.new()
    tls_append_u16(extensions, 43)
    tls_append_u16(extensions, 2)
    tls_append_u16(extensions, TLS_VERSION_TLS13)
    let share = bytes.new()
    tls_append_u16(share, TLS_X25519)
    tls_append_u16(share, bytes.length(public_key))
    bytes.append_bytes(share, public_key)
    tls_append_u16(extensions, 51)
    tls_append_u16(extensions, bytes.length(share))
    bytes.append_bytes(extensions, share)
    tls_append_u16(body, bytes.length(extensions))
    bytes.append_bytes(body, extensions)
    let message = bytes.new()
    bytes.append(message, TLS_HANDSHAKE_SERVER_HELLO)
    tls_append_u24(message, bytes.length(body))
    bytes.append_bytes(message, body)
    return message
}

function tls_build_encrypted_extensions_quic(negotiated_protocol: string, transport_params: Bytes, include_transport_params: boolean) -> Bytes {
    let extensions = bytes.new()
    if negotiated_protocol.length() > 0 then {
        let proto_bytes = bytes.from_string(negotiated_protocol)
        let alpn_ext = bytes.new()
        tls_append_u16(alpn_ext, bytes.length(proto_bytes) + 1)
        bytes.append(alpn_ext, bytes.length(proto_bytes) & 255)
        bytes.append_bytes(alpn_ext, proto_bytes)
        tls_append_u16(extensions, 16)
        tls_append_u16(extensions, bytes.length(alpn_ext))
        bytes.append_bytes(extensions, alpn_ext)
    }
    if include_transport_params then {
        tls_append_u16(extensions, 57)
        tls_append_u16(extensions, bytes.length(transport_params))
        bytes.append_bytes(extensions, transport_params)
    }
    let message = bytes.new()
    bytes.append(message, TLS_HANDSHAKE_ENCRYPTED_EXTENSIONS)
    tls_append_u24(message, bytes.length(extensions) + 2)
    tls_append_u16(message, bytes.length(extensions))
    bytes.append_bytes(message, extensions)
    return message
}

function tls_build_encrypted_extensions_message(negotiated_protocol: string) -> Bytes {
    return tls_build_encrypted_extensions_quic(negotiated_protocol, bytes.new(), false)
}

function tls_build_encrypted_extensions_ech(negotiated_protocol: string, retry_config_list: Bytes) -> Bytes {
    if bytes.length(retry_config_list) == 0 then {
        return tls_build_encrypted_extensions_quic(negotiated_protocol, bytes.new(), false)
    }
    let extensions = bytes.new()
    if negotiated_protocol.length() > 0 then {
        let proto_bytes = bytes.from_string(negotiated_protocol)
        let alpn_ext = bytes.new()
        tls_append_u16(alpn_ext, bytes.length(proto_bytes) + 1)
        bytes.append(alpn_ext, bytes.length(proto_bytes) & 255)
        bytes.append_bytes(alpn_ext, proto_bytes)
        tls_append_u16(extensions, 16)
        tls_append_u16(extensions, bytes.length(alpn_ext))
        bytes.append_bytes(extensions, alpn_ext)
    }
    tls_append_u16(extensions, 0xfe0d)
    tls_append_u16(extensions, bytes.length(retry_config_list))
    bytes.append_bytes(extensions, retry_config_list)
    let message = bytes.new()
    bytes.append(message, TLS_HANDSHAKE_ENCRYPTED_EXTENSIONS)
    tls_append_u24(message, bytes.length(extensions) + 2)
    tls_append_u16(message, bytes.length(extensions))
    bytes.append_bytes(message, extensions)
    return message
}

function tls_choose_alpn(config: TlsConfig, client_hello: TlsClientHello) -> string {
    let mutable i = 0
    while i < config.next_protos.length() {
        let wanted = config.next_protos[i]
        let mutable j = 0
        while j < client_hello.supported_protos.length() {
            if client_hello.supported_protos[j] == wanted then { return wanted }
            j += 1
        }
        i += 1
    }
    return ""
}

function tls_build_certificate_message_with_context(chain: [X509Certificate], ocsp_staple: Bytes, scts: [[Bytes]], context: Bytes) -> Bytes {
    let entries = bytes.new()
    let mutable i = 0
    while i < chain.length() {
        let der = chain[i].raw
        tls_append_u24(entries, bytes.length(der))
        bytes.append_bytes(entries, der)
        let extensions = bytes.new()
        if i == 0 then {
            if bytes.length(ocsp_staple) > 0 then {
                let ext = bytes.new()
                bytes.append(ext, 1)
                tls_append_u24(ext, bytes.length(ocsp_staple))
                bytes.append_bytes(ext, ocsp_staple)
                tls_append_u16(extensions, 5)
                tls_append_u16(extensions, bytes.length(ext))
                bytes.append_bytes(extensions, ext)
            }
            if scts.length() > 0 then {
                let list = bytes.new()
                let mutable si = 0
                while si < scts.length() {
                    tls_append_u16(list, bytes.length(scts[si]))
                    bytes.append_bytes(list, scts[si])
                    si += 1
                }
                let ext = bytes.new()
                tls_append_u16(ext, bytes.length(list))
                bytes.append_bytes(ext, list)
                tls_append_u16(extensions, 18)
                tls_append_u16(extensions, bytes.length(ext))
                bytes.append_bytes(extensions, ext)
            }
        }
        tls_append_u16(entries, bytes.length(extensions))
        bytes.append_bytes(entries, extensions)
        i += 1
    }
    if bytes.length(context) > 255 then {
        return bytes.new()
    }
    let body = bytes.new()
    bytes.append(body, bytes.length(context) & 255)
    bytes.append_bytes(body, context)
    tls_append_u24(body, bytes.length(entries))
    bytes.append_bytes(body, entries)
    let message = bytes.new()
    bytes.append(message, TLS_HANDSHAKE_CERTIFICATE)
    tls_append_u24(message, bytes.length(body))
    bytes.append_bytes(message, body)
    return message
}

function tls_build_certificate_request_message(client_cas: X509CertPool) -> Bytes {
    let extensions = bytes.new()
    let schemes = tls_signature_scheme_preferences()
    let sig_algs = bytes.new()
    tls_append_u16(sig_algs, schemes.length() * 2)
    let mutable si = 0
    while si < schemes.length() {
        tls_append_u16(sig_algs, schemes[si])
        si += 1
    }
    tls_append_u16(extensions, 13)
    tls_append_u16(extensions, bytes.length(sig_algs))
    bytes.append_bytes(extensions, sig_algs)
    if client_cas.certs.length() > 0 then {
        let ca_body = bytes.new()
        let mutable ci = 0
        while ci < client_cas.certs.length() {
            let dn = client_cas.certs[ci].subject_raw
            tls_append_u16(ca_body, bytes.length(dn))
            bytes.append_bytes(ca_body, dn)
            ci += 1
        }
        let ca_ext = bytes.new()
        tls_append_u16(ca_ext, bytes.length(ca_body))
        bytes.append_bytes(ca_ext, ca_body)
        tls_append_u16(extensions, 47)
        tls_append_u16(extensions, bytes.length(ca_ext))
        bytes.append_bytes(extensions, ca_ext)
    }
    let body = bytes.new()
    bytes.append(body, 0)
    tls_append_u16(body, bytes.length(extensions))
    bytes.append_bytes(body, extensions)
    let message = bytes.new()
    bytes.append(message, TLS_HANDSHAKE_CERTIFICATE_REQUEST)
    tls_append_u24(message, bytes.length(body))
    bytes.append_bytes(message, body)
    return message
}

function tls_build_certificate_message_full(chain: [X509Certificate], ocsp_staple: Bytes, scts: [[Bytes]]) -> Bytes {
    return tls_build_certificate_message_with_context(chain, ocsp_staple, scts, bytes.new())
}

function tls_build_certificate_message(chain: [X509Certificate]) -> Bytes {
    let mutable empty_scts: [[Bytes]] = []
    return tls_build_certificate_message_full(chain, bytes.new(), empty_scts)
}

function tls_build_certificate_verify_message(scheme: integer, signature: Bytes) -> Bytes {
    let body = bytes.new()
    tls_append_u16(body, scheme)
    tls_append_u16(body, bytes.length(signature))
    bytes.append_bytes(body, signature)
    let message = bytes.new()
    bytes.append(message, TLS_HANDSHAKE_CERTIFICATE_VERIFY)
    tls_append_u24(message, bytes.length(body))
    bytes.append_bytes(message, body)
    return message
}

function tls_build_finished_message(verify_data: Bytes) -> Bytes {
    let message = bytes.new()
    bytes.append(message, TLS_HANDSHAKE_FINISHED)
    tls_append_u24(message, bytes.length(verify_data))
    bytes.append_bytes(message, verify_data)
    return message
}

function tls_sign_server_content(cert: TlsCertificate, scheme: integer, content: Bytes) -> Result<Bytes, Error> {
    if scheme == 0x0807 then {
        if cert.private_key.kind != "Ed25519" then {
            return Result.error(problem: tls_protocol_error("tls: private key does not match Ed25519 scheme"))
        }
        return ed25519.sign(cert.private_key.ed25519_seed, content)
    }
    if scheme == 0x0403 or scheme == 0x0503 or scheme == 0x0603 then {
        if cert.private_key.kind != "ECDSA" then {
            return Result.error(problem: tls_protocol_error("tls: private key does not match ECDSA scheme"))
        }
        let hash_kind = tls_scheme_hash_name(scheme)
        return ecdsa.sign_asn1(cert.private_key.ec_key, content, hash_kind)
    }
    if tls_scheme_is_pss(scheme) then {
        if cert.private_key.kind != "RSA" then {
            return Result.error(problem: tls_protocol_error("tls: private key does not match RSA-PSS scheme"))
        }
        let hash_kind = tls_scheme_hash_name(scheme)
        let digest = x509.hash_data(hash_kind, content)
        return rsa.sign_pss(cert.private_key.rsa_key, hash_kind, digest, RSA_PSS_SALT_LENGTH_EQUALS_HASH)
    }
    return Result.error(problem: tls_protocol_error("tls: unsupported signature scheme"))
}

function tls_key_matches_certificate(cert: TlsCertificate) -> boolean {
    let leaf = cert.leaf
    if cert.private_key.kind == "Ed25519" then {
        if leaf.public_key.algorithm != "Ed25519" then { return false }
        let derived = ed25519.public_key(cert.private_key.ed25519_seed)
        when derived is {
            Result.ok(value: public_key) => { return bytes.equal(public_key, leaf.public_key.raw) }
            Result.error(problem: e) => { return false }
        }
    }
    if cert.private_key.kind == "ECDSA" then {
        if leaf.public_key.algorithm != "ECDSA" then { return false }
        let private_curve = cert.private_key.ec_key.public_key.curve.name
        if private_curve != leaf.public_key.curve then { return false }
        let curve = x509.ec_curve_for_name(leaf.public_key.curve)
        let point = elliptic.point(leaf.public_key.ec_x, leaf.public_key.ec_y)
        let public_key = ecdsa.public_key_from_point(curve, point)
        return ecdsa.public_key_equal(cert.private_key.ec_key.public_key, public_key)
    }
    if cert.private_key.kind == "RSA" then {
        if leaf.public_key.algorithm != "RSA" then { return false }
        let from_cert = rsa.public_key(leaf.public_key.rsa_n, leaf.public_key.rsa_e)
        return rsa.public_key_equal(from_cert, cert.private_key.rsa_key.public_key)
    }
    return false
}

function tls_load_x509_key_pair(cert_pem: string, key_pem: string) -> Result<TlsCertificate, Error> {
    let mutable pool = x509.new_cert_pool()
    let added = x509.cert_pool_append_certs_from_pem(pool, cert_pem)
    if added <= 0 then {
        return Result.error(problem: tls_error("tls: failed to find any PEM data in certificate input"))
    }
    let block = x509.pem_decode(key_pem)
    when block is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pem) => {
            let mutable key = X509PrivateKey(kind: "unknown", rsa_key: x509.dummy_rsa_private(), ec_key: x509.dummy_ec_private(), ed25519_seed: bytes.new())
            if pem.type_name == "PRIVATE KEY" then {
                let parsed = x509.parse_pkcs8_private_key(pem.bytes)
                when parsed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: k) => { key = k }
                }
            } else if pem.type_name == "RSA PRIVATE KEY" then {
                let parsed = x509.parse_pkcs1_private_key(pem.bytes)
                when parsed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: k) => { key = X509PrivateKey(kind: "RSA", rsa_key: k, ec_key: x509.dummy_ec_private(), ed25519_seed: bytes.new()) }
                }
            } else if pem.type_name == "EC PRIVATE KEY" then {
                let parsed = x509.parse_ec_private_key(pem.bytes)
                when parsed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: k) => { key = X509PrivateKey(kind: "ECDSA", rsa_key: x509.dummy_rsa_private(), ec_key: k, ed25519_seed: bytes.new()) }
                }
            } else {
                return Result.error(problem: tls_error("tls: unsupported private key PEM block type " + pem.type_name))
            }
            let mutable ders: [Bytes] = []
            let mutable i = 0
            while i < pool.certs.length() {
                ders.push(pool.certs[i].raw)
                i += 1
            }
            let sig_algs = tls_cert_leaf_signature_schemes(pool.certs[0])
            let mutable empty_scts: [[Bytes]] = []
            let certificate = TlsCertificate(certificate_der: ders, leaf: pool.certs[0], chain: pool.certs, private_key: key, ocsp_staple: bytes.new(), signed_certificate_timestamps: empty_scts, supported_signature_algorithms: sig_algs)
            if not tls_key_matches_certificate(certificate) then {
                return Result.error(problem: tls_error("tls: private key does not match public key"))
            }
            return Result.ok(value: certificate)
        }
    }
}

function tls_x509_key_pair(cert_pem: string, key_pem: string) -> Result<TlsCertificate, Error> {
    return tls_load_x509_key_pair(cert_pem, key_pem)
}

function tls_select_server_certificate(config: TlsConfig) -> Result<TlsCertificate, Error> {
    if config.certificates.length() == 0 then {
        return Result.error(problem: tls_error("tls: no certificates configured"))
    }
    return Result.ok(value: config.certificates[0])
}

function tls_name_to_certificate_lookup(map: {string: TlsCertificate}, name: string) -> Option<TlsCertificate> {
    if name in map then {
        return Option.some(value: map[name])
    }
    let mutable dot = -1
    let mutable i = 0
    while i < name.length() {
        if name[i] == '.' and dot < 0 then { dot = i }
        i += 1
    }
    if dot > 0 then {
        let name_bytes = bytes.from_string(name)
        let suffix_bytes = bytes.slice(name_bytes, dot + 1, bytes.length(name_bytes))
        let mutable suffix = ""
        when bytes.to_string(suffix_bytes) is {
            Result.ok(value: text) => { suffix = text }
            Result.error(problem: _) => { return Option.none }
        }
        let wildcard = "*." + suffix
        if wildcard in map then {
            return Option.some(value: map[wildcard])
        }
    }
    return Option.none
}

function tls_config_build_name_to_certificate(mutable config: TlsConfig) {
    let mutable mapping: {string: TlsCertificate} = {}
    let mutable i = 0
    while i < config.certificates.length() {
        let cert = config.certificates[i]
        let leaf = cert.leaf
        let mutable ni = 0
        while ni < leaf.dns_names.length() {
            let name = leaf.dns_names[ni]
            if name.length() > 0 and not (name in mapping) then {
                mapping[name] = cert
            }
            ni += 1
        }
        if leaf.subject.common_name.length() > 0 and not (leaf.subject.common_name in mapping) then {
            mapping[leaf.subject.common_name] = cert
        }
        i += 1
    }
    config.name_to_certificate = mapping
}

function tls_config_resolve_for_client(config: TlsConfig, hello: TlsClientHello) -> Result<TlsConfig, Error> {
    when config.get_config_for_client is {
        Option.some(value: cb_value) => {
            let cb = cb_value
            let result = cb(hello)
            when result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: maybe) => {
                    when maybe is {
                        Option.some(value: new_config) => { return Result.ok(value: new_config) }
                        Option.none => { return Result.ok(value: config) }
                    }
                }
            }
        }
        Option.none => { }
    }
    return Result.ok(value: config)
}

function tls_server_ech_collect_keys(config: TlsConfig, hello: TlsClientHello) -> Result<[TlsEncryptedClientHelloKey], Error> {
    let offered_ech = tls_int_in_list(hello.extensions, 0xfe0d)
    if offered_ech then {
        when config.get_encrypted_client_hello_keys is {
            Option.some(value: cb_value) => {
                let cb = cb_value
                let keys_result = cb(hello)
                let mutable keys: [TlsEncryptedClientHelloKey] = []
                when keys_result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: list) => { keys = list }
                }
                let validated = tls_ech.validate_keys(keys)
                when validated is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: _) => { }
                }
                return Result.ok(value: keys)
            }
            Option.none => { }
        }
    }
    if config.encrypted_client_hello_keys.length() > 0 then {
        let validated = tls_ech.validate_keys(config.encrypted_client_hello_keys)
        when validated is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
    }
    return Result.ok(value: config.encrypted_client_hello_keys)
}

function tls_config_validate_server_ech(config: TlsConfig, hello: TlsClientHello) -> Result<unit, Error> {
    let collected = tls_server_ech_collect_keys(config, hello)
    when collected is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    return Result.ok(value: ())
}

function tls_config_select_certificate(config: TlsConfig, hello: TlsClientHello) -> Result<TlsCertificate, Error> {
    when config.get_certificate is {
        Option.some(value: cb_value) => {
            let cb = cb_value
            let result = cb(hello)
            when result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: cert) => { return Result.ok(value: cert) }
            }
        }
        Option.none => { }
    }
    if hello.server_name.length() > 0 and config.name_to_certificate.keys().length() > 0 then {
        when tls_name_to_certificate_lookup(config.name_to_certificate, hello.server_name) is {
            Option.some(value: cert) => { return Result.ok(value: cert) }
            Option.none => { }
        }
    }
    let mutable i = 0
    while i < config.certificates.length() {
        let cert = config.certificates[i]
        if hello.signature_schemes.length() == 0 then {
            return Result.ok(value: cert)
        }
        let supports = tls_client_hello_info_supports_certificate(hello, cert)
        when supports is {
            Result.ok(value: _) => { return Result.ok(value: cert) }
            Result.error(problem: _) => { }
        }
        i += 1
    }
    if config.certificates.length() == 0 then {
        return Result.error(problem: tls_error("tls: no certificates configured"))
    }
    return Result.error(problem: tls_error("tls: no compatible certificate configured"))
}

function tls_config_validate_client_ech(config: TlsConfig) -> Result<unit, Error> {
    if bytes.length(config.encrypted_client_hello_config_list) > 0 then {
        if config.min_version != 0 and config.min_version < TLS_VERSION_TLS13 then {
            return Result.error(problem: tls_error("tls: Encrypted ClientHello requires TLS 1.3 or higher"))
        }
        if config.max_version != 0 and config.max_version < TLS_VERSION_TLS13 then {
            return Result.error(problem: tls_error("tls: Encrypted ClientHello requires TLS 1.3 or higher"))
        }
        let parsed = tls_ech.parse_config_list_valid(config.encrypted_client_hello_config_list)
        when parsed is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: configs) => {
                when tls_ech.select_config(configs) is {
                    Option.none => { return Result.error(problem: tls_error("tls: no supported ECHConfig")) }
                    Option.some(value: _) => { }
                }
            }
        }
    }
    return Result.ok(value: ())
}

function tls_client_select_certificate(config: TlsConfig, info: TlsCertificateRequestInfo) -> Result<Option<TlsCertificate>, Error> {
    when config.get_client_certificate is {
        Option.some(value: cb_value) => {
            let cb = cb_value
            let result = cb(info)
            when result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: cert) => {
                    let supports = tls_certificate_request_info_supports_certificate(info, cert)
                    when supports is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: _) => { return Result.ok(value: Option.some(value: cert)) }
                    }
                }
            }
        }
        Option.none => { }
    }
    let mutable i = 0
    while i < config.certificates.length() {
        let cert = config.certificates[i]
        let supports = tls_certificate_request_info_supports_certificate(info, cert)
        when supports is {
            Result.ok(value: _) => { return Result.ok(value: Option.some(value: cert)) }
            Result.error(problem: _) => { }
        }
        i += 1
    }
    return Result.ok(value: Option.none)
}

function tls_server_handshake(stream: TcpStream, config: TlsConfig) -> Result<TlsConn, Error> {
    if not tls_config_version_allows_tls13(config) then {
        return Result.error(problem: tls_protocol_error("tls: no supported versions satisfy MinVersion and MaxVersion"))
    }
    let mutable client_hello_message = bytes.new()
    let mutable client_hello = TlsClientHello(random: bytes.new(), session_id: bytes.new(), cipher_suites: [], x25519_key_share: bytes.new(), server_name: "", signature_schemes: [], supported_tls13: false, supported_protos: [], conn: Option.none, extensions: [], hello_retry_request: false, supported_curves: [], supported_points: [], supported_versions: [], transport_parameters: bytes.new(), transport_parameters_present: false)
    let mutable got_client_hello = false
    let mutable hs_buffer = bytes.new()
    let mutable attempts = 0
    while not got_client_hello and attempts < 32 {
        let rec_result = tls_read_plaintext_record(stream)
        when rec_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: rec) => {
                if rec.content_type == TLS_RECORD_HANDSHAKE then {
                    bytes.append_bytes(hs_buffer, rec.data)
                    while not got_client_hello {
                        let next = tls_next_message(hs_buffer)
                        when next is {
                            Option.some(value: message) => {
                                hs_buffer = next_remainder(hs_buffer, message)
                                if tls_message_type(message) == TLS_HANDSHAKE_CLIENT_HELLO then {
                                    let body = bytes.slice(message, 4, bytes.length(message))
                                    let parsed = tls_parse_client_hello(body)
                                    when parsed is {
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                        Result.ok(value: ch) => {
                                            client_hello = ch
                                            client_hello_message = message
                                            got_client_hello = true
                                        }
                                    }
                                }
                            }
                            Option.none => { break }
                        }
                    }
                } else {
                    if rec.content_type == TLS_RECORD_ALERT then {
                        return Result.error(problem: tls_protocol_error("tls: client sent alert during handshake"))
                    }
                }
            }
        }
        attempts += 1
    }
    if not got_client_hello then {
        return Result.error(problem: tls_protocol_error("tls: client did not send ClientHello"))
    }
    client_hello.conn = Option.some(value: stream)
    let mutable ech_accepted = false
    let mutable ech_outer_offered = false
    let mutable ech_retry_config_list = bytes.new()
    let mutable ech_keys: [TlsEncryptedClientHelloKey] = []
    let outer_hello = client_hello
    let outer_message = client_hello_message
    let outer_body = bytes.slice(outer_message, 4, bytes.length(outer_message))
    let outer_ext_result = tls_ech.client_hello_extension_data(outer_body, 0xfe0d)
    let mutable maybe_outer_ext = Option.none
    when outer_ext_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: m) => { maybe_outer_ext = m }
    }
    let mutable outer_ech_data = bytes.new()
    let mutable has_outer_ech = false
    when maybe_outer_ext is {
        Option.some(value: data) => {
            outer_ech_data = data
            has_outer_ech = true
        }
        Option.none => { }
    }
    if has_outer_ech then {
        ech_outer_offered = true
        let parsed_ext_result = tls_ech.parse_extension(outer_ech_data)
        let mutable parsed_ext = TlsECHParsedExtension(kind: 0, kdf_id: 0, aead_id: 0, config_id: 0, enc: bytes.new(), payload: bytes.new())
        when parsed_ext_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: p) => { parsed_ext = p }
        }
        if parsed_ext.kind != 0 then {
            return Result.error(problem: tls_protocol_error("tls: client sent invalid encrypted_client_hello extension"))
        }
        let keys_result = tls_server_ech_collect_keys(config, outer_hello)
        when keys_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: k) => { ech_keys = k }
        }
        if ech_keys.length() > 0 then {
            let aad_result = tls_ech.outer_aad(outer_body)
            let mutable aad = bytes.new()
            when aad_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: a) => { aad = a }
            }
            let mutable ki = 0
            while ki < ech_keys.length() and not ech_accepted {
                let dec_result = tls_ech.try_decrypt(ech_keys[ki], parsed_ext, aad)
                when dec_result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: maybe_encoded) => {
                        when maybe_encoded is {
                            Option.some(value: encoded) => {
                                let inner_result = tls_ech.decode_inner_client_hello(outer_body, encoded)
                                let mutable inner_message = bytes.new()
                                when inner_result is {
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                    Result.ok(value: m) => { inner_message = m }
                                }
                                let inner_body = bytes.slice(inner_message, 4, bytes.length(inner_message))
                                let inner_parsed = tls_parse_client_hello(inner_body)
                                when inner_parsed is {
                                    Result.error(problem: e) => { return Result.error(problem: e) }
                                    Result.ok(value: inner_hello) => {
                                        client_hello = inner_hello
                                        client_hello_message = inner_message
                                        ech_accepted = true
                                    }
                                }
                            }
                            Option.none => { }
                        }
                    }
                }
                ki += 1
            }
        }
        if not ech_accepted then {
            let retry_result = tls_ech.retry_config_list(ech_keys)
            when retry_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: list) => { ech_retry_config_list = list }
            }
        }
    }
    client_hello.conn = Option.some(value: stream)
    let resolved_config = tls_config_resolve_for_client(config, client_hello)
    let mutable active_config = config
    when resolved_config is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: c) => { active_config = c }
    }
    if not ech_accepted then {
        let server_ech_check = tls_config_validate_server_ech(active_config, client_hello)
        when server_ech_check is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
    }
    let cert_result = tls_config_select_certificate(active_config, client_hello)
    let mutable certificate = TlsCertificate(certificate_der: [], leaf: x509.dummy_certificate(), chain: [], private_key: x509.dummy_private_key(), ocsp_staple: bytes.new(), signed_certificate_timestamps: [], supported_signature_algorithms: [])
    when cert_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: c) => { certificate = c }
    }
    if not client_hello.supported_tls13 then {
        return Result.error(problem: tls_protocol_error("tls: client does not support TLS 1.3"))
    }
    if bytes.length(client_hello.x25519_key_share) != 32 then {
        return Result.error(problem: tls_protocol_error("tls: client did not offer an X25519 key share"))
    }
    let cipher_suite = tls_choose_cipher_suite(client_hello.cipher_suites)
    if cipher_suite == 0 then {
        return Result.error(problem: tls_protocol_error("tls: no cipher suite overlap"))
    }
    let signature_scheme = tls_choose_signature_scheme(certificate.leaf, client_hello.signature_schemes)
    if signature_scheme == 0 then {
        return Result.error(problem: tls_protocol_error("tls: no signature scheme overlap"))
    }
    let mutable key_length = 16
    if cipher_suite == TLS_CHACHA20_POLY1305_SHA256 then { key_length = 32 }
    let server_random_result = tls_config_random(active_config, 32)
    let server_scalar_result = tls_config_random(active_config, 32)
    let mutable server_random = bytes.new()
    let mutable server_scalar = bytes.new()
    when server_random_result is {
        Result.ok(value: r) => { server_random = r }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when server_scalar_result is {
        Result.ok(value: r) => { server_scalar = r }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let server_public_result = x25519.scalarmult_base(server_scalar)
    let mutable server_public = bytes.new()
    when server_public_result is {
        Result.ok(value: p) => { server_public = p }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable actual_server_random = bytes.copy(server_random)
    if ech_accepted then {
        let zero_random = bytes.copy(server_random)
        let mutable zi = 24
        while zi < 32 {
            _runtime_bytes_set(zero_random, zi, 0)
            zi += 1
        }
        let zero_hello = tls_build_server_hello(client_hello, cipher_suite, zero_random, server_public)
        let conf_input = bytes.new()
        bytes.append_bytes(conf_input, client_hello_message)
        bytes.append_bytes(conf_input, zero_hello)
        let conf_hash = crypto.sha256(conf_input)
        let conf_result = tls_ech.accept_confirmation(client_hello.random, conf_hash, false)
        let mutable confirmation = bytes.new()
        when conf_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: c) => { confirmation = c }
        }
        if bytes.length(confirmation) != 8 then {
            return Result.error(problem: tls_protocol_error("tls: ECH accept confirmation failed"))
        }
        let mutable ci = 0
        while ci < 8 {
            _runtime_bytes_set(actual_server_random, 24 + ci, _runtime_bytes_get(confirmation, ci))
            ci += 1
        }
    }
    let server_hello_message = tls_build_server_hello(client_hello, cipher_suite, actual_server_random, server_public)
    let sent_hello = tls_write_record(stream, TLS_RECORD_HANDSHAKE, TLS_VERSION_TLS12, server_hello_message)
    when sent_hello is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let mutable transcript = bytes.copy(client_hello_message)
    bytes.append_bytes(transcript, server_hello_message)
    let shared_result = x25519.scalarmult(server_scalar, client_hello.x25519_key_share)
    let mutable shared_secret = bytes.new()
    when shared_result is {
        Result.ok(value: s) => { shared_secret = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let hs_keys = tls_handshake_keys(shared_secret, transcript)
    let mutable client_hs_secret = bytes.new()
    let mutable server_hs_secret = bytes.new()
    when hs_keys is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (c_secret, s_secret) = pair
            client_hs_secret = c_secret
            server_hs_secret = s_secret
        }
    }
    let log_chs = tls_config_log_secret(active_config, "CLIENT_HANDSHAKE_TRAFFIC_SECRET", client_hello.random, client_hs_secret)
    when log_chs is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let log_shs = tls_config_log_secret(active_config, "SERVER_HANDSHAKE_TRAFFIC_SECRET", client_hello.random, server_hs_secret)
    when log_shs is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let server_keys_result = tls_traffic_keys(server_hs_secret, key_length)
    let client_keys_result = tls_traffic_keys(client_hs_secret, key_length)
    let mutable server_hs_keys = TlsKeySet(key: bytes.new(), iv: bytes.new())
    let mutable client_hs_keys = TlsKeySet(key: bytes.new(), iv: bytes.new())
    when server_keys_result is {
        Result.ok(value: k) => { server_hs_keys = k }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when client_keys_result is {
        Result.ok(value: k) => { client_hs_keys = k }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let negotiated_protocol = tls_choose_alpn(active_config, client_hello)
    let encrypted_extensions = tls_build_encrypted_extensions_ech(negotiated_protocol, ech_retry_config_list)
    bytes.append_bytes(transcript, encrypted_extensions)
    let request_client_cert = active_config.client_auth >= TLS_REQUEST_CLIENT_CERT
    let mutable cert_request_message = bytes.new()
    if request_client_cert then {
        cert_request_message = tls_build_certificate_request_message(active_config.client_cas)
        bytes.append_bytes(transcript, cert_request_message)
    }
    let certificate_message = tls_build_certificate_message_full(certificate.chain, certificate.ocsp_staple, certificate.signed_certificate_timestamps)
    bytes.append_bytes(transcript, certificate_message)
    let verify_content = tls_certificate_verify_content(transcript)
    let signature_result = tls_sign_server_content(certificate, signature_scheme, verify_content)
    let mutable signature = bytes.new()
    when signature_result is {
        Result.ok(value: s) => { signature = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let certificate_verify = tls_build_certificate_verify_message(signature_scheme, signature)
    bytes.append_bytes(transcript, certificate_verify)
    let empty = bytes.new()
    let finished_key_result = tls_hkdf_expand_label(server_hs_secret, "finished", empty, 32)
    let mutable finished_key = bytes.new()
    when finished_key_result is {
        Result.ok(value: k) => { finished_key = k }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let server_verify_data = crypto.hmac_sha256(finished_key, crypto.sha256(transcript))
    let server_finished = tls_build_finished_message(server_verify_data)
    bytes.append_bytes(transcript, server_finished)
    let mutable send_seq = 0
    let ee_sent = tls_write_encrypted_record(stream, cipher_suite, server_hs_keys.key, server_hs_keys.iv, send_seq, TLS_RECORD_HANDSHAKE, encrypted_extensions)
    when ee_sent is { Result.error(problem: e) => { return Result.error(problem: e) }
Result.ok(value: u) => { } }
    send_seq += 1
    if request_client_cert then {
        let cr_sent = tls_write_encrypted_record(stream, cipher_suite, server_hs_keys.key, server_hs_keys.iv, send_seq, TLS_RECORD_HANDSHAKE, cert_request_message)
        when cr_sent is { Result.error(problem: e) => { return Result.error(problem: e) }
Result.ok(value: u) => { } }
        send_seq += 1
    }
    let cert_sent = tls_write_encrypted_record(stream, cipher_suite, server_hs_keys.key, server_hs_keys.iv, send_seq, TLS_RECORD_HANDSHAKE, certificate_message)
    when cert_sent is { Result.error(problem: e) => { return Result.error(problem: e) }
Result.ok(value: u) => { } }
    send_seq += 1
    let cv_sent = tls_write_encrypted_record(stream, cipher_suite, server_hs_keys.key, server_hs_keys.iv, send_seq, TLS_RECORD_HANDSHAKE, certificate_verify)
    when cv_sent is { Result.error(problem: e) => { return Result.error(problem: e) }
Result.ok(value: u) => { } }
    send_seq += 1
    let fin_sent = tls_write_encrypted_record(stream, cipher_suite, server_hs_keys.key, server_hs_keys.iv, send_seq, TLS_RECORD_HANDSHAKE, server_finished)
    when fin_sent is { Result.error(problem: e) => { return Result.error(problem: e) }
Result.ok(value: u) => { } }
    send_seq += 1
    let handshake_secret_result = tls_handshake_secret(shared_secret)
    let mutable handshake_secret = bytes.new()
    when handshake_secret_result is {
        Result.ok(value: hs) => { handshake_secret = hs }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let app_result = tls_application_keys_with_exporter(handshake_secret, transcript)
    let mutable client_app_secret = bytes.new()
    let mutable server_app_secret = bytes.new()
    let mutable exporter_master_secret = bytes.new()
    when app_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: triple) => {
            let (c_secret, s_secret, exp_secret) = triple
            client_app_secret = c_secret
            server_app_secret = s_secret
            exporter_master_secret = exp_secret
        }
    }
    let log_ca = tls_config_log_secret(active_config, "CLIENT_TRAFFIC_SECRET_0", client_hello.random, client_app_secret)
    when log_ca is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let log_sa = tls_config_log_secret(active_config, "SERVER_TRAFFIC_SECRET_0", client_hello.random, server_app_secret)
    when log_sa is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let log_exp = tls_config_log_secret(active_config, "EXPORTER_SECRET", client_hello.random, exporter_master_secret)
    when log_exp is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let client_app_keys_result = tls_traffic_keys(client_app_secret, key_length)
    let server_app_keys_result = tls_traffic_keys(server_app_secret, key_length)
    let mutable client_app_keys = TlsKeySet(key: bytes.new(), iv: bytes.new())
    let mutable server_app_keys = TlsKeySet(key: bytes.new(), iv: bytes.new())
    when client_app_keys_result is {
        Result.ok(value: k) => { client_app_keys = k }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when server_app_keys_result is {
        Result.ok(value: k) => { server_app_keys = k }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    // Read and verify the client flight (Certificate/CertificateVerify when
    // requested, then Finished).
    let mutable client_finished_ok = false
    let mutable recv_seq = 0
    let mutable client_buffer = bytes.new()
    let mutable round = 0
    let mutable client_certs: [X509Certificate] = []
    let mutable got_client_certificate = false
    let mutable got_client_certificate_verify = false
    let mutable client_verified = false
    let mutable client_verified_chains: [[X509Certificate]] = []
    while not client_finished_ok and round < 64 {
        let header = tls_read_exact(stream, 5)
        when header is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: h) => {
                let record_type = _runtime_bytes_get(h, 0) & 255
                let length = tls_u16(h, 3)
                let body_result = tls_read_exact(stream, length)
                when body_result is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: body_bytes) => {
                        if record_type == TLS_RECORD_CHANGE_CIPHER_SPEC then {
                            // compatibility ChangeCipherSpec record
                        } else if record_type == TLS_RECORD_APPLICATION_DATA then {
                            let opened = tls_open_record(cipher_suite, client_hs_keys.key, client_hs_keys.iv, recv_seq, h, body_bytes)
                            when opened is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: inner) => {
                                    recv_seq += 1
                                    if inner.content_type == TLS_RECORD_HANDSHAKE then {
                                        bytes.append_bytes(client_buffer, inner.data)
                                    } else if inner.content_type == TLS_RECORD_ALERT then {
                                        return Result.error(problem: tls_protocol_error("tls: client sent alert during handshake"))
                                    }
                                }
                            }
                        } else if record_type == TLS_RECORD_ALERT then {
                            return Result.error(problem: tls_protocol_error("tls: client sent plaintext alert during handshake"))
                        }
                        while not client_finished_ok {
                            let next = tls_next_message(client_buffer)
                            when next is {
                                Option.some(value: message) => {
                                    client_buffer = next_remainder(client_buffer, message)
                                    let mtype = tls_message_type(message)
                                    if mtype == TLS_HANDSHAKE_CERTIFICATE then {
                                        if not request_client_cert then {
                                            return Result.error(problem: tls_protocol_error("tls: unexpected client Certificate message"))
                                        }
                                        if got_client_certificate then {
                                            return Result.error(problem: tls_protocol_error("tls: duplicate client Certificate message"))
                                        }
                                        let body_bytes = bytes.slice(message, 4, bytes.length(message))
                                        let parsed = tls_parse_client_certificates(body_bytes)
                                        let mutable cert_msg = TlsCertificateMessage(certificates: [], ocsp_response: bytes.new(), signed_certificate_timestamps: [])
                                        when parsed is {
                                            Result.error(problem: e) => { return Result.error(problem: e) }
                                            Result.ok(value: cm) => { cert_msg = cm }
                                        }
                                        client_certs = cert_msg.certificates
                                        got_client_certificate = true
                                        bytes.append_bytes(transcript, message)
                                        let requires_cert = active_config.client_auth == TLS_REQUIRE_ANY_CLIENT_CERT or active_config.client_auth == TLS_REQUIRE_AND_VERIFY_CLIENT_CERT
                                        if client_certs.length() == 0 and requires_cert then {
                                            return Result.error(problem: tls_protocol_error("tls: client didn't provide a certificate"))
                                        }
                                        if client_certs.length() > 0 and active_config.client_auth >= TLS_VERIFY_CLIENT_CERT_IF_GIVEN then {
                                            let mutable intermediates = x509.new_cert_pool()
                                            let mutable idx = 1
                                            while idx < client_certs.length() {
                                                x509.cert_pool_add_cert(intermediates, client_certs[idx])
                                                idx += 1
                                            }
                                            let time_check = tls_certificate_time_check(client_certs[0], active_config)
                                            when time_check is {
                                                Result.error(problem: e) => { return Result.error(problem: tls_certificate_verification_error(client_certs, e.message)) }
                                                Result.ok(value: _) => { }
                                            }
                                            let mutable opts = x509.verify_options()
                                            opts.roots = active_config.client_cas
                                            opts.intermediates = intermediates
                                            let mutable usages: [integer] = []
                                            usages.push(x509.EXT_KEY_USAGE_CLIENT_AUTH)
                                            opts.key_usages = usages
                                            let chain_check = x509.certificate_verify_with_options(client_certs[0], opts)
                                            when chain_check is {
                                                Result.error(problem: e) => { return Result.error(problem: tls_certificate_verification_error(client_certs, "x509: " + e.message)) }
                                                Result.ok(value: _) => {
                                                    client_verified = true
                                                    client_verified_chains.push(client_certs)
                                                }
                                            }
                                        }
                                    } else if mtype == TLS_HANDSHAKE_CERTIFICATE_VERIFY then {
                                        if client_certs.length() == 0 or not got_client_certificate then {
                                            return Result.error(problem: tls_protocol_error("tls: unexpected client CertificateVerify message"))
                                        }
                                        if got_client_certificate_verify then {
                                            return Result.error(problem: tls_protocol_error("tls: duplicate client CertificateVerify message"))
                                        }
                                        let body_bytes = bytes.slice(message, 4, bytes.length(message))
                                        if bytes.length(body_bytes) < 4 then {
                                            return Result.error(problem: tls_protocol_error("tls: truncated client CertificateVerify"))
                                        }
                                        let scheme = tls_u16(body_bytes, 0)
                                        let sig_len = tls_u16(body_bytes, 2)
                                        if 4 + sig_len > bytes.length(body_bytes) then {
                                            return Result.error(problem: tls_protocol_error("tls: truncated client CertificateVerify signature"))
                                        }
                                        let signature = bytes.slice(body_bytes, 4, 4 + sig_len)
                                        if not tls_int_in_list(tls_signature_scheme_preferences(), scheme) or not tls_scheme_matches_key(scheme, client_certs[0]) or tls_scheme_is_rsa_pkcs1(scheme) then {
                                            return Result.error(problem: tls_protocol_error("tls: client certificate used with invalid signature algorithm"))
                                        }
                                        let content = tls_client_certificate_verify_content(transcript)
                                        if not tls_verify_certificate_verify_digest(client_certs[0], scheme, signature, content) then {
                                            return Result.error(problem: tls_protocol_error("tls: invalid signature by the client certificate"))
                                        }
                                        got_client_certificate_verify = true
                                        bytes.append_bytes(transcript, message)
                                    } else if mtype == TLS_HANDSHAKE_FINISHED then {
                                        if request_client_cert and not got_client_certificate then {
                                            return Result.error(problem: tls_protocol_error("tls: client did not send Certificate"))
                                        }
                                        if got_client_certificate and client_certs.length() > 0 and not got_client_certificate_verify then {
                                            return Result.error(problem: tls_protocol_error("tls: client did not send CertificateVerify"))
                                        }
                                        let verify_data = bytes.slice(message, 4, bytes.length(message))
                                        if not tls_verify_finished(client_hs_secret, transcript, verify_data) then {
                                            return Result.error(problem: tls_protocol_error("tls: client Finished verification failed"))
                                        }
                                        client_finished_ok = true
                                    } else {
                                        return Result.error(problem: tls_protocol_error("tls: unexpected client handshake message"))
                                    }
                                }
                                Option.none => { break }
                            }
                        }
                    }
                }
            }
        }
        round += 1
    }
    if not client_finished_ok then {
        return Result.error(problem: tls_protocol_error("tls: client did not send Finished"))
    }
    let state = TlsConnectionState(
        version: TLS_VERSION_TLS13,
        cipher_suite: cipher_suite,
        handshake_complete: true,
        server_name: client_hello.server_name,
        peer_certificates: client_certs,
        verified_chains: client_verified,
        did_resume: false,
        curve_id: TLS_X25519,
        negotiated_protocol: negotiated_protocol,
        local_certificate: Option.some(value: certificate.leaf),
        negotiated_protocol_is_mutual: negotiated_protocol.length() > 0,
        ech_accepted: ech_accepted,
        hello_retry_request: false,
        ocsp_response: bytes.new(),
        signed_certificate_timestamps: [],
        tls_unique: bytes.new(),
        exporter_master_secret: exporter_master_secret)
    when active_config.verify_connection is {
        Option.some(value: callback_value) => {
            let callback_fn = callback_value
            let callback_result = callback_fn(state)
            when callback_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        }
        Option.none => { }
    }
    return Result.ok(value: TlsConn(
        stream: stream,
        cipher_suite: cipher_suite,
        send_key: server_app_keys.key,
        send_iv: server_app_keys.iv,
        recv_key: client_app_keys.key,
        recv_iv: client_app_keys.iv,
        send_seq: 0,
        recv_seq: 0,
        pending: bytes.new(),
        state: state,
        local_addr: Option.none,
        remote_addr: Option.none))
}

function tls_server(stream: TcpStream, config: TlsConfig) -> Result<TlsConn, Error> {
    return tls_server_handshake(stream, config)
}

function tls_new_listener(listener: TcpListener, config: TlsConfig) -> TlsListener {
    return TlsListener(listener: listener, config: config, closed: false)
}

function tls_listen(network_name: string, address: string, config: TlsConfig) -> Result<TlsListener, Error> {
    let resolved = net.resolve_tcp_addr(network_name, address)
    let mutable tcp_addr = NetTCPAddr(ip: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)), port: 0, zone: "")
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: a) => { tcp_addr = a }
    }
    let socket_result = network.socket_address(tcp_addr.ip.address, tcp_addr.port)
    let mutable socket = SocketAddress(ip: network.ip("0.0.0.0", IpFamily.ipv4), port: 0)
    when socket_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: sa) => { socket = sa }
    }
    let listening = network.tcp_listen(socket)
    when listening is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: listener) => { return Result.ok(value: TlsListener(listener: listener, config: config, closed: false)) }
    }
}

function tls_listener_accept(mutable listener: TlsListener) -> Result<TlsConn, Error> {
    if listener.closed then { return Result.error(problem: tls_error("tls: listener is closed")) }
    let accepted = network.tcp_accept(listener.listener)
    when accepted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: connection) => {
            let handshake = tls_server_handshake(connection.stream, listener.config)
            when handshake is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: conn_value) => {
                    let mutable conn = conn_value
                    conn.remote_addr = Option.some(value: connection.peer)
                    conn.local_addr = Option.some(value: network.listener_address(listener.listener))
                    return Result.ok(value: conn)
                }
            }
        }
    }
}

function tls_listener_close(mutable listener: TlsListener) -> Result<unit, Error> {
    listener.closed = true
    return network.listener_close(listener.listener)
}

function tls_listener_addr(listener: TlsListener) -> SocketAddress {
    return network.listener_address(listener.listener)
}

function tls_conn_handshake(conn: TlsConn) -> Result<unit, Error> {
    if conn.state.handshake_complete then { return Result.ok(value: ()) }
    return Result.error(problem: tls_protocol_error("tls: handshake is not complete"))
}

function tls_conn_handshake_context(conn: TlsConn) -> Result<unit, Error> {
    return tls_conn_handshake(conn)
}

function tls_conn_close_write(mutable conn: TlsConn) -> Result<unit, Error> {
    let alert = bytes.new(2)
    bytes.append(alert, 1)
    bytes.append(alert, 0)
    let sent = tls_write_encrypted_record(conn.stream, conn.cipher_suite, conn.send_key, conn.send_iv, conn.send_seq, TLS_RECORD_ALERT, alert)
    conn.send_seq += 1
    when sent is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return network.stream_shutdown_write(conn.stream)
}

function tls_cipher_suites() -> [TlsCipherSuite] {
    let mutable suites: [TlsCipherSuite] = []
    let mutable versions: [integer] = []
    versions.push(TLS_VERSION_TLS13)
    suites.push(TlsCipherSuite(id: TLS_AES_128_GCM_SHA256, name: "TLS_AES_128_GCM_SHA256", insecure: false, supported_versions: versions))
    let mutable versions2: [integer] = []
    versions2.push(TLS_VERSION_TLS13)
    suites.push(TlsCipherSuite(id: TLS_CHACHA20_POLY1305_SHA256, name: "TLS_CHACHA20_POLY1305_SHA256", insecure: false, supported_versions: versions2))
    return suites
}

function tls_insecure_cipher_suites() -> [TlsCipherSuite] {
    let mutable suites: [TlsCipherSuite] = []
    return suites
}


function tls_conn_set_deadline(mutable conn: TlsConn, deadline_ms: integer) -> Result<unit, Error> {
    return network.stream_set_timeout(conn.stream, deadline_ms)
}

function tls_conn_set_read_deadline(mutable conn: TlsConn, deadline_ms: integer) -> Result<unit, Error> {
    return network.stream_set_timeout(conn.stream, deadline_ms)
}

function tls_conn_set_write_deadline(mutable conn: TlsConn, deadline_ms: integer) -> Result<unit, Error> {
    return network.stream_set_timeout(conn.stream, deadline_ms)
}

function tls_curve_id_string(value: integer) -> string {
    if value == 23 then { return "CurveP256" }
    if value == 24 then { return "CurveP384" }
    if value == 25 then { return "CurveP521" }
    if value == 29 then { return "X25519" }
    return "CurveID(" + string(value) + ")"
}

function tls_signature_scheme_string(value: integer) -> string {
    if value == 0x0401 then { return "PKCS1WithSHA256" }
    if value == 0x0501 then { return "PKCS1WithSHA384" }
    if value == 0x0601 then { return "PKCS1WithSHA512" }
    if value == 0x0403 then { return "ECDSAWithP256AndSHA256" }
    if value == 0x0503 then { return "ECDSAWithP384AndSHA384" }
    if value == 0x0603 then { return "ECDSAWithP521AndSHA512" }
    if value == 0x0804 then { return "PSSWithSHA256" }
    if value == 0x0805 then { return "PSSWithSHA384" }
    if value == 0x0806 then { return "PSSWithSHA512" }
    if value == 0x0807 then { return "Ed25519" }
    return "SignatureScheme(0x" + string(value) + ")"
}

function tls_client_auth_type_string(value: integer) -> string {
    if value == TLS_NO_CLIENT_CERT then { return "NoClientCert" }
    if value == TLS_REQUEST_CLIENT_CERT then { return "RequestClientCert" }
    if value == TLS_REQUIRE_ANY_CLIENT_CERT then { return "RequireAnyClientCert" }
    if value == TLS_VERIFY_CLIENT_CERT_IF_GIVEN then { return "VerifyClientCertIfGiven" }
    if value == TLS_REQUIRE_AND_VERIFY_CLIENT_CERT then { return "RequireAndVerifyClientCert" }
    return "ClientAuthType(" + string(value) + ")"
}

function tls_quic_encryption_level_string(value: integer) -> string {
    if value == TLS_QUIC_ENCRYPTION_LEVEL_INITIAL then { return "Initial" }
    if value == TLS_QUIC_ENCRYPTION_LEVEL_EARLY then { return "Early" }
    if value == TLS_QUIC_ENCRYPTION_LEVEL_HANDSHAKE then { return "Handshake" }
    if value == TLS_QUIC_ENCRYPTION_LEVEL_APPLICATION then { return "Application" }
    return "QUICEncryptionLevel(" + string(value) + ")"
}

function tls_alert_error_error(alert_value: integer) -> string {
    if alert_value == 0 then { return "tls: close notify" }
    if alert_value == 10 then { return "tls: unexpected message" }
    if alert_value == 20 then { return "tls: bad record MAC" }
    if alert_value == 21 then { return "tls: decryption failed" }
    if alert_value == 22 then { return "tls: record overflow" }
    if alert_value == 30 then { return "tls: decompression failure" }
    if alert_value == 40 then { return "tls: handshake failure" }
    if alert_value == 42 then { return "tls: bad certificate" }
    if alert_value == 43 then { return "tls: unsupported certificate" }
    if alert_value == 44 then { return "tls: revoked certificate" }
    if alert_value == 45 then { return "tls: expired certificate" }
    if alert_value == 46 then { return "tls: unknown certificate" }
    if alert_value == 47 then { return "tls: illegal parameter" }
    if alert_value == 48 then { return "tls: unknown certificate authority" }
    if alert_value == 49 then { return "tls: access denied" }
    if alert_value == 50 then { return "tls: error decoding message" }
    if alert_value == 51 then { return "tls: error decrypting message" }
    if alert_value == 60 then { return "tls: export restriction" }
    if alert_value == 70 then { return "tls: protocol version not supported" }
    if alert_value == 71 then { return "tls: insufficient security level" }
    if alert_value == 80 then { return "tls: internal error" }
    if alert_value == 86 then { return "tls: inappropriate fallback" }
    if alert_value == 90 then { return "tls: user canceled" }
    if alert_value == 100 then { return "tls: no renegotiation" }
    if alert_value == 109 then { return "tls: missing extension" }
    if alert_value == 110 then { return "tls: unsupported extension" }
    if alert_value == 111 then { return "tls: certificate unobtainable" }
    if alert_value == 112 then { return "tls: unrecognized name" }
    if alert_value == 113 then { return "tls: bad certificate status response" }
    if alert_value == 114 then { return "tls: bad certificate hash value" }
    if alert_value == 115 then { return "tls: unknown PSK identity" }
    if alert_value == 116 then { return "tls: certificate required" }
    if alert_value == 120 then { return "tls: no application protocol" }
    if alert_value == 121 then { return "tls: encrypted client hello required" }
    return "tls: alert(" + string(alert_value) + ")"
}

function tls_record_header_error_error(e: TlsRecordHeaderError) -> string {
    return "tls: " + e.msg
}

function tls_ech_rejection_error_error(e: TlsECHRejectionError) -> string {
    return "tls: server rejected ECH"
}


// ------------------------------------------ verification error and Dialer

record TlsCertificateVerificationError {
    err: string,
    unverified_certificates: [X509Certificate],
}

function tls_certificate_verification_error(certs: [X509Certificate], message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "tls: failed to verify certificate: " + message)
}

function tls_certificate_verification_error_error(e: TlsCertificateVerificationError) -> string {
    return "tls: failed to verify certificate: " + e.err
}

function tls_certificate_verification_error_unwrap(e: TlsCertificateVerificationError) -> Option<Error> {
    return Option.some(value: errors.new(kind: ErrorKind.invalid_data, message: e.err))
}

record TlsDialer {
    config: TlsConfig,
    net_dialer: NetDialer,
}

function tls_dialer_new(config: TlsConfig) -> TlsDialer {
    return TlsDialer(config: config, net_dialer: net.dialer_new())
}

function tls_dialer_dial(dialer: TlsDialer, network_name: string, address: string) -> Result<TlsConn, Error> {
    let connected = net.dial(network_name, address)
    let mutable conn = NetTCPConn(stream: TcpStream(handle: 0), remote: net.tcp_addr_zero("tcp"), local: net.tcp_addr_zero("tcp"), closed: false)
    when connected is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: c) => { conn = c }
    }
    let mutable config = tls_config_clone(dialer.config)
    if config.server_name.length() == 0 then {
        when net.split_host_port(address) is {
            Result.ok(value: pair) => {
                let (host, port_text) = pair
                config.server_name = host
            }
            Result.error(problem: _) => { }
        }
    }
    let handshake = tls_client(conn.stream, config)
    when handshake is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: conn_value) => {
            let mutable tls_conn_value = conn_value
            when net.tcp_addr_to_socket(conn.remote) is {
                Result.ok(value: remote_addr) => { tls_conn_value.remote_addr = Option.some(value: remote_addr) }
                Result.error(problem: _) => { }
            }
            when net.tcp_addr_to_socket(conn.local) is {
                Result.ok(value: local_addr) => { tls_conn_value.local_addr = Option.some(value: local_addr) }
                Result.error(problem: _) => { }
            }
            return Result.ok(value: tls_conn_value)
        }
    }
    return Result.error(problem: tls_error("tls: dial failed"))
}

function tls_dialer_dial_context(dialer: TlsDialer, network_name: string, address: string) -> Result<TlsConn, Error> {
    return tls_dialer_dial(dialer, network_name, address)
}

function tls_dial_with_dialer(dialer: TlsDialer, network_name: string, address: string) -> Result<TlsConn, Error> {
    return tls_dialer_dial(dialer, network_name, address)
}

function tls_config_set_next_protos(mutable config: TlsConfig, protos: [string]) {
    let mutable copied: [string] = []
    let mutable i = 0
    while i < protos.length() {
        copied.push(protos[i])
        i += 1
    }
    config.next_protos = copied
}

function tls_config_set_verify_peer_certificate(mutable config: TlsConfig, callback: function([Bytes], [[X509Certificate]]) -> Result<unit, Error>) {
    config.verify_peer_certificate = Option.some(value: callback)
}

function tls_config_set_verify_connection(mutable config: TlsConfig, callback: function(TlsConnectionState) -> Result<unit, Error>) {
    config.verify_connection = Option.some(value: callback)
}

// ------------------------------------ exporters, connection info, ticket API

function tls_connection_state_export_keying_material(state: TlsConnectionState, label: string, context: Bytes, length: integer) -> Result<Bytes, Error> {
    if bytes.length(state.exporter_master_secret) == 0 then {
        return Result.error(problem: tls_error("tls: ExportKeyingMaterial is unavailable on this connection"))
    }
    if length < 0 then {
        return Result.error(problem: tls_error("tls: ExportKeyingMaterial length must not be negative"))
    }
    let empty = bytes.new()
    let derived = tls_derive_secret(state.exporter_master_secret, label, empty)
    when derived is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: secret) => {
            let context_hash = crypto.sha256(context)
            return tls_hkdf_expand_label(secret, "exporter", context_hash, length)
        }
    }
    return Result.error(problem: tls_protocol_error("tls: ExportKeyingMaterial failed"))
}

function tls_conn_net_conn(conn: TlsConn) -> TcpStream {
    return conn.stream
}

function tls_conn_local_addr(conn: TlsConn) -> Option<SocketAddress> {
    return conn.local_addr
}

function tls_conn_remote_addr(conn: TlsConn) -> Option<SocketAddress> {
    return conn.remote_addr
}

function tls_conn_ocsp_response(conn: TlsConn) -> Bytes {
    return bytes.copy(conn.state.ocsp_response)
}
