import bytes
import crypto
import hex
import strings
import testing
import tls
import tls_ech
import x25519
import x509

function r5_load_cert() -> Result<TlsCertificate, Error> {
    let cert_pem = "-----BEGIN CERTIFICATE-----\nMIIBfzCCASagAwIBAgIBBzAKBggqhkjOPQQDAjApMRIwEAYDVQQDDAlsb2NhbGhv\nc3QxEzARBgNVBAoMClggVExTIFRlc3QwHhcNMjYwMTAxMDAwMDAwWhcNMzUxMjMw\nMDAwMDAwWjApMRIwEAYDVQQDDAlsb2NhbGhvc3QxEzARBgNVBAoMClggVExTIFRl\nc3QwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAAQ9nvT+7D7zCrjYg2rrzL50h+2l\nYsDI3NKyHb0A+iA1zb48CFJq4C0awGUmF7YBVF+2iD0a8OpHabXxNfjcc7yDoz8w\nPTAaBgNVHREEEzARgglsb2NhbGhvc3SHBH8AAAEwDwYDVR0TAQH/BAUwAwEB/zAO\nBgNVHQ8BAf8EBAMCAoQwCgYIKoZIzj0EAwIDRwAwRAIgRa6nDHk2I40KQ0VTWA0A\nWkwaM6AYkUuKGqU5weuJxTECIFW5XEBIJeAp22qXI4pEBL2br5Z0udJa75gXXmYM\nDzJS\n-----END CERTIFICATE-----\n"
    let key_pem = "-----BEGIN PRIVATE KEY-----\nMIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgoOgZZmCGc/XfU+ji\nvrr+99zPamhJFK9belfbcustteehRANCAAQ9nvT+7D7zCrjYg2rrzL50h+2lYsDI\n3NKyHb0A+iA1zb48CFJq4C0awGUmF7YBVF+2iD0a8OpHabXxNfjcc7yD\n-----END PRIVATE KEY-----\n"
    return tls.load_x509_key_pair(cert_pem, key_pem)
}

function r5_append_u16(out: Bytes, value: integer) {
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function r5_append_u24(out: Bytes, value: integer) {
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function r5_append_u8_vec(out: Bytes, data: Bytes) {
    bytes.append(out, bytes.length(data) & 255)
    bytes.append_bytes(out, data)
}

function r5_append_u16_vec(out: Bytes, data: Bytes) {
    r5_append_u16(out, bytes.length(data))
    bytes.append_bytes(out, data)
}

function r5_append_u24_vec(out: Bytes, data: Bytes) {
    r5_append_u24(out, bytes.length(data))
    bytes.append_bytes(out, data)
}

function r5_zero_bytes(count: integer) -> Bytes {
    let out = bytes.new(count)
    let mutable i = 0
    while i < count {
        bytes.append(out, 0)
        i += 1
    }
    return out
}

function r5_contains_int(items: [integer], wanted: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == wanted then { return true }
        i += 1
    }
    return false
}

function r5_contains_string(items: [string], wanted: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == wanted then { return true }
        i += 1
    }
    return false
}

function r5_is_hex_char(ch: string) -> boolean {
    if ch >= "0" and ch <= "9" then { return true }
    if ch >= "a" and ch <= "f" then { return true }
    if ch >= "A" and ch <= "F" then { return true }
    return false
}

function r5_keylog_check(line: string) -> Result<unit, Error> {
    let n = line.length()
    if n < 70 then {
        return Result.error(problem: tls.error("keylog line too short"))
    }
    let mutable spaces = 0
    let mutable first_space = -1
    let mutable last_space = -1
    let mutable i = 0
    while i < n {
        if line[i] == ' ' then {
            spaces += 1
            if first_space < 0 then { first_space = i }
            last_space = i
        }
        i += 1
    }
    if spaces != 2 then {
        return Result.error(problem: tls.error("keylog line fields"))
    }
    if first_space <= 0 or last_space - first_space <= 1 or n - last_space <= 2 then {
        return Result.error(problem: tls.error("keylog field lengths"))
    }
    if not strings.starts_with(line, "CLIENT_HANDSHAKE_TRAFFIC_SECRET ") and not strings.starts_with(line, "SERVER_HANDSHAKE_TRAFFIC_SECRET ") and not strings.starts_with(line, "CLIENT_TRAFFIC_SECRET_0 ") and not strings.starts_with(line, "SERVER_TRAFFIC_SECRET_0 ") and not strings.starts_with(line, "EXPORTER_SECRET ") then {
        return Result.error(problem: tls.error("unexpected keylog label"))
    }
    let mutable j = first_space + 1
    while j < last_space {
        let ch = line[j]
        if ch != ' ' and not r5_is_hex_char(ch as string) then {
            return Result.error(problem: tls.error("keylog line non-hex character"))
        }
        j += 1
    }
    return Result.ok(value: ())
}

function r5_keylog_fail(line: string) -> Result<unit, Error> {
    return Result.error(problem: tls.error("keylog writer failed"))
}

function r5_rand_ok(count: integer) -> Result<Bytes, Error> {
    return Result.ok(value: r5_zero_bytes(count))
}

function r5_rand_bad(count: integer) -> Result<Bytes, Error> {
    return Result.ok(value: r5_zero_bytes(count + 1))
}

function r5_time_fixed() -> integer {
    return 1234567890
}

function r5_get_certificate(hello: TlsClientHello) -> Result<TlsCertificate, Error> {
    if hello.server_name != "localhost" then {
        return Result.error(problem: tls.error("unexpected server name"))
    }
    if not r5_contains_int(hello.supported_curves, 29) then {
        return Result.error(problem: tls.error("missing x25519 supported curve"))
    }
    if not r5_contains_int(hello.supported_versions, 772) then {
        return Result.error(problem: tls.error("missing tls13 supported version"))
    }
    if not r5_contains_int(hello.extensions, 57) then {
        return Result.error(problem: tls.error("missing quic transport parameters extension"))
    }
    if not r5_contains_string(hello.supported_protos, "h3") then {
        return Result.error(problem: tls.error("missing h3 alpn"))
    }
    return r5_load_cert()
}

function r5_get_config_none(hello: TlsClientHello) -> Result<Option<TlsConfig>, Error> {
    if hello.server_name != "localhost" then {
        return Result.error(problem: tls.error("unexpected server name"))
    }
    return Result.ok(value: Option.none)
}

function r5_get_config_some(hello: TlsClientHello) -> Result<Option<TlsConfig>, Error> {
    if hello.server_name != "localhost" then {
        return Result.error(problem: tls.error("unexpected server name"))
    }
    let loaded = r5_load_cert()
    let mutable cert = TlsCertificate(certificate_der: [], leaf: x509.dummy_certificate(), chain: [], private_key: x509.dummy_private_key(), ocsp_staple: bytes.new(), signed_certificate_timestamps: [], supported_signature_algorithms: [])
    when loaded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { cert = value }
    }
    testing.is_true(r5_contains_int(cert.supported_signature_algorithms, 0x0403), "certificate signature algorithm populated")
    let mutable certs: [TlsCertificate] = []
    certs.push(cert)
    let cfg = tls.server_config(certs)
    return Result.ok(value: Option.some(value: cfg))
}

function r5_get_config_error(hello: TlsClientHello) -> Result<Option<TlsConfig>, Error> {
    return Result.error(problem: tls.error("get config failed"))
}

function r5_get_client_certificate(info: TlsCertificateRequestInfo) -> Result<TlsCertificate, Error> {
    if info.version != 772 then {
        return Result.error(problem: tls.error("unexpected certificate request version"))
    }
    if not r5_contains_int(info.signature_schemes, 0x0403) then {
        return Result.error(problem: tls.error("missing ecdsa scheme"))
    }
    if info.acceptable_cas.length() == 0 then {
        return Result.error(problem: tls.error("missing acceptable CA"))
    }
    return r5_load_cert()
}

function r5_ech_scalar() -> Bytes {
    return bytes.from_string("0123456789abcdef0123456789abcdef")
}

function r5_x25519_public(scalar: Bytes) -> Bytes {
    when x25519.scalarmult_base(scalar) is {
        Result.ok(value: public_key) => { return public_key }
        Result.error(problem: e) => { testing.fail("x25519 base failed: " + e.message) }
    }
    return bytes.new()
}

function r5_make_ech_config(version: integer, kem_id: integer, public_key: Bytes, kdf_id: integer, aead_id: integer, max_name: integer, public_name_text: string, add_ext: boolean, ext_type: integer, ext_data: Bytes) -> Bytes {
    let content = bytes.new()
    bytes.append(content, 7)
    r5_append_u16(content, kem_id)
    r5_append_u16_vec(content, public_key)
    let suites = bytes.new()
    r5_append_u16(suites, kdf_id)
    r5_append_u16(suites, aead_id)
    r5_append_u16_vec(content, suites)
    bytes.append(content, max_name & 255)
    let name_bytes = bytes.from_string(public_name_text)
    r5_append_u8_vec(content, name_bytes)
    let extensions = bytes.new()
    if add_ext then {
        r5_append_u16(extensions, ext_type)
        r5_append_u16_vec(extensions, ext_data)
    }
    r5_append_u16_vec(content, extensions)
    let out = bytes.new()
    r5_append_u16(out, version)
    r5_append_u16(out, bytes.length(content))
    bytes.append_bytes(out, content)
    return out
}

function r5_valid_ech_config(public_key: Bytes) -> Bytes {
    let mutable empty_ext: Bytes = bytes.new()
    return r5_make_ech_config(0xfe0d, 0x0020, public_key, 0x0001, 0x0001, 64, "example.com", false, 0, empty_ext)
}

function r5_ech_config_list(config: Bytes) -> Bytes {
    let out = bytes.new()
    r5_append_u16_vec(out, config)
    return out
}

function r5_valid_ech_key() -> TlsEncryptedClientHelloKey {
    let scalar = r5_ech_scalar()
    let public_key = r5_x25519_public(scalar)
    let config = r5_valid_ech_config(public_key)
    return TlsEncryptedClientHelloKey(config: config, private_key: scalar, send_as_retry: false)
}

function r5_get_ech_keys_valid(hello: TlsClientHello) -> Result<[TlsEncryptedClientHelloKey], Error> {
    let mutable keys: [TlsEncryptedClientHelloKey] = []
    keys.push(r5_valid_ech_key())
    return Result.ok(value: keys)
}

function r5_get_ech_keys_invalid(hello: TlsClientHello) -> Result<[TlsEncryptedClientHelloKey], Error> {
    let scalar = r5_ech_scalar()
    let public_key = r5_x25519_public(scalar)
    let config = r5_valid_ech_config(public_key)
    let wrong_scalar = bytes.from_string("fedcba9876543210fedcba9876543210")
    let mutable keys: [TlsEncryptedClientHelloKey] = []
    keys.push(TlsEncryptedClientHelloKey(config: config, private_key: wrong_scalar, send_as_retry: true))
    return Result.ok(value: keys)
}

function r5_make_connection_state() -> TlsConnectionState {
    let empty_certs: [X509Certificate] = []
    let empty_scts: [[Bytes]] = []
    return TlsConnectionState(
        version: 772,
        cipher_suite: 4865,
        handshake_complete: true,
        server_name: "localhost",
        peer_certificates: empty_certs,
        verified_chains: false,
        did_resume: false,
        curve_id: 29,
        negotiated_protocol: "h3",
        local_certificate: Option.none,
        negotiated_protocol_is_mutual: true,
        ech_accepted: false,
        hello_retry_request: false,
        ocsp_response: bytes.new(),
        signed_certificate_timestamps: empty_scts,
        tls_unique: bytes.new(),
        exporter_master_secret: r5_zero_bytes(32))
}

function r5_make_session_state(secret: Bytes) -> TlsSessionState {
    let mutable extra: [[Bytes]] = []
    extra.push(bytes.from_string("extra"))
    return TlsSessionState(
        version: 772,
        is_client: false,
        cipher_suite: 4865,
        created_at: 1234,
        secret: secret,
        extra: extra,
        ext_master_secret: false,
        early_data: false,
        peer_certificates_der: [],
        ocsp_response: bytes.new(),
        signed_certificate_timestamps: [],
        verified_chains_der: [],
        alpn_protocol: "",
        use_by: 0,
        age_add: 0,
        ticket: bytes.new(),
        curve_id: 0)
}

function main() {
    // ---------------------------------------------------------- ECH configs
    let scalar = r5_ech_scalar()
    let public_key = r5_x25519_public(scalar)
    let ech_config = r5_valid_ech_config(public_key)
    let ech_list = r5_ech_config_list(ech_config)
    when tls_ech.parse_single(ech_config) is {
        Result.error(problem: e) => { testing.fail("parse single ECHConfig failed: " + e.message) }
        Result.ok(value: maybe) => {
            when maybe is {
                Option.some(value: config) => {
                    testing.equal(config.version, 0xfe0d, "ech version")
                    testing.equal(config.config_id, 7, "ech config id")
                    testing.equal(config.kem_id, 0x0020, "ech kem")
                    testing.is_true(bytes.equal(config.public_key, public_key), "ech public key")
                    testing.equal(config.cipher_suites.length(), 1, "ech suites")
                    testing.equal(config.cipher_suites[0].kdf_id, 1, "ech kdf")
                    testing.equal(config.cipher_suites[0].aead_id, 1, "ech aead")
                    testing.equal(config.max_name_length, 64, "ech max name")
                    testing.equal(config.public_name, "example.com", "ech public name")
                    testing.equal(config.extensions.length(), 0, "ech no extensions")
                    testing.is_true(bytes.equal(config.raw, ech_config), "ech raw")
                }
                Option.none => { testing.fail("valid ECH config skipped") }
            }
        }
    }
    when tls_ech.parse_config_list(ech_list) is {
        Result.error(problem: e) => { testing.fail("parse ECH list failed: " + e.message) }
        Result.ok(value: configs) => { testing.equal(configs.length(), 1, "ech list count") }
    }
    when tls_ech.parse_config_list_valid(ech_list) is {
        Result.error(problem: e) => { testing.fail("valid ECH list rejected: " + e.message) }
        Result.ok(value: configs) => { testing.equal(configs.length(), 1, "valid ech list count") }
    }
    let ech_key = r5_valid_ech_key()
    when tls_ech.validate_key(ech_key) is {
        Result.error(problem: e) => { testing.fail("valid ECH key rejected: " + e.message) }
        Result.ok(value: _) => { }
    }
    let mutable keys: [TlsEncryptedClientHelloKey] = []
    keys.push(ech_key)
    when tls_ech.validate_keys(keys) is {
        Result.error(problem: e) => { testing.fail("valid ECH keys rejected: " + e.message) }
        Result.ok(value: _) => { }
    }
    let wrong_scalar = bytes.from_string("fedcba9876543210fedcba9876543210")
    let wrong_key = TlsEncryptedClientHelloKey(config: ech_config, private_key: wrong_scalar, send_as_retry: false)
    when tls_ech.validate_key(wrong_key) is {
        Result.ok(value: _) => { testing.fail("mismatched ECH key accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "mismatched key error") }
    }
    let extended_config = bytes.new()
    bytes.append_bytes(extended_config, ech_config)
    bytes.append(extended_config, 1)
    let extended_key = TlsEncryptedClientHelloKey(config: extended_config, private_key: scalar, send_as_retry: false)
    when tls_ech.validate_key(extended_key) is {
        Result.ok(value: _) => { testing.fail("extended ECH config accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "extended config error") }
    }
    let short_pub = bytes.slice(public_key, 0, 16)
    let bad_pub_config = r5_valid_ech_config(short_pub)
    when tls_ech.parse_config_list_valid(r5_ech_config_list(bad_pub_config)) is {
        Result.ok(value: _) => { testing.fail("short ECH public key accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "short pub error") }
    }
    let mutable ext_data: Bytes = bytes.from_string("ab")
    let mandatory_config = r5_make_ech_config(0xfe0d, 0x0020, public_key, 0x0001, 0x0001, 64, "example.com", true, 0x8001, ext_data)
    when tls_ech.parse_config_list_valid(r5_ech_config_list(mandatory_config)) is {
        Result.ok(value: _) => { testing.fail("mandatory ECH extension accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "mandatory extension error") }
    }
    let optional_config = r5_make_ech_config(0xfe0d, 0x0020, public_key, 0x0001, 0x0001, 64, "example.com", true, 0x0001, ext_data)
    when tls_ech.parse_config_list_valid(r5_ech_config_list(optional_config)) is {
        Result.error(problem: e) => { testing.fail("optional ECH extension rejected: " + e.message) }
        Result.ok(value: configs) => {
            testing.equal(configs.length(), 1, "optional extension config count")
            testing.equal(configs[0].extensions.length(), 1, "optional extension count")
            testing.equal(configs[0].extensions[0].type_id, 1, "optional extension type")
        }
    }
    let bad_name_config = r5_make_ech_config(0xfe0d, 0x0020, public_key, 0x0001, 0x0001, 64, "bad name!", false, 0, ext_data)
    when tls_ech.parse_config_list_valid(r5_ech_config_list(bad_name_config)) is {
        Result.ok(value: _) => { testing.fail("invalid ECH public name accepted") }
        Result.error(problem: e) => { }
    }
    let bad_kdf_config = r5_make_ech_config(0xfe0d, 0x0020, public_key, 0x0099, 0x0001, 64, "example.com", false, 0, ext_data)
    when tls_ech.parse_config_list_valid(r5_ech_config_list(bad_kdf_config)) is {
        Result.ok(value: _) => { testing.fail("unsupported ECH KDF accepted") }
        Result.error(problem: e) => { }
    }
    let bad_aead_config = r5_make_ech_config(0xfe0d, 0x0020, public_key, 0x0001, 0xffff, 64, "example.com", false, 0, ext_data)
    when tls_ech.parse_config_list_valid(r5_ech_config_list(bad_aead_config)) is {
        Result.ok(value: _) => { testing.fail("export-only ECH AEAD accepted") }
        Result.error(problem: e) => { }
    }
    let unknown_version_config = r5_make_ech_config(0xfe0c, 0x0020, public_key, 0x0001, 0x0001, 64, "example.com", false, 0, ext_data)
    when tls_ech.parse_single(unknown_version_config) is {
        Result.error(problem: e) => { testing.fail("unknown ECH version parse failed") }
        Result.ok(value: maybe) => {
            when maybe is {
                Option.none => { }
                Option.some(value: _) => { testing.fail("unknown ECH version returned config") }
            }
        }
    }
    when tls_ech.parse_config_list_valid(r5_ech_config_list(unknown_version_config)) is {
        Result.ok(value: _) => { testing.fail("unknown ECH version accepted") }
        Result.error(problem: e) => { }
    }
    let malformed_list = bytes.new()
    r5_append_u16(malformed_list, 12)
    bytes.append_bytes(malformed_list, ech_config)
    when tls_ech.parse_config_list(malformed_list) is {
        Result.ok(value: _) => { testing.fail("malformed ECH list accepted") }
        Result.error(problem: e) => { }
    }
    when tls_ech.parse_single(bytes.from_string("short")) is {
        Result.ok(value: _) => { testing.fail("short ECH config accepted") }
        Result.error(problem: e) => { }
    }
    testing.is_true(tls_ech.validate_dns_name("example.com"), "valid dns name")
    testing.is_false(tls_ech.validate_dns_name(""), "empty dns name")
    testing.is_false(tls_ech.validate_dns_name("-bad.com"), "leading hyphen name")
    testing.is_false(tls_ech.validate_dns_name("bad..com"), "double dot name")

    // -------------------------------------------------- load TLS certificate
    let mutable cert = TlsCertificate(certificate_der: [], leaf: x509.dummy_certificate(), chain: [], private_key: x509.dummy_private_key(), ocsp_staple: bytes.new(), signed_certificate_timestamps: [], supported_signature_algorithms: [])
    when r5_load_cert() is {
        Result.error(problem: e) => { testing.fail("load cert failed: " + e.message) }
        Result.ok(value: value) => { cert = value }
    }
    let mutable certs: [TlsCertificate] = []
    certs.push(cert)

    // ------------------------------------------------- ClientHello inspect
    let mutable client_cfg = tls.insecure_config("localhost")
    let mutable protos: [string] = []
    protos.push("h3")
    tls.config_set_next_protos(client_cfg, protos)
    let random32 = r5_zero_bytes(32)
    let public_key32 = r5_x25519_public(r5_ech_scalar())
    let transport_params = bytes.from_string("tp-client")
    let ch_message = tls.build_client_hello_quic(client_cfg, random32, public_key32, transport_params)
    let ch_body = bytes.slice(ch_message, 4, bytes.length(ch_message))
    when tls.parse_client_hello(ch_body) is {
        Result.error(problem: e) => { testing.fail("parse ClientHello failed: " + e.message) }
        Result.ok(value: hello) => {
            testing.equal(hello.server_name, "localhost", "hello server name")
            testing.is_true(hello.supported_tls13, "hello tls13")
            testing.is_true(r5_contains_int(hello.cipher_suites, 4865), "hello aes suite")
            testing.is_true(r5_contains_int(hello.cipher_suites, 4867), "hello chacha suite")
            testing.is_true(r5_contains_int(hello.extensions, 0), "hello sni ext")
            testing.is_true(r5_contains_int(hello.extensions, 10), "hello groups ext")
            testing.is_true(r5_contains_int(hello.extensions, 13), "hello sigalgs ext")
            testing.is_true(r5_contains_int(hello.extensions, 16), "hello alpn ext")
            testing.is_true(r5_contains_int(hello.extensions, 43), "hello versions ext")
            testing.is_true(r5_contains_int(hello.extensions, 51), "hello keyshare ext")
            testing.is_true(r5_contains_int(hello.extensions, 57), "hello quic ext")
            testing.equal(hello.supported_curves.length(), 1, "hello curve count")
            testing.equal(hello.supported_curves[0], 29, "hello x25519 curve")
            testing.equal(hello.supported_versions.length(), 1, "hello version count")
            testing.equal(hello.supported_versions[0], 772, "hello tls13 version")
            testing.equal(hello.supported_protos.length(), 1, "hello alpn count")
            testing.equal(hello.supported_protos[0], "h3", "hello alpn value")
            testing.is_true(hello.transport_parameters_present, "hello transport params present")
            testing.is_true(bytes.equal(hello.transport_parameters, transport_params), "hello transport params bytes")
            testing.equal(bytes.length(hello.x25519_key_share), 32, "hello key share length")
            testing.is_false(hello.hello_retry_request, "hello not retry")
            let ctx = tls.client_hello_info_context(hello)
            testing.is_false(ctx.has_deadline, "hello context background")
            testing.is_false(ctx.canceled, "hello context not canceled")
            when tls.client_hello_info_supports_certificate(hello, cert) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("hello supports certificate failed: " + e.message) }
            }
                    // Configured cipher suites constrain the ClientHello list.
            let mutable suite_cfg = tls.insecure_config("localhost")
            let mut_suites: [integer] = [4867]
            suite_cfg.cipher_suites = mut_suites
            let ch_suite = tls.build_client_hello_quic(suite_cfg, random32, public_key32, transport_params)
            when tls.parse_client_hello(bytes.slice(ch_suite, 4, bytes.length(ch_suite))) is {
                Result.ok(value: hello_suite) => {
                    testing.equal(hello_suite.cipher_suites.length(), 1, "configured cipher suite count")
                    testing.equal(hello_suite.cipher_suites[0], 4867, "configured cipher suite chacha")
                }
                Result.error(problem: e) => { testing.fail("parse configured suite ClientHello failed: " + e.message) }
            }
            // Curve preferences limit the key share.
            let mutable curve_cfg = tls.insecure_config("localhost")
            let mut_curves: [integer] = [23]
            curve_cfg.curve_preferences = mut_curves
            let ch23 = tls.build_client_hello(curve_cfg, random32, public_key32)
            when tls.parse_client_hello(bytes.slice(ch23, 4, bytes.length(ch23))) is {
                Result.ok(value: hello23) => {
                    testing.equal(hello23.supported_curves.length(), 1, "curve preference count")
                    testing.equal(hello23.supported_curves[0], 23, "curve preference p256")
                    testing.equal(bytes.length(hello23.x25519_key_share), 0, "no x25519 key share for p256 preferences")
                }
                Result.error(problem: e) => { testing.fail("parse p256 ClientHello failed: " + e.message) }
            }
        }
    }

    // ---------------------------------------------- Config callbacks and map
    let mutable server_cfg = tls.server_config(certs)
    tls.config_build_name_to_certificate(server_cfg)
    testing.is_true("localhost" in server_cfg.name_to_certificate, "name map contains localhost")
    when tls.name_to_certificate_lookup(server_cfg.name_to_certificate, "localhost") is {
        Option.some(value: found) => {
            testing.equal(found.leaf.subject.common_name, "localhost", "name map cert")
        }
        Option.none => { testing.fail("name lookup failed") }
    }
    let mutable wildcard_map: {string: TlsCertificate} = {}
    wildcard_map["*.example.com"] = cert
    when tls.name_to_certificate_lookup(wildcard_map, "www.example.com") is {
        Option.some(value: _) => { }
        Option.none => { testing.fail("wildcard lookup failed") }
    }
    when tls.name_to_certificate_lookup(wildcard_map, "example.org") is {
        Option.some(value: _) => { testing.fail("wildcard lookup matched other domain") }
        Option.none => { }
    }

    // Build a parsed hello for callback testing.
    let mutable parsed_hello = TlsClientHello(random: bytes.new(), session_id: bytes.new(), cipher_suites: [], x25519_key_share: bytes.new(), server_name: "localhost", signature_schemes: [], supported_tls13: true, supported_protos: [], conn: Option.none, extensions: [], hello_retry_request: false, supported_curves: [], supported_points: [], supported_versions: [], transport_parameters: bytes.new(), transport_parameters_present: false)
    when tls.parse_client_hello(ch_body) is {
        Result.ok(value: h) => { parsed_hello = h }
        Result.error(problem: e) => { testing.fail("reparse hello failed") }
    }
    when tls.config_select_certificate(server_cfg, parsed_hello) is {
        Result.ok(value: selected) => {
            testing.equal(selected.leaf.subject.common_name, "localhost", "name map selected cert")
        }
        Result.error(problem: e) => { testing.fail("name map selection failed: " + e.message) }
    }
    server_cfg.get_certificate = Option.some(value: r5_get_certificate)
    when tls.config_select_certificate(server_cfg, parsed_hello) is {
        Result.ok(value: selected) => {
            testing.equal(selected.leaf.subject.common_name, "localhost", "GetCertificate callback cert")
        }
        Result.error(problem: e) => { testing.fail("GetCertificate callback failed: " + e.message) }
    }
    server_cfg.get_config_for_client = Option.some(value: r5_get_config_none)
    let mutable original_cfg = tls.server_config(certs)
    original_cfg.server_name = "original"
    original_cfg.get_config_for_client = Option.some(value: r5_get_config_none)
    when tls.config_resolve_for_client(original_cfg, parsed_hello) is {
        Result.ok(value: resolved) => {
            testing.equal(resolved.server_name, "original", "GetConfigForClient none returns original")
        }
        Result.error(problem: e) => { testing.fail("GetConfigForClient none failed: " + e.message) }
    }
    original_cfg.get_config_for_client = Option.some(value: r5_get_config_some)
    when tls.config_resolve_for_client(original_cfg, parsed_hello) is {
        Result.ok(value: resolved) => {
            testing.equal(resolved.certificates.length(), 1, "GetConfigForClient some returns new config")
        }
        Result.error(problem: e) => { testing.fail("GetConfigForClient some failed: " + e.message) }
    }
    original_cfg.get_config_for_client = Option.some(value: r5_get_config_error)
    when tls.config_resolve_for_client(original_cfg, parsed_hello) is {
        Result.ok(value: _) => { testing.fail("GetConfigForClient error ignored") }
        Result.error(problem: e) => { testing.equal(e.message, "get config failed", "GetConfigForClient error text") }
    }

    // --------------------------------------------- CertificateRequestInfo
    let mut_schemes: [integer] = [0x0403, 0x0807]
    let sig_data = bytes.new()
    let schemes_block = bytes.new()
    let mutable si = 0
    while si < mut_schemes.length() {
        r5_append_u16(schemes_block, mut_schemes[si])
        si += 1
    }
    r5_append_u16_vec(sig_data, schemes_block)
    let ca_dn = cert.leaf.issuer_raw
    let ca_data = bytes.new()
    let ca_block = bytes.new()
    r5_append_u16_vec(ca_block, ca_dn)
    r5_append_u16_vec(ca_data, ca_block)
    let mutable req_exts = bytes.new()
    r5_append_u16(req_exts, 13)
    r5_append_u16_vec(req_exts, sig_data)
    r5_append_u16(req_exts, 47)
    r5_append_u16_vec(req_exts, ca_data)
    let req_body = bytes.new()
    bytes.append(req_body, 0)
    r5_append_u16_vec(req_body, req_exts)
    when tls.parse_certificate_request(req_body, 772) is {
        Result.error(problem: e) => { testing.fail("parse CertificateRequest failed: " + e.message) }
        Result.ok(value: info) => {
            testing.equal(info.version, 772, "cri version")
            testing.equal(info.signature_schemes.length(), 2, "cri signature schemes")
            testing.is_true(r5_contains_int(info.signature_schemes, 0x0403), "cri ecdsa scheme")
            testing.equal(info.acceptable_cas.length(), 1, "cri acceptable CAS")
            testing.is_true(bytes.equal(info.acceptable_cas[0], ca_dn), "cri CA bytes")
            let info_ctx = tls.certificate_request_info_context(info)
            testing.is_false(info_ctx.has_deadline, "cri background context")
            when tls.certificate_request_info_supports_certificate(info, cert) is {
                Result.ok(value: _) => { testing.is_true(true, "cri supports cert") }
                Result.error(problem: e) => { testing.fail("cri supports cert failed: " + e.message) }
            }
            when tls.parse_certificate_request(bytes.from_string("x"), 772) is {
                Result.ok(value: _) => { testing.fail("truncated CertificateRequest accepted") }
                Result.error(problem: e) => { }
            }
        }
    }
    let mutable bad_schemes: [integer] = []
    bad_schemes.push(0x0807)
    let bad_cri = TlsCertificateRequestInfo(acceptable_cas: [], signature_schemes: bad_schemes, version: 772, context: tls.context_background())
    when tls.certificate_request_info_supports_certificate(bad_cri, cert) is {
        Result.ok(value: _) => { testing.fail("unsupported signature scheme accepted") }
        Result.error(problem: e) => { }
    }
    let mutable wrong_cas: [[Bytes]] = []
    wrong_cas.push(bytes.from_string("wrong-ca"))
    let bad_ca_cri = TlsCertificateRequestInfo(acceptable_cas: wrong_cas, signature_schemes: mut_schemes, version: 772, context: tls.context_background())
    when tls.certificate_request_info_supports_certificate(bad_ca_cri, cert) is {
        Result.ok(value: _) => { testing.fail("unacceptable CA accepted") }
        Result.error(problem: e) => { }
    }
    server_cfg.get_client_certificate = Option.some(value: r5_get_client_certificate)
    when server_cfg.get_client_certificate is {
        Option.some(value: callback_value) => {
            let cb = callback_value
            let info = TlsCertificateRequestInfo(acceptable_cas: wrong_cas, signature_schemes: mut_schemes, version: 772, context: tls.context_background())
            when cb(info) is {
                Result.ok(value: client_cert) => {
                    testing.equal(client_cert.leaf.subject.common_name, "localhost", "GetClientCertificate callback")
                }
                Result.error(problem: e) => { testing.fail("GetClientCertificate callback failed: " + e.message) }
            }
        }
        Option.none => { testing.fail("get_client_certificate missing") }
    }

    // ------------------------------------------------- Certificate OCSP/SCT
    let ocsp = bytes.from_string("ocsp-staple-data")
    let sct1 = bytes.from_string("sct-data-one")
    let sct2 = bytes.from_string("sct-data-two")
    let mutable scts: [[Bytes]] = []
    scts.push(sct1)
    scts.push(sct2)
    let cert_msg = tls.build_certificate_message_full(cert.chain, ocsp, scts)
    let cert_msg_body = bytes.slice(cert_msg, 4, bytes.length(cert_msg))
    when tls.parse_certificates(cert_msg_body) is {
        Result.error(problem: e) => { testing.fail("parse Certificate with OCSP/SCT failed: " + e.message) }
        Result.ok(value: parsed_msg) => {
            testing.equal(parsed_msg.certificates.length(), 1, "parsed cert count")
            testing.is_true(bytes.equal(parsed_msg.ocsp_response, ocsp), "parsed OCSP")
            testing.equal(parsed_msg.signed_certificate_timestamps.length(), 2, "parsed SCT count")
            testing.is_true(bytes.equal(parsed_msg.signed_certificate_timestamps[0], sct1), "parsed SCT one")
            testing.is_true(bytes.equal(parsed_msg.signed_certificate_timestamps[1], sct2), "parsed SCT two")
        }
    }
    when tls.parse_certificates(bytes.from_string("bad")) is {
        Result.ok(value: _) => { testing.fail("truncated Certificate accepted") }
        Result.error(problem: e) => { }
    }

    // ------------------------------------- Rand, Time, KeyLog, Exporters
    let mutable rand_cfg = tls.default_config("localhost")
    rand_cfg.rand = Option.some(value: r5_rand_ok)
    when tls.config_random(rand_cfg, 24) is {
        Result.ok(value: random_bytes) => { testing.equal(bytes.length(random_bytes), 24, "custom rand length") }
        Result.error(problem: e) => { testing.fail("custom rand failed: " + e.message) }
    }
    rand_cfg.rand = Option.some(value: r5_rand_bad)
    when tls.config_random(rand_cfg, 24) is {
        Result.ok(value: _) => { testing.fail("wrong rand length accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "wrong rand length error") }
    }
    testing.equal(tls.config_now(tls.default_config("localhost")), 0, "default time fallback")
    let mutable time_cfg = tls.default_config("localhost")
    time_cfg.time = Option.some(value: r5_time_fixed)
    testing.equal(tls.config_now(time_cfg), 1234567890, "custom time")

    let log_random = r5_zero_bytes(32)
    let log_secret = r5_zero_bytes(32)
    let mutable log_cfg = tls.default_config("localhost")
    log_cfg.key_log_writer = Option.some(value: r5_keylog_check)
    when tls.config_log_secret(log_cfg, "CLIENT_HANDSHAKE_TRAFFIC_SECRET", log_random, log_secret) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("valid keylog writer failed: " + e.message) }
    }
    when tls.config_log_secret(log_cfg, "BAD", log_random, log_secret) is {
        Result.ok(value: _) => { testing.fail("unexpected keylog label accepted") }
        Result.error(problem: e) => { }
    }
    log_cfg.key_log_writer = Option.some(value: r5_keylog_fail)
    when tls.config_log_secret(log_cfg, "CLIENT_TRAFFIC_SECRET_0", log_random, log_secret) is {
        Result.ok(value: _) => { testing.fail("failing keylog writer accepted") }
        Result.error(problem: e) => { testing.equal(e.message, "keylog writer failed", "keylog writer error text") }
    }
    log_cfg.key_log_writer = Option.none
    when tls.config_log_secret(log_cfg, "CLIENT_TRAFFIC_SECRET_0", log_random, log_secret) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("nil keylog writer failed") }
    }

    let mutable export_state = r5_make_connection_state()
    export_state.exporter_master_secret = bytes.from_string("0123456789abcdef0123456789abcdef")
    let export_label = "EXPORTER-r5"
    let export_context = bytes.from_string("context-bytes")
    let exported = tls.connection_state_export_keying_material(export_state, export_label, export_context, 32)
    let secret_step = tls.derive_secret(export_state.exporter_master_secret, export_label, bytes.new())
    let mutable expected = bytes.new()
    when secret_step is {
        Result.ok(value: derived) => {
            let expanded = tls.hkdf_expand_label(derived, "exporter", crypto.sha256(export_context), 32)
            when expanded is {
                Result.ok(value: data) => { expected = data }
                Result.error(problem: e) => { testing.fail("expected export derivation failed") }
            }
        }
        Result.error(problem: e) => { testing.fail("expected exporter derive failed") }
    }
    when exported is {
        Result.ok(value: data) => {
            testing.equal(bytes.length(data), 32, "exported key length")
            testing.is_true(bytes.equal(data, expected), "exporter matches TLS 1.3 Derive-Secret/Expand-Label")
        }
        Result.error(problem: e) => { testing.fail("connection exporter failed: " + e.message) }
    }
    let export_empty = tls.connection_state_export_keying_material(export_state, export_label, bytes.new(), 16)
    when export_empty is {
        Result.ok(value: data) => {
            testing.equal(bytes.length(data), 16, "empty context export length")
            testing.is_false(bytes.equal(data, bytes.slice(expected, 0, 16)), "different context changes exporter")
        }
        Result.error(problem: e) => { testing.fail("empty context exporter failed") }
    }

    // -------------------------------------- Session ticket wrap/unwrap/crypto
    let ticket_secret = bytes.from_string("00112233445566778899aabbccddeeff")
    let session_state = r5_make_session_state(ticket_secret)
    let conn_state = r5_make_connection_state()
    let mutable no_key_cfg = tls.server_config(certs)
    when tls.config_encrypt_ticket(no_key_cfg, conn_state, session_state) is {
        Result.ok(value: _) => { testing.fail("EncryptTicket without keys accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "no ticket keys error") }
    }
    let mutable ticket_keys: [Bytes] = []
    ticket_keys.push(bytes.from_string("0123456789abcdef0123456789abcdef"))
    when tls.config_set_session_ticket_keys(no_key_cfg, ticket_keys) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("SetSessionTicketKeys failed: " + e.message) }
    }
    testing.equal(no_key_cfg.ticket_keys.length(), 1, "ticket keys stored")
    let mut_empty_ticket_keys: [Bytes] = []
    when tls.config_set_session_ticket_keys(no_key_cfg, mut_empty_ticket_keys) is {
        Result.ok(value: _) => { testing.fail("empty ticket key list accepted") }
        Result.error(problem: e) => { }
    }
    let mutable ticket = bytes.new()
    when tls.config_encrypt_ticket(no_key_cfg, conn_state, session_state) is {
        Result.ok(value: data) => {
            ticket = data
            testing.is_true(bytes.length(ticket) >= 48, "encrypted ticket minimum length")
        }
        Result.error(problem: e) => { testing.fail("EncryptTicket failed: " + e.message) }
    }
    when tls.config_decrypt_ticket(no_key_cfg, ticket, conn_state) is {
        Result.ok(value: maybe_state) => {
            when maybe_state is {
                Option.some(value: parsed) => {
                    testing.equal(parsed.cipher_suite, session_state.cipher_suite, "decrypted ticket suite")
                    testing.is_true(bytes.equal(parsed.secret, session_state.secret), "decrypted ticket secret")
                    testing.equal(parsed.extra.length(), 1, "decrypted ticket extra")
                }
                Option.none => { testing.fail("valid ticket decrypt returned none") }
            }
        }
        Result.error(problem: e) => { testing.fail("DecryptTicket failed: " + e.message) }
    }
    let mutable other_cfg = tls.server_config(certs)
    let other_keys: [Bytes] = [bytes.from_string("fedcba9876543210fedcba9876543210")]
    when tls.config_set_session_ticket_keys(other_cfg, other_keys) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("other ticket keys failed") }
    }
    when tls.config_decrypt_ticket(other_cfg, ticket, conn_state) is {
        Result.ok(value: maybe_state) => {
            when maybe_state is {
                Option.none => { }
                Option.some(value: _) => { testing.fail("wrong-key ticket decrypt succeeded") }
            }
        }
        Result.error(problem: e) => { testing.fail("wrong-key decrypt errored: " + e.message) }
    }
    // Tamper the authentication tag.
    let tampered = bytes.new()
    bytes.append_bytes(tampered, bytes.slice(ticket, 0, bytes.length(ticket) - 1))
    let last_byte = (_runtime_bytes_get(ticket, bytes.length(ticket) - 1) & 255) ^ 1
    bytes.append(tampered, last_byte)
    when tls.config_decrypt_ticket(no_key_cfg, tampered, conn_state) is {
        Result.ok(value: maybe_state) => {
            when maybe_state is {
                Option.none => { }
                Option.some(value: _) => { testing.fail("tampered ticket decrypt succeeded") }
            }
        }
        Result.error(problem: e) => { testing.fail("tampered decrypt errored: " + e.message) }
    }
    when tls.config_decrypt_ticket(no_key_cfg, bytes.from_string("short"), conn_state) is {
        Result.ok(value: maybe_state) => {
            when maybe_state is {
                Option.none => { }
                Option.some(value: _) => { testing.fail("short ticket decrypt succeeded") }
            }
        }
        Result.error(problem: e) => { testing.fail("short decrypt errored: " + e.message) }
    }
    // SessionTicketKey field path.
    let mutable key_cfg = tls.server_config(certs)
    key_cfg.session_ticket_key = bytes.from_string("0123456789abcdef0123456789abcdef")
    when tls.config_encrypt_ticket(key_cfg, conn_state, session_state) is {
        Result.error(problem: e) => { testing.fail("SessionTicketKey encrypt failed: " + e.message) }
        Result.ok(value: data) => {
            when tls.config_decrypt_ticket(key_cfg, data, conn_state) is {
                Result.ok(value: maybe_state) => {
                    when maybe_state is {
                        Option.some(value: parsed) => {
                            testing.equal(parsed.cipher_suite, session_state.cipher_suite, "SessionTicketKey roundtrip")
                        }
                        Option.none => { testing.fail("SessionTicketKey decrypt none") }
                    }
                }
                Result.error(problem: e) => { testing.fail("SessionTicketKey decrypt failed: " + e.message) }
            }
        }
    }

    // ------------------------------------------------------ ECH integration
    let mutable ech_client_cfg = tls.insecure_config("localhost")
    ech_client_cfg.encrypted_client_hello_config_list = ech_list
    when tls.config_validate_client_ech(ech_client_cfg) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("valid ECH client config rejected: " + e.message)
        }
    }
    let mutable ech_version_cfg = tls.insecure_config("localhost")
    ech_version_cfg.encrypted_client_hello_config_list = ech_list
    ech_version_cfg.max_version = 771
    when tls.config_validate_client_ech(ech_version_cfg) is {
        Result.ok(value: _) => { testing.fail("ECH client config with max_version TLS 1.2 accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "ECH client version error") }
    }
    let mutable bad_ech_client_cfg = tls.insecure_config("localhost")
    bad_ech_client_cfg.encrypted_client_hello_config_list = bytes.from_string("malformed")
    when tls.config_validate_client_ech(bad_ech_client_cfg) is {
        Result.ok(value: _) => { testing.fail("malformed ECH client list accepted") }
        Result.error(problem: e) => { }
    }
    let mutable ech_server_cfg = tls.server_config(certs)
    ech_server_cfg.encrypted_client_hello_keys = keys
    when tls.config_validate_server_ech(ech_server_cfg, parsed_hello) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("valid server ECH keys rejected: " + e.message) }
    }
    let mutable invalid_server_cfg = tls.server_config(certs)
    let mutable bad_keys: [TlsEncryptedClientHelloKey] = []
    bad_keys.push(wrong_key)
    invalid_server_cfg.encrypted_client_hello_keys = bad_keys
    when tls.config_validate_server_ech(invalid_server_cfg, parsed_hello) is {
        Result.ok(value: _) => { testing.fail("invalid server ECH keys accepted") }
        Result.error(problem: e) => { }
    }
    let mutable ech_hello = parsed_hello
    let mut_ech_exts: [integer] = [0xfe0d]
    ech_hello.extensions = mut_ech_exts
    let mutable offered_cfg = tls.server_config(certs)
    when tls.config_validate_server_ech(offered_cfg, ech_hello) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("server without ECH keys should ignore offered ECH: " + e.message) }
    }
    offered_cfg.get_encrypted_client_hello_keys = Option.some(value: r5_get_ech_keys_valid)
    when tls.config_validate_server_ech(offered_cfg, ech_hello) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("offered ECH with valid callback rejected: " + e.message) }
    }
    offered_cfg.get_encrypted_client_hello_keys = Option.some(value: r5_get_ech_keys_invalid)
    when tls.config_validate_server_ech(offered_cfg, ech_hello) is {
        Result.ok(value: _) => { testing.fail("offered ECH with invalid callback accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "invalid ECH callback error") }
    }

    print("tls r5 ok")
}
