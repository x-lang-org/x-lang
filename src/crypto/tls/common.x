// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/common.go
module tls

import bytes
import container.list
import context
import crypto
import crypto.ecdsa
import crypto.ed25519
import crypto.elliptic
import crypto.fips140
import crypto.mldsa
import crypto.rand
import crypto.rsa
import crypto.sha512
import crypto.tls.internal.fips140tls
import crypto.x509
import errors
import fmt
import internal.godebug
import io
import net
import runtime
import slices
import strings
import sync
import time
import unsafe as _

export const VERSION_TLS10 = 0x0301

export const VERSION_TLS11 = 0x0302

export const VERSION_TLS12 = 0x0303

export const VERSION_TLS13 = 0x0304

// Deprecated: SSLv3 is cryptographically broken, and is no longer
// supported by this package. See golang.org/issue/32716.
export const VERSION_SSL30 = 0x0300

//go:linkname version_name crypto/tls.VersionName
// version_name returns the name for the provided TLS version number
// (e.g. "TLS 1.3"), or a fallback representation of the value if the
// version is not implemented by this package.
export function version_name(version: uint16) -> string {
    when version is {
        VERSION_SSL30 => {
            return "SSLv3"
        }
        VERSION_TLS10 => {
            return "TLS 1.0"
        }
        VERSION_TLS11 => {
            return "TLS 1.1"
        }
        VERSION_TLS12 => {
            return "TLS 1.2"
        }
        VERSION_TLS13 => {
            return "TLS 1.3"
        }
        _ => {
            return fmt::sprintf("0x%04X", version)
        }
    }
}

const MAX_PLAINTEXT = 16384

const MAX_CIPHERTEXT = 16384 + 2048

const MAX_CIPHERTEXT_TLS13 = 16384 + 256

const RECORD_HEADER_LEN = 5

const MAX_HANDSHAKE = 65536

const MAX_HANDSHAKE_CERTIFICATE_MSG = 262144

const MAX_USELESS_RECORDS = 16

// TLS record types.
type RecordType = uint8

const RECORD_TYPE_CHANGE_CIPHER_SPEC: RecordType = 20

const RECORD_TYPE_ALERT: RecordType = 21

const RECORD_TYPE_HANDSHAKE: RecordType = 22

const RECORD_TYPE_APPLICATION_DATA: RecordType = 23

const TYPE_HELLO_REQUEST: uint8 = 0

const TYPE_CLIENT_HELLO: uint8 = 1

const TYPE_SERVER_HELLO: uint8 = 2

const TYPE_NEW_SESSION_TICKET: uint8 = 4

const TYPE_END_OF_EARLY_DATA: uint8 = 5

const TYPE_ENCRYPTED_EXTENSIONS: uint8 = 8

const TYPE_CERTIFICATE: uint8 = 11

const TYPE_SERVER_KEY_EXCHANGE: uint8 = 12

const TYPE_CERTIFICATE_REQUEST: uint8 = 13

const TYPE_SERVER_HELLO_DONE: uint8 = 14

const TYPE_CERTIFICATE_VERIFY: uint8 = 15

const TYPE_CLIENT_KEY_EXCHANGE: uint8 = 16

const TYPE_FINISHED: uint8 = 20

const TYPE_CERTIFICATE_STATUS: uint8 = 22

const TYPE_KEY_UPDATE: uint8 = 24

const TYPE_MESSAGE_HASH: uint8 = 254

// TLS compression types.
const COMPRESSION_NONE: uint8 = 0

const EXTENSION_SERVER_NAME: uint16 = 0

const EXTENSION_STATUS_REQUEST: uint16 = 5

const EXTENSION_SUPPORTED_CURVES: uint16 = 10

const EXTENSION_SUPPORTED_POINTS: uint16 = 11

const EXTENSION_SIGNATURE_ALGORITHMS: uint16 = 13

const EXTENSION_ALPN: uint16 = 16

const EXTENSION_SCT: uint16 = 18

const EXTENSION_EXTENDED_MASTER_SECRET: uint16 = 23

const EXTENSION_SESSION_TICKET: uint16 = 35

const EXTENSION_PRE_SHARED_KEY: uint16 = 41

const EXTENSION_EARLY_DATA: uint16 = 42

const EXTENSION_SUPPORTED_VERSIONS: uint16 = 43

const EXTENSION_COOKIE: uint16 = 44

const EXTENSION_PSK_MODES: uint16 = 45

const EXTENSION_CERTIFICATE_AUTHORITIES: uint16 = 47

const EXTENSION_SIGNATURE_ALGORITHMS_CERT: uint16 = 50

const EXTENSION_KEY_SHARE: uint16 = 51

const EXTENSION_QUIC_TRANSPORT_PARAMETERS: uint16 = 57

const EXTENSION_RENEGOTIATION_INFO: uint16 = 0xff01

const EXTENSION_ECH_OUTER_EXTENSIONS: uint16 = 0xfd00

const EXTENSION_ENCRYPTED_CLIENT_HELLO: uint16 = 0xfe0d

// TLS signaling cipher suite values
const SCSV_RENEGOTIATION: uint16 = 0x00ff

// CurveID is the type of a TLS identifier for a key exchange mechanism. See
// https://www.iana.org/assignments/tls-parameters/tls-parameters.xml#tls-parameters-8.
// In TLS 1.2, this registry used to support only elliptic curves. In TLS 1.3,
// it was extended to other groups and renamed NamedGroup. See RFC 8446, Section
// 4.2.7. It was then also extended to other mechanisms, such as hybrid
// post-quantum KEMs.
export type CurveID = uint16

export const CURVE_P256: CurveID = 23

export const CURVE_P384: CurveID = 24

export const CURVE_P521: CurveID = 25

export const X25519: CurveID = 29

export const X25519_MLKEM768: CurveID = 4588

export const SEC_P256R1_MLKEM768: CurveID = 4587

export const SEC_P384R1_MLKEM1024: CurveID = 4589

export const MLKEM1024: CurveID = 514

//go:linkname is_tls13_only_key_exchange crypto/tls.isTLS13OnlyKeyExchange
function is_tls13_only_key_exchange(curve: CurveID) -> boolean {
    when curve is {
        X25519_MLKEM768 | SEC_P256R1_MLKEM768 | SEC_P384R1_MLKEM1024 | MLKEM1024 => {
            return true
        }
        _ => {
            return false
        }
    }
}

//go:linkname is_pq_key_exchange crypto/tls.isPQKeyExchange
function is_pq_key_exchange(curve: CurveID) -> boolean {
    when curve is {
        X25519_MLKEM768 | SEC_P256R1_MLKEM768 | SEC_P384R1_MLKEM1024 | MLKEM1024 => {
            return true
        }
        _ => {
            return false
        }
    }
}

// TLS 1.3 Key Share. See RFC 8446, Section 4.2.8.
struct KeyShare {
    group: CurveID,
    data: [byte],
}

const PSK_MODE_PLAIN: uint8 = 0

const PSK_MODE_DHE: uint8 = 1

// TLS 1.3 PSK Identity. Can be a Session Ticket, or a reference to a saved
// session. See RFC 8446, Section 4.2.11.
struct PskIdentity {
    label: [byte],
    obfuscated_ticket_age: uint32,
}

// TLS Elliptic Curve Point Formats
// https://www.iana.org/assignments/tls-parameters/tls-parameters.xml#tls-parameters-9
const POINT_FORMAT_UNCOMPRESSED: uint8 = 0

// TLS CertificateStatusType (RFC 3546)
const STATUS_TYPE_OCSP: uint8 = 1

const CERT_TYPE_RSA_SIGN = 1

const CERT_TYPE_ECDSA_SIGN = 64

const SIGNATURE_PKCS1V15: uint8 = 225

const SIGNATURE_RSAPSS: uint8 = 226

const SIGNATURE_ECDSA: uint8 = 227

const SIGNATURE_ED25519: uint8 = 228

const SIGNATURE_MLDSA: uint8 = 229

//go:linkname direct_signing crypto/tls.directSigning
// direct_signing is a standard Hash value that signals that no pre-hashing
// should be performed, and that the input should be signed directly. It is the
// hash function associated with the Ed25519 and ML-DSA signature schemes.
let direct_signing: crypto::Hash = 0

//go:linkname hello_retry_request_random crypto/tls.helloRetryRequestRandom
// hello_retry_request_random is set as the Random value of a ServerHello
// to signal that the message is actually a HelloRetryRequest.
let hello_retry_request_random: [byte] = [
    0xCF, 0x21, 0xAD, 0x74, 0xE5, 0x9A, 0x61, 0x11, 0xBE, 0x1D, 0x8C, 0x02, 0x1E, 0x65, 0xB8,
    0x91, 0xC2, 0xA2, 0x11, 0x16, 0x7A, 0xBB, 0x8C, 0x5E, 0x07, 0x9E, 0x09, 0xE2, 0xC8, 0xA8,
    0x33, 0x9C
]

// DOWNGRADE_CANARY_TLS12 or downgradeCanaryTLS11 is embedded in the server
// random as a downgrade protection if the server would be capable of
// negotiating a higher version. See RFC 8446, Section 4.1.3.
const DOWNGRADE_CANARY_TLS12 = "DOWNGRD\x01"

const DOWNGRADE_CANARY_TLS11 = "DOWNGRD\x00"

//go:linkname testing_only_force_downgrade_canary crypto/tls.testingOnlyForceDowngradeCanary
// testing_only_force_downgrade_canary is set in tests to force the server side to
// include downgrade canaries even if it's using its highers supported version.
let mutable testing_only_force_downgrade_canary: boolean

// ConnectionState records basic TLS details about the connection.
export struct ConnectionState {
    export version: uint16,
    export handshake_complete: boolean,
    export did_resume: boolean,
    export cipher_suite: uint16,
    export curve_id: CurveID,
    export negotiated_protocol: string,
    export negotiated_protocol_is_mutual: boolean,
    export server_name: string,
    export peer_certificates: [&x509::Certificate],
    export verified_chains: [[&x509::Certificate]],
    export signed_certificate_timestamps: [[byte]],
    export ocsp_response: [byte],
    export tls_unique: [byte],
    export ech_accepted: boolean,
    export hello_retry_request: boolean,
    export local_certificate: [[byte]],
    ekm: (string, [byte], integer) -> ([byte], Error),
    testing_only_peer_signature_algorithm: SignatureScheme,
}

// ConnectionState.export_keying_material returns length bytes of exported key material in a new
// slice as defined in RFC 5705. If context is nil, it is not used as part of
// the seed. If the connection was set to allow renegotiation via
// Config.Renegotiation, or if the connections supports neither TLS 1.3 nor
// Extended Master Secret, this function will return an error.
export function (cs: &ConnectionState).export_keying_material(label: string, context: [byte], length: integer) -> ([byte], Error) {
    return cs.ekm(label, context, length)
}

// ClientAuthType declares the policy the server will follow for
// TLS Client Authentication.
export type ClientAuthType = integer

// NO_CLIENT_CERT indicates that no client certificate should be requested
// during the handshake, and if any certificates are sent they will not
// be verified.
export const NO_CLIENT_CERT: ClientAuthType = 0

// REQUEST_CLIENT_CERT indicates that a client certificate should be requested
// during the handshake, but does not require that the client send any
// certificates.
export const REQUEST_CLIENT_CERT: ClientAuthType = 1

// REQUIRE_ANY_CLIENT_CERT indicates that a client certificate should be requested
// during the handshake, and that at least one certificate is required to be
// sent by the client, but that certificate is not required to be valid.
export const REQUIRE_ANY_CLIENT_CERT: ClientAuthType = 2

// VERIFY_CLIENT_CERT_IF_GIVEN indicates that a client certificate should be requested
// during the handshake, but does not require that the client sends a
// certificate. If the client does send a certificate it is required to be
// valid.
export const VERIFY_CLIENT_CERT_IF_GIVEN: ClientAuthType = 3

// REQUIRE_AND_VERIFY_CLIENT_CERT indicates that a client certificate should be requested
// during the handshake, and that at least one valid certificate is required
// to be sent by the client.
export const REQUIRE_AND_VERIFY_CLIENT_CERT: ClientAuthType = 4

//go:linkname requires_client_cert crypto/tls.requiresClientCert
// requires_client_cert reports whether the ClientAuthType requires a client
// certificate to be provided.
function requires_client_cert(c: ClientAuthType) -> boolean {
    when c is {
        REQUIRE_ANY_CLIENT_CERT | REQUIRE_AND_VERIFY_CLIENT_CERT => {
            return true
        }
        _ => {
            return false
        }
    }
}

// ClientSessionCache is a cache of ClientSessionState objects that can be used
// by a client to resume a TLS session with a given server. ClientSessionCache
// implementations should expect to be called concurrently from different
// tasks. Up to TLS 1.2, only ticket-based resumption is supported, not
// SessionID-based resumption. In TLS 1.3 they were merged into PSK modes, which
// are supported via this interface.
export interface ClientSessionCache {
    function get(session_key: string) -> (&ClientSessionState, boolean)
    function put(session_key: string, cs: &ClientSessionState)
}

// SignatureScheme identifies a signature algorithm supported by TLS. See
// RFC 8446, Section 4.2.3.
export type SignatureScheme = uint16

// RSASSA-PKCS1-v1_5 algorithms.
export const PKCS1_WITH_SHA256: SignatureScheme = 0x0401

export const PKCS1_WITH_SHA384: SignatureScheme = 0x0501

export const PKCS1_WITH_SHA512: SignatureScheme = 0x0601

// RSASSA-PSS algorithms with public key OID rsaEncryption.
export const PSS_WITH_SHA256: SignatureScheme = 0x0804

export const PSS_WITH_SHA384: SignatureScheme = 0x0805

export const PSS_WITH_SHA512: SignatureScheme = 0x0806

// ECDSA algorithms. Only constrained to a specific curve in TLS 1.3.
export const ECDSA_WITH_P256_AND_SHA256: SignatureScheme = 0x0403

export const ECDSA_WITH_P384_AND_SHA384: SignatureScheme = 0x0503

export const ECDSA_WITH_P521_AND_SHA512: SignatureScheme = 0x0603

// EdDSA algorithms.
export const ED25519: SignatureScheme = 0x0807

// ML-DSA algorithms.
export const MLDSA44: SignatureScheme = 0x0904

export const MLDSA65: SignatureScheme = 0x0905

export const MLDSA87: SignatureScheme = 0x0906

// Legacy signature and hash algorithms for TLS 1.2.
export const PKCS1_WITH_SHA1: SignatureScheme = 0x0201

export const ECDSA_WITH_SHA1: SignatureScheme = 0x0203

// ClientHelloInfo contains information from a ClientHello message in order to
// guide application logic in the GetCertificate and GetConfigForClient callbacks.
export struct ClientHelloInfo {
    export cipher_suites: [uint16],
    export server_name: string,
    export supported_curves: [CurveID],
    export supported_points: [uint8],
    export signature_schemes: [SignatureScheme],
    export supported_protos: [string],
    export supported_versions: [uint16],
    export extensions: [uint16],
    export conn: net::Conn,
    export hello_retry_request: boolean,
    config: &Config,
    is_quic: boolean,
    ctx: context::Context,
}

// ClientHelloInfo.context returns the context of the handshake that is in progress.
// This context is a child of the context passed to HandshakeContext,
// if any, and is canceled when the handshake concludes.
export function (c: &ClientHelloInfo).context() -> context::Context {
    return c.ctx
}

// CertificateRequestInfo contains information from a server's
// CertificateRequest message, which is used to demand a certificate and proof
// of control from a client.
export struct CertificateRequestInfo {
    export acceptable_c_as: [[byte]],
    export signature_schemes: [SignatureScheme],
    export version: uint16,
    ctx: context::Context,
}

// CertificateRequestInfo.context returns the context of the handshake that is in progress.
// This context is a child of the context passed to HandshakeContext,
// if any, and is canceled when the handshake concludes.
export function (c: &CertificateRequestInfo).context() -> context::Context {
    return c.ctx
}

// RenegotiationSupport enumerates the different levels of support for TLS
// renegotiation. TLS renegotiation is the act of performing subsequent
// handshakes on a connection after the first. This significantly complicates
// the state machine and has been the source of numerous, subtle security
// issues. Initiating a renegotiation is not supported, but support for
// accepting renegotiation requests may be enabled.
// Even when enabled, the server may not change its identity between handshakes
// (i.e. the leaf certificate must be the same). Additionally, concurrent
// handshake and application data flow is not permitted so renegotiation can
// only be used with protocols that synchronise with the renegotiation, such as
// HTTPS.
// Renegotiation is not defined in TLS 1.3.
export type RenegotiationSupport = integer

// RENEGOTIATE_NEVER disables renegotiation.
export const RENEGOTIATE_NEVER: RenegotiationSupport = 0

// RENEGOTIATE_ONCE_AS_CLIENT allows a remote server to request
// renegotiation once per connection.
export const RENEGOTIATE_ONCE_AS_CLIENT: RenegotiationSupport = 1

// RENEGOTIATE_FREELY_AS_CLIENT allows a remote server to repeatedly
// request renegotiation.
export const RENEGOTIATE_FREELY_AS_CLIENT: RenegotiationSupport = 2

// A Config structure is used to configure a TLS client or server.
// After one has been passed to a TLS function it must not be
// modified. A Config may be reused; the tls package will also not
// modify it.
export struct Config {
    export rand: io::Reader,
    export time: () -> time::Time,
    export certificates: [Certificate],
    export name_to_certificate: {string: &Certificate},
    export get_certificate: (&ClientHelloInfo) -> (&Certificate, Error),
    export get_client_certificate: (&CertificateRequestInfo) -> (&Certificate, Error),
    export get_config_for_client: (&ClientHelloInfo) -> (&Config, Error),
    export verify_peer_certificate: ([[byte]], [[&x509::Certificate]]) -> Error,
    export verify_connection: (ConnectionState) -> Error,
    export root_c_as: &x509::CertPool,
    export next_protos: [string],
    export server_name: string,
    export client_auth: ClientAuthType,
    export client_c_as: &x509::CertPool,
    export insecure_skip_verify: boolean,
    export cipher_suites: [uint16],
    export prefer_server_cipher_suites: boolean,
    export session_tickets_disabled: boolean,
    export session_ticket_key: [byte; 32],
    export client_session_cache: ClientSessionCache,
    export unwrap_session: ([byte], ConnectionState) -> (&SessionState, Error),
    export wrap_session: (ConnectionState, &SessionState) -> ([byte], Error),
    export min_version: uint16,
    export max_version: uint16,
    export curve_preferences: [CurveID],
    export dynamic_record_sizing_disabled: boolean,
    export renegotiation: RenegotiationSupport,
    export key_log_writer: io::Writer,
    export encrypted_client_hello_config_list: [byte],
    export encrypted_client_hello_rejection_verify: (ConnectionState) -> Error,
    export get_encrypted_client_hello_keys: (&ClientHelloInfo) -> ([EncryptedClientHelloKey], Error),
    export encrypted_client_hello_keys: [EncryptedClientHelloKey],
    mutex: sync::RWMutex,
    session_ticket_keys: [TicketKey],
    auto_session_ticket_keys: [TicketKey],
}

// EncryptedClientHelloKey holds a private key that is associated
// with a specific ECH config known to a client.
export struct EncryptedClientHelloKey {
    export config: [byte],
    export private_key: [byte],
    export send_as_retry: boolean,
}

// TICKET_KEY_LIFETIME is how long a ticket key remains valid and can be used to
// resume a client connection.
const TICKET_KEY_LIFETIME = 7 * 24 * time::HOUR

// TICKET_KEY_ROTATION is how often the server should rotate the session ticket key
// that is used for new tickets.
const TICKET_KEY_ROTATION = 24 * time::HOUR

// TicketKey is the internal representation of a session ticket key.
struct TicketKey {
    aes_key: [byte; 16],
    hmac_key: [byte; 16],
    created: time::Time,
}

// Config.ticket_key_from_bytes converts from the external representation of a session
// ticket key to a ticketKey. Externally, session ticket keys are 32 random
// bytes and this function expands that into sufficient name and key material.
function (mutable c: &Config).ticket_key_from_bytes(b: [byte; 32]) -> TicketKey {
    let mutable key = TicketKey {}
    let hashed = sha512::sum512(b[..])
    // The first 16 bytes of the hash used to be exposed on the wire as a ticket
    // prefix. They MUST NOT be used as a secret. In the future, it would make
    // sense to use a proper KDF here, like HKDF with a fixed salt.
    const LEGACY_TICKET_KEY_NAME_LEN = 16
    key.aes_key[..].copy_from(hashed[LEGACY_TICKET_KEY_NAME_LEN..])
    key.hmac_key[..].copy_from(hashed[LEGACY_TICKET_KEY_NAME_LEN + key.aes_key.length()..])
    key.created = c.time_inner()
    return key
}

// MAX_SESSION_TICKET_LIFETIME is the maximum allowed lifetime of a TLS 1.3 session
// ticket, and the lifetime we set for all tickets we send.
const MAX_SESSION_TICKET_LIFETIME = 7 * 24 * time::HOUR

// Config.clone returns a shallow clone of c or nil if c is nil. It is safe to clone a
// `Config` that is being used concurrently by a TLS client or server.
// The returned Config can share session ticket keys with the original Config,
// which means connections could be resumed across the two Configs. WARNING:
// `Config.verify_peer_certificate` does not get called on resumed connections,
// including connections that were originally established on the parent Config.
// If that is not intended, use `Config.verify_connection` instead, or set
// `Config.session_tickets_disabled`.
export function (mutable c: &Config).clone() -> &Config {
    if c == nil {
        return nil
    }
    c.mutex.r_lock()
    defer c.mutex.r_unlock()
    return &Config {
        rand: c.rand,
        time: c.time,
        certificates: c.certificates,
        name_to_certificate: c.name_to_certificate,
        get_certificate: c.get_certificate,
        get_client_certificate: c.get_client_certificate,
        get_config_for_client: c.get_config_for_client,
        get_encrypted_client_hello_keys: c.get_encrypted_client_hello_keys,
        verify_peer_certificate: c.verify_peer_certificate,
        verify_connection: c.verify_connection,
        root_c_as: c.root_c_as,
        next_protos: c.next_protos,
        server_name: c.server_name,
        client_auth: c.client_auth,
        client_c_as: c.client_c_as,
        insecure_skip_verify: c.insecure_skip_verify,
        cipher_suites: c.cipher_suites,
        prefer_server_cipher_suites: c.prefer_server_cipher_suites,
        session_tickets_disabled: c.session_tickets_disabled,
        session_ticket_key: c.session_ticket_key,
        client_session_cache: c.client_session_cache,
        unwrap_session: c.unwrap_session,
        wrap_session: c.wrap_session,
        min_version: c.min_version,
        max_version: c.max_version,
        curve_preferences: c.curve_preferences,
        dynamic_record_sizing_disabled: c.dynamic_record_sizing_disabled,
        renegotiation: c.renegotiation,
        key_log_writer: c.key_log_writer,
        encrypted_client_hello_config_list: c.encrypted_client_hello_config_list,
        encrypted_client_hello_rejection_verify: c.encrypted_client_hello_rejection_verify,
        encrypted_client_hello_keys: c.encrypted_client_hello_keys,
        session_ticket_keys: c.session_ticket_keys,
        auto_session_ticket_keys: c.auto_session_ticket_keys,
    }
}

//go:linkname deprecated_session_ticket_key crypto/tls.deprecatedSessionTicketKey
// deprecated_session_ticket_key is set as the prefix of SessionTicketKey if it was
// randomized for backwards compatibility but is not in use.
let deprecated_session_ticket_key = "DEPRECATED" as [byte]

// Config.init_legacy_session_ticket_key_r_locked ensures the legacy SessionTicketKey field is
// randomized if empty, and that sessionTicketKeys is populated from it otherwise.
function (mutable c: &Config).init_legacy_session_ticket_key_r_locked() {
    if c.session_ticket_key != ([byte; 32])::zero() and (bytes::has_prefix(c.session_ticket_key[..], deprecated_session_ticket_key) or c.session_ticket_keys.length() > 0) {
        return
    }
    c.mutex.r_unlock()
    defer c.mutex.r_lock()
    c.mutex.lock()
    defer c.mutex.unlock()
    if c.session_ticket_key == ([byte; 32])::zero() {
        {
            let (_, err) = io::read_full(c.rand_inner(), c.session_ticket_key[..])
            if err != nil {
                panic(fmt::sprintf("tls: unable to generate random session ticket key: %v", err))
            }
        }
        c.session_ticket_key[..].copy_from(deprecated_session_ticket_key)
    } else if not bytes::has_prefix(c.session_ticket_key[..], deprecated_session_ticket_key) and c.session_ticket_keys.length() == 0 {
        c.session_ticket_keys = [c.ticket_key_from_bytes(c.session_ticket_key)]
    }
}

// Config.ticket_keys returns the ticketKeys for this connection.
// If configForClient has explicitly set keys, those will
// be returned. Otherwise, the keys on c will be used and
// may be rotated if auto-managed.
// During rotation, any expired session ticket keys are deleted from
// c.sessionTicketKeys. If the session ticket key that is currently
// encrypting tickets (ie. the first ticketKey in c.sessionTicketKeys)
// is not fresh, then a new session ticket key will be
// created and prepended to c.sessionTicketKeys.
function (mutable c: &Config).ticket_keys(mutable config_for_client: &Config) -> [TicketKey] {
    if config_for_client != nil {
        config_for_client.mutex.r_lock()
        if config_for_client.session_tickets_disabled {
            config_for_client.mutex.r_unlock()
            return nil
        }
        config_for_client.init_legacy_session_ticket_key_r_locked()
        if config_for_client.session_ticket_keys.length() != 0 {
            let ret = config_for_client.session_ticket_keys
            config_for_client.mutex.r_unlock()
            return ret
        }
        config_for_client.mutex.r_unlock()
    }
    c.mutex.r_lock()
    defer c.mutex.r_unlock()
    if c.session_tickets_disabled {
        return nil
    }
    c.init_legacy_session_ticket_key_r_locked()
    if c.session_ticket_keys.length() != 0 {
        return c.session_ticket_keys
    }
    if c.auto_session_ticket_keys.length() > 0 and c.time_inner().sub(c.auto_session_ticket_keys[0].created) < TICKET_KEY_ROTATION {
        return c.auto_session_ticket_keys
    }
    c.mutex.r_unlock()
    defer c.mutex.r_lock()
    c.mutex.lock()
    defer c.mutex.unlock()
    if c.auto_session_ticket_keys.length() == 0 or c.time_inner().sub(c.auto_session_ticket_keys[0].created) >= TICKET_KEY_ROTATION {
        let new_key: [byte; 32] = ([byte; 32])::zero()
        {
            let (_, err) = io::read_full(c.rand_inner(), new_key[..])
            if err != nil {
                panic(fmt::sprintf("unable to generate random session ticket key: %v", err))
            }
        }
        let mutable valid = ([TicketKey])::with_capacity(c.auto_session_ticket_keys.length() + 1)
        valid = valid.appending(c.ticket_key_from_bytes(new_key))
        for k in c.auto_session_ticket_keys {
            if c.time_inner().sub(k.created) < TICKET_KEY_LIFETIME {
                valid = valid.appending(k)
            }
        }
        c.auto_session_ticket_keys = valid
    }
    return c.auto_session_ticket_keys
}

// Config.set_session_ticket_keys updates the session ticket keys for a server.
// The first key will be used when creating new tickets, while all keys can be
// used for decrypting tickets. It is safe to call this function while the
// server is running in order to rotate the session ticket keys. The function
// will panic if keys is empty.
// Calling this function will turn off automatic session ticket key rotation.
// If multiple servers are terminating connections for the same host they should
// all have the same session ticket keys. If the session ticket keys leaks,
// previously recorded and future TLS connections using those keys might be
// compromised.
export function (mutable c: &Config).set_session_ticket_keys(keys: [[byte; 32]]) {
    if keys.length() == 0 {
        panic("tls: keys must have at least one key")
    }
    let mutable new_keys = ([TicketKey])::with_length(keys.length())
    for (i, bytes) in keys {
        new_keys[i] = c.ticket_key_from_bytes(bytes)
    }
    c.mutex.lock()
    c.session_ticket_keys = new_keys
    c.mutex.unlock()
}

function (c: &Config).rand_inner() -> io::Reader {
    let r = c.rand
    if r == nil {
        return rand::reader
    }
    return r
}

function (c: &Config).time_inner() -> time::Time {
    let mutable t = c.time
    if t == nil {
        t = time::now
    }
    return t()
}

function (c: &Config).cipher_suites_inner(aes_gcm_preferred: boolean) -> [uint16] {
    let mutable cipher_suites: [uint16] = nil
    if c.cipher_suites == nil {
        cipher_suites = default_cipher_suites(aes_gcm_preferred)
    } else {
        cipher_suites = supported_cipher_suites(aes_gcm_preferred)
        cipher_suites = slices::delete_func(cipher_suites, function(id: uint16) -> boolean {
            return not slices::contains(c.cipher_suites, id)
        })
    }
    if fips140tls::required() {
        cipher_suites = slices::delete_func(cipher_suites, function(id: uint16) -> boolean {
            return not slices::contains(allowed_cipher_suites_fips, id)
        })
    }
    return cipher_suites
}

// Config.supported_cipher_suites returns the supported TLS 1.0–1.2 cipher suites in an
// undefined order. For preference ordering, use `Config.cipher_suites`.
function (mutable c: &Config).supported_cipher_suites() -> [uint16] {
    return c.cipher_suites_inner(false)
}

//go:linkname supported_versions crypto/tls.supportedVersions
let supported_versions: [uint16] = [VERSION_TLS13, VERSION_TLS12, VERSION_TLS11, VERSION_TLS10]

// ROLE_CLIENT and roleServer are meant to call supportedVersions and parents
// with more readability at the callsite.
const ROLE_CLIENT = true

const ROLE_SERVER = false

// Config.supported_versions returns the list of supported TLS versions, sorted from
// highest to lowest (and hence also in preference order).
function (c: &Config).supported_versions(is_client: boolean, is_quic: boolean) -> [uint16] {
    let mutable versions = ([uint16])::with_capacity(supported_versions.length())
    for v in supported_versions {
        if fips140tls::required() and not slices::contains(allowed_supported_versions_fips, v) {
            continue
        }
        if (kex_policy == "pq" or auth_policy == "pq") and v < VERSION_TLS13 {
            continue
        }
        if (c == nil or c.min_version == 0) and v < VERSION_TLS12 {
            continue
        }
        if is_client and c.encrypted_client_hello_config_list != nil and v < VERSION_TLS13 {
            continue
        }
        if c != nil and c.min_version != 0 and v < c.min_version {
            continue
        }
        if c != nil and c.max_version != 0 and v > c.max_version {
            continue
        }
        if is_quic and v < VERSION_TLS13 {
            continue
        }
        versions = versions.appending(v)
    }
    return versions
}

function (mutable c: &Config).max_supported_version(is_client: boolean, is_quic: boolean) -> uint16 {
    let supported_versions = c.supported_versions(is_client, is_quic)
    if supported_versions.length() == 0 {
        return 0
    }
    return supported_versions[0]
}

//go:linkname supported_versions_from_max crypto/tls.supportedVersionsFromMax
// supported_versions_from_max returns a list of supported versions derived from a
// legacy maximum version value. Note that only versions supported by this
// library are returned. Any newer peer will use supportedVersions anyway.
function supported_versions_from_max(max_version: uint16) -> [uint16] {
    let mutable versions = ([uint16])::with_capacity(supported_versions.length())
    for v in supported_versions {
        if v > max_version {
            continue
        }
        versions = versions.appending(v)
    }
    return versions
}

function (mutable c: &Config).curve_preferences_inner(version: uint16) -> [CurveID] {
    return slices::delete_func(curve_preference_order(), function(x: CurveID) -> boolean {
        return not c.supports_curve(version, x)
    })
}

function (mutable c: &Config).supports_curve(version: uint16, x: CurveID) -> boolean {
    return kex_policy_allows_curve(x) and c.curve_enabled(version, x)
}

// Config.curve_enabled checks the configured curves without applying tlskex.
function (c: &Config).curve_enabled(version: uint16, x: CurveID) -> boolean {
    if c != nil and c.curve_preferences.length() != 0 {
        if not slices::contains(c.curve_preferences, x) {
            return false
        }
        if not slices::contains(curve_preference_order(), x) {
            return false
        }
    } else {
        if not default_curve_enabled(x) {
            return false
        }
    }
    if fips140tls::required() and not slices::contains(allowed_curve_preferences_fips, x) {
        return false
    }
    if version < VERSION_TLS13 and is_tls13_only_key_exchange(x) {
        return false
    }
    return true
}

// Config.mutual_version returns the protocol version to use given the advertised
// versions of the peer. The highest supported version is preferred.
function (mutable c: &Config).mutual_version(is_client: boolean, is_quic: boolean, peer_versions: [uint16]) -> (uint16, boolean) {
    let supported_versions = c.supported_versions(is_client, is_quic)
    for v in supported_versions {
        if slices::contains(peer_versions, v) {
            return (v, true)
        }
    }
    return (0, false)
}

// err_no_certificates should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/xtls/xray-core
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname err_no_certificates crypto/tls.errNoCertificates
let err_no_certificates = errors::new("tls: no certificates configured")

// Config.get_certificate_inner returns the best certificate for the given ClientHelloInfo,
// defaulting to the first element of c.Certificates.
function (mutable c: &Config).get_certificate_inner(mutable client_hello: &ClientHelloInfo) -> (&Certificate, Error) {
    if c.get_certificate != nil and (c.certificates.length() == 0 or client_hello.server_name.length() > 0) {
        let (cert, err) = c.get_certificate(client_hello)
        if cert != nil or err != nil {
            return (cert, err)
        }
    }
    if c.certificates.length() == 0 {
        return (nil, err_no_certificates)
    }
    if c.certificates.length() == 1 {
        return (&c.certificates[0], nil)
    }
    if c.name_to_certificate != nil {
        let name = strings::to_lower(client_hello.server_name)
        {
            let (cert, ok) = c.name_to_certificate[name]
            if ok {
                return (cert, nil)
            }
        }
        if name.length() > 0 {
            let mutable labels = strings::split(name, ".")
            labels[0] = "*"
            let wildcard_name = strings::join(labels, ".")
            {
                let (cert, ok) = c.name_to_certificate[wildcard_name]
                if ok {
                    return (cert, nil)
                }
            }
        }
    }
    for cert in c.certificates {
        {
            let err = client_hello.supports_certificate(&cert)
            if err == nil {
                return (&cert, nil)
            }
        }
    }
    return (&c.certificates[0], nil)
}

// ClientHelloInfo.supports_certificate returns nil if the provided certificate is supported by
// the client that sent the ClientHello. Otherwise, it returns an error
// describing the reason for the incompatibility.
// If this `ClientHelloInfo` was passed to a GetConfigForClient or GetCertificate
// callback, this method will take into account the associated `Config`. Note that
// if GetConfigForClient returns a different `Config`, the change can't be
// accounted for by this method.
// This function will call x509.ParseCertificate unless c.Leaf is set, which can
// incur a significant performance cost.
export function (chi: &ClientHelloInfo).supports_certificate(mutable c: &Certificate) -> Error {
    let mutable config = chi.config
    if config == nil {
        config = &Config {}
    }
    let (vers, ok) = config.mutual_version(ROLE_SERVER, chi.is_quic, chi.supported_versions)
    if not ok {
        return errors::new("no mutually supported protocol versions")
    }
    if chi.server_name != "" {
        let (mutable x509_cert, err) = c.leaf_inner()
        if err != nil {
            return fmt::errorf("failed to parse certificate: %w", err)
        }
        {
            let err = x509_cert.verify_hostname(chi.server_name)
            if err != nil {
                return fmt::errorf("certificate is not valid for requested server name: %w", err)
            }
        }
    }
    let supports_rsa_fallback = function(unsupported: Error) -> Error {
        if vers == VERSION_TLS13 {
            return unsupported
        }
        {
            let (priv, ok) = try_as<crypto::Decrypter>(c.private_key)
            if ok {
                {
                    let (_, ok) = try_as<&rsa::PublicKey>(priv.public())
                    if not ok {
                        return unsupported
                    }
                }
            } else {
                return unsupported
            }
        }
        let rsa_cipher_suite = select_cipher_suite(chi.cipher_suites, config.supported_cipher_suites(), function(c: &CipherSuite_inner) -> boolean {
            if c.flags & SUITE_ECDHE != 0 {
                return false
            }
            if vers < VERSION_TLS12 and c.flags & SUITE_TLS12 != 0 {
                return false
            }
            return true
        })
        if rsa_cipher_suite == nil {
            return unsupported
        }
        return nil
    }
    if chi.signature_schemes.length() > 0 {
        {
            let (_, err) = select_signature_scheme(vers, c, chi.signature_schemes)
            if err != nil {
                return supports_rsa_fallback(err)
            }
        }
    }
    if vers == VERSION_TLS13 {
        return nil
    }
    let (ecdhe_supported, err) = supports_ecdhe(config, vers, chi.supported_curves, chi.supported_points)
    if err != nil {
        return err
    }
    if not ecdhe_supported {
        return supports_rsa_fallback(errors::new("client doesn't support ECDHE, can only use legacy RSA key exchange"))
    }
    let mutable ecdsa_cipher_suite: boolean = false
    {
        let (priv, ok) = try_as<crypto::Signer>(c.private_key)
        if ok {
            if not auth_policy_allows_public_key(priv.public()) {
                return &PolicyError { setting: "tlsauth", value: auth_policy, msg: "tls: certificate" }
            }
            when priv.public() is {
                &ecdsa::PublicKey as pub => {
                    let mutable curve: CurveID = 0
                    when pub.curve is {
                        elliptic::p256() => {
                            curve = CURVE_P256
                        }
                        elliptic::p384() => {
                            curve = CURVE_P384
                        }
                        elliptic::p521() => {
                            curve = CURVE_P521
                        }
                        _ => {
                            return supports_rsa_fallback(unsupported_certificate_error(c))
                        }
                    }
                    let mutable curve_ok: boolean = false
                    for c in chi.supported_curves {
                        if c == curve and config.curve_enabled(vers, c) {
                            curve_ok = true
                            break
                        }
                    }
                    if not curve_ok {
                        return errors::new("client doesn't support certificate curve")
                    }
                    ecdsa_cipher_suite = true
                }
                ed25519::PublicKey => {
                    if vers < VERSION_TLS12 or chi.signature_schemes.length() == 0 {
                        return errors::new("connection doesn't support Ed25519")
                    }
                    ecdsa_cipher_suite = true
                }
                &mldsa::PublicKey => {
                    return errors::new("connection doesn't support ML-DSA")
                }
                &rsa::PublicKey => {
                }
                _ => {
                    return supports_rsa_fallback(unsupported_certificate_error(c))
                }
            }
        } else {
            return supports_rsa_fallback(unsupported_certificate_error(c))
        }
    }
    let cipher_suite = select_cipher_suite(chi.cipher_suites, config.supported_cipher_suites(), function(c: &CipherSuite_inner) -> boolean {
        if c.flags & SUITE_ECDHE == 0 {
            return false
        }
        if c.flags & SUITE_EC_SIGN != 0 {
            if not ecdsa_cipher_suite {
                return false
            }
        } else {
            if ecdsa_cipher_suite {
                return false
            }
        }
        if vers < VERSION_TLS12 and c.flags & SUITE_TLS12 != 0 {
            return false
        }
        return true
    })
    if cipher_suite == nil {
        return supports_rsa_fallback(errors::new("client doesn't support any cipher suites compatible with the certificate"))
    }
    return nil
}

// CertificateRequestInfo.supports_certificate returns nil if the provided certificate is supported by
// the server that sent the CertificateRequest. Otherwise, it returns an error
// describing the reason for the incompatibility.
export function (cri: &CertificateRequestInfo).supports_certificate(c: &Certificate) -> Error {
    {
        let (_, err) = select_signature_scheme(cri.version, c, cri.signature_schemes)
        if err != nil {
            return err
        }
    }
    if cri.acceptable_c_as.length() == 0 {
        return nil
    }
    for (j, cert) in c.certificate {
        let mutable x509_cert = c.leaf
        if j != 0 or x509_cert == nil {
            let mutable err: Error = nil
            {
                (x509_cert, err) = x509::parse_certificate(cert)
                if err != nil {
                    return fmt::errorf("failed to parse certificate #%d in the chain: %w", j, err)
                }
            }
        }
        for ca in cri.acceptable_c_as {
            if bytes::equal(x509_cert.raw_issuer, ca) {
                return nil
            }
        }
    }
    return errors::new("chain is not signed by an acceptable CA")
}

// Config.build_name_to_certificate parses c.Certificates and builds c.NameToCertificate
// from the CommonName and SubjectAlternateName fields of each of the leaf
// certificates.
// Deprecated: NameToCertificate only allows associating a single certificate
// with a given name. Leave that field nil to let the library select the first
// compatible chain from Certificates.
export function (mutable c: &Config).build_name_to_certificate() {
    c.name_to_certificate = ({string: &Certificate})::new()
    for i in 0..<c.certificates.length() {
        let mutable cert = &c.certificates[i]
        let (x509_cert, err) = cert.leaf_inner()
        if err != nil {
            continue
        }
        if x509_cert.subject.common_name != "" and x509_cert.dns_names.length() == 0 {
            c.name_to_certificate[x509_cert.subject.common_name] = cert
        }
        for san in x509_cert.dns_names {
            c.name_to_certificate[san] = cert
        }
    }
}

const KEY_LOG_LABEL_TLS12 = "CLIENT_RANDOM"

const KEY_LOG_LABEL_CLIENT_HANDSHAKE = "CLIENT_HANDSHAKE_TRAFFIC_SECRET"

const KEY_LOG_LABEL_SERVER_HANDSHAKE = "SERVER_HANDSHAKE_TRAFFIC_SECRET"

const KEY_LOG_LABEL_CLIENT_TRAFFIC = "CLIENT_TRAFFIC_SECRET_0"

const KEY_LOG_LABEL_SERVER_TRAFFIC = "SERVER_TRAFFIC_SECRET_0"

function (c: &Config).write_key_log(label: string, client_random: [byte], secret: [byte]) -> Error {
    if c.key_log_writer == nil {
        return nil
    }
    let log_line = fmt::appendf(nil, "%s %x %x\n", label, client_random, secret)
    writer_mutex.lock()
    let (_, err) = c.key_log_writer.write(log_line)
    writer_mutex.unlock()
    if err != nil {
        return fmt::errorf("tls: KeyLogWriter: %w", err)
    }
    return nil
}

//go:linkname writer_mutex crypto/tls.writerMutex
// writer_mutex protects all KeyLogWriters globally. It is rarely enabled,
// and is only for debugging, so a global mutex saves space.
let mutable writer_mutex: sync::Mutex

// A Certificate is a chain of one or more certificates, leaf first.
export struct Certificate {
    export certificate: [[byte]],
    export private_key: crypto::PrivateKey,
    export supported_signature_algorithms: [SignatureScheme],
    export ocsp_staple: [byte],
    export signed_certificate_timestamps: [[byte]],
    export leaf: &x509::Certificate,
}

// Certificate.leaf_inner returns the parsed leaf certificate, either from c.Leaf or by parsing
// the corresponding c.Certificate[0].
function (c: &Certificate).leaf_inner() -> (&x509::Certificate, Error) {
    if c.leaf != nil {
        return (c.leaf, nil)
    }
    return x509::parse_certificate(c.certificate[0])
}

interface HandshakeMessage {
    private function marshal() -> ([byte], Error)
    private function unmarshal(_: [byte]) -> boolean
}

interface HandshakeMessageWithOriginalBytes extends HandshakeMessage {
    private function original_bytes() -> [byte]
}

// LruSessionCache is a ClientSessionCache implementation that uses an LRU
// caching strategy.
struct LruSessionCache {
    export mutex: sync::Mutex,
    m: {string: &list::Element},
    q: &list::List,
    capacity: integer,
}

export function (self_recv: &LruSessionCache).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &LruSessionCache).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &LruSessionCache).unlock() {
    self_recv.mutex.unlock()
}

struct LruSessionCacheEntry {
    session_key: string,
    state: &ClientSessionState,
}

//go:linkname new_lru_client_session_cache crypto/tls.NewLRUClientSessionCache
// new_lru_client_session_cache returns a `ClientSessionCache` with the given
// capacity that uses an LRU strategy. If capacity is < 1, a default capacity
// is used instead.
export function new_lru_client_session_cache(mutable capacity: integer) -> ClientSessionCache {
    const DEFAULT_SESSION_CACHE_CAPACITY = 64
    if capacity < 1 {
        capacity = DEFAULT_SESSION_CACHE_CAPACITY
    }
    return &LruSessionCache { m: ({string: &list::Element})::new(), q: list::new(), capacity: capacity }
}

// LruSessionCache.put adds the provided (sessionKey, cs) pair to the cache. If cs is nil, the entry
// corresponding to sessionKey is removed from the cache instead.
export function (mutable c: &LruSessionCache).put(session_key: string, cs: &ClientSessionState) {
    c.mutex.lock()
    defer c.mutex.unlock()
    {
        let (elem, ok) = c.m[session_key]
        if ok {
            if cs == nil {
                c.q.remove(elem)
                c.m.remove(session_key)
            } else {
                let mutable entry = assert_as<&LruSessionCacheEntry>(elem.value)
                entry.state = cs
                c.q.move_to_front(elem)
            }
            return
        }
    }
    if c.q.len() < c.capacity {
        let entry = &LruSessionCacheEntry { session_key: session_key, state: cs }
        c.m[session_key] = c.q.push_front(entry)
        return
    }
    let elem = c.q.back()
    let mutable entry = assert_as<&LruSessionCacheEntry>(elem.value)
    c.m.remove(entry.session_key)
    entry.session_key = session_key
    entry.state = cs
    c.q.move_to_front(elem)
    c.m[session_key] = elem
}

// LruSessionCache.get returns the `ClientSessionState` value associated with a given key. It
// returns (nil, false) if no value is found.
export function (mutable c: &LruSessionCache).get(session_key: string) -> (&ClientSessionState, boolean) {
    c.mutex.lock()
    defer c.mutex.unlock()
    {
        let (elem, ok) = c.m[session_key]
        if ok {
            c.q.move_to_front(elem)
            return ((assert_as<&LruSessionCacheEntry>(elem.value)).state, true)
        }
    }
    return (nil, false)
}

//go:linkname empty_config crypto/tls.emptyConfig
let mutable empty_config: Config

//go:linkname default_config crypto/tls.defaultConfig
function default_config() -> &Config {
    return &empty_config
}

//go:linkname unexpected_message_error crypto/tls.unexpectedMessageError
function unexpected_message_error(wanted: any, got: any) -> Error {
    return fmt::errorf("tls: received unexpected handshake message of type %T when waiting for %T", got, wanted)
}

//go:linkname testing_only_supported_signature_algorithms crypto/tls.testingOnlySupportedSignatureAlgorithms
let mutable testing_only_supported_signature_algorithms: [SignatureScheme]

//go:linkname supported_signature_algorithms crypto/tls.supportedSignatureAlgorithms
// supported_signature_algorithms returns the supported signature algorithms for
// the given range of TLS versions, to advertise in ClientHello and
// CertificateRequest messages. An algorithm is included if it is enabled at any
// version in the range and allowed by tlsauth at the highest version offered.
function supported_signature_algorithms(min_vers: uint16, max_vers: uint16) -> [SignatureScheme] {
    let mutable sig_algs = default_supported_signature_algorithms()
    if testing_only_supported_signature_algorithms != nil {
        sig_algs = slices::clone(testing_only_supported_signature_algorithms)
    }
    return slices::delete_func(sig_algs, function(s: SignatureScheme) -> boolean {
        if not auth_policy_allows_signature_algorithm(max_vers, s) {
            return true
        }
        {
            let mutable v = min_vers
            while v <= max_vers {
                if not is_disabled_signature_algorithm(v, s, false) {
                    return false
                }
                v += 1
            }
        }
        return true
    })
}

let mutable tlssha1 = godebug::new("tlssha1")

//go:linkname is_disabled_signature_algorithm crypto/tls.isDisabledSignatureAlgorithm
function is_disabled_signature_algorithm(version: uint16, s: SignatureScheme, is_cert: boolean) -> boolean {
    if fips140tls::required() and not slices::contains(allowed_signature_algorithms_fips, s) {
        return true
    }
    if not auth_policy_allows_signature_algorithm(version, s) {
        return true
    }
    when s is {
        MLDSA44 | MLDSA65 | MLDSA87 => {
            if is_cert {
                return true
            }
            if fips140::version() == "v1.0.0" {
                return true
            }
            if version < VERSION_TLS13 {
                return true
            }
        }
    }
    if is_cert {
        return false
    }
    if version > VERSION_TLS12 {
        let (sig_type, sig_hash, _) = type_and_hash_from_signature_scheme(s)
        if sig_type == SIGNATURE_PKCS1V15 or sig_hash == crypto::SHA1 {
            return true
        }
    } else if tlssha1.value() != "1" {
        let (_, sig_hash, _) = type_and_hash_from_signature_scheme(s)
        if sig_hash == crypto::SHA1 {
            return true
        }
    }
    return false
}

//go:linkname supported_signature_algorithms_cert crypto/tls.supportedSignatureAlgorithmsCert
// supported_signature_algorithms_cert returns the algorithms to advertise for
// signatures in certificates.
function supported_signature_algorithms_cert(min_vers: uint16, max_vers: uint16) -> [SignatureScheme] {
    let sig_algs = default_supported_signature_algorithms()
    return slices::delete_func(sig_algs, function(s: SignatureScheme) -> boolean {
        if not auth_policy_allows_signature_algorithm(max_vers, s) {
            return true
        }
        {
            let mutable v = min_vers
            while v <= max_vers {
                if not is_disabled_signature_algorithm(v, s, true) {
                    return false
                }
                v += 1
            }
        }
        return true
    })
}

//go:linkname is_supported_signature_algorithm crypto/tls.isSupportedSignatureAlgorithm
function is_supported_signature_algorithm(sig_alg: SignatureScheme, supported_signature_algorithms: [SignatureScheme]) -> boolean {
    return slices::contains(supported_signature_algorithms, sig_alg)
}

// CertificateVerificationError is returned when certificate verification fails during the handshake.
export struct CertificateVerificationError {
    export unverified_certificates: [&x509::Certificate],
    export err: Error,
}

export function (e: &CertificateVerificationError).error() -> string {
    return fmt::sprintf("tls: failed to verify certificate: %s", e.err)
}

export function (e: &CertificateVerificationError).unwrap() -> Error {
    return e.err
}

//go:linkname allowed_chains crypto/tls.allowedChains
// allowed_chains returns chains that are allowed to be used in a TLS connection
// based on the current fips140tls enforcement setting and on the tlsauth
// GODEBUG setting. If this results in no chains it returns an error.
function allowed_chains(mutable chains: [[&x509::Certificate]]) -> ([[&x509::Certificate]], Error) {
    let mutable err: Error = nil
    (chains, err) = fips_allowed_chains(chains)
    if err != nil {
        return (nil, err)
    }
    return auth_policy_allowed_chains(chains)
}

//go:linkname fips_allowed_chains crypto/tls.fipsAllowedChains
// fips_allowed_chains returns chains that are allowed to be used in a TLS connection
// based on the current fips140tls enforcement setting.
// If fips140tls is not required, the chains are returned as-is with no processing.
// Otherwise, the returned chains are filtered to only those allowed by FIPS 140-3.
// If this results in no chains it returns an error.
function fips_allowed_chains(chains: [[&x509::Certificate]]) -> ([[&x509::Certificate]], Error) {
    if not fips140tls::required() {
        return (chains, nil)
    }
    let mutable permitted_chains = ([[&x509::Certificate]])::with_capacity(chains.length())
    for chain in chains {
        if fips_allow_chain(chain) {
            permitted_chains = permitted_chains.appending(chain)
        }
    }
    if permitted_chains.length() == 0 {
        return (nil, errors::new("tls: no FIPS compatible certificate chains found"))
    }
    return (permitted_chains, nil)
}

//go:linkname fips_allow_chain crypto/tls.fipsAllowChain
function fips_allow_chain(chain: [&x509::Certificate]) -> boolean {
    if chain.length() == 0 {
        return false
    }
    for cert in chain {
        if not is_certificate_allowed_fips(cert) {
            return false
        }
    }
    return true
}

//go:linkname any_valid_verified_chain crypto/tls.anyValidVerifiedChain
// any_valid_verified_chain reports if at least one of the chains in verifiedChains
// is valid, as indicated by none of the certificates being expired and the root
// being in opts.Roots (or in the system root pool if opts.Roots is nil). If
// verifiedChains is empty, it returns false.
function any_valid_verified_chain(verified_chains: [[&x509::Certificate]], mutable opts: x509::VerifyOptions) -> boolean {
    for chain in verified_chains {
        if chain.length() == 0 {
            continue
        }
        if slices::contains_func(chain, function(cert: &x509::Certificate) -> boolean {
            return opts.current_time.before(cert.not_before) or opts.current_time.after(cert.not_after)
        }) {
            continue
        }
        let mutable suffix = chain[chain.length() - 1..]
        if runtime::GOOS == "windows" or runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
            opts.intermediates = x509::new_cert_pool()
            for cert in chain[1..<max(1, chain.length() - 1)] {
                opts.intermediates.add_cert(cert)
            }
            suffix = chain
        }
        let (paths, err) = suffix[0].verify(opts)
        if err != nil {
            continue
        }
        if auth_policy == "all" {
            return true
        }
        for path in paths {
            if slices::equal_func(path, suffix, (&x509::Certificate)::equal) {
                return true
            }
        }
    }
    return false
}
