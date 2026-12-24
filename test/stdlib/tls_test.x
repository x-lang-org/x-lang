import bytes
import errors
import hex
import os
import testing
import tls
import x509

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: b) => { return b }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return bytes.new()
}

function main() {
    let cert_result = x509.parse_certificate(from_hex("3082017f30820126a003020102020107300a06082a8648ce3d04030230293112301006035504030c096c6f63616c686f737431133011060355040a0c0a5820544c532054657374301e170d3236303130313030303030305a170d3335313233303030303030305a30293112301006035504030c096c6f63616c686f737431133011060355040a0c0a5820544c5320546573743059301306072a8648ce3d020106082a8648ce3d030107034200043d9ef4feec3ef30ab8d8836aebccbe7487eda562c0c8dcd2b21dbd00fa2035cdbe3c08526ae02d1ac0652617b601545fb6883d1af0ea4769b5f135f8dc73bc83a33f303d301a0603551d110413301182096c6f63616c686f737487047f000001300f0603551d130101ff040530030101ff300e0603551d0f0101ff040403020284300a06082a8648ce3d0403020347003044022045aea70c7936238d0a434553580d005a4c1a33a018914b8a1aa539c1eb89c531022055b95c404825e029db6a97238a4404bd9baf9674b9d25aef98175e660c0f3252"))
    let mutable pool = x509.new_cert_pool()
    when cert_result is {
        Result.ok(value: c) => { x509.cert_pool_add_cert(pool, c) }
        Result.error(problem: e) => { testing.fail("cert parse: " + e.message) }
    }
    let default_config = tls.default_config("localhost")
    testing.equal(default_config.server_name, "localhost", "tls default server name")
    testing.is_false(default_config.insecure_skip_verify, "tls default verifies")
    let zero_key = from_hex("0000000000000000000000000000000000000000000000000000000000000000")
    when tls.hkdf_expand_label(zero_key, "test", bytes.new(), 32) is {
        Result.ok(value: derived) => {
            testing.equal(hex.encode(derived), "33885ea128c7fda05784a7fe9a6ae2776d026d59296e0d5ac22facc7048b4c9f", "tls hkdf expand label")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    if os.environment_present("X_TLS_TEST_PORT") then {
        tls_live_checks(pool)
    } else {
        print("tls live test skipped (set X_TLS_TEST_PORT=24443 with an echo server)")
    }
    print("tls ok")
}

function tls_live_checks(pool: X509CertPool) {
    let config = TlsConfig(server_name: "localhost", ca_certs: pool, insecure_skip_verify: false, certificates: [], min_version: 0, max_version: 0, next_protos: [], verify_peer_certificate: Option.none, verify_connection: Option.none, cipher_suites: [], client_auth: 0, client_cas: x509.new_cert_pool(), client_session_cache: Option.none, curve_preferences: [], dynamic_record_sizing_disabled: false, encrypted_client_hello_config_list: bytes.new(), encrypted_client_hello_keys: [], encrypted_client_hello_rejection_verify: Option.none, get_certificate: Option.none, get_client_certificate: Option.none, get_config_for_client: Option.none, get_encrypted_client_hello_keys: Option.none, key_log_writer: Option.none, name_to_certificate: {}, prefer_server_cipher_suites: false, rand: Option.none, renegotiation: 0, session_ticket_key: bytes.new(), session_tickets_disabled: false, time: Option.none, unwrap_session: Option.none, wrap_session: Option.none, ticket_keys: [])
    when tls.dial("127.0.0.1", 24443, config) is {
        Result.ok(value: conn_value) => {
            let mutable conn = conn_value
            let state = tls.conn_connection_state(conn)
            testing.equal(state.version, tls.VERSION_TLS13, "tls version")
            testing.is_true(state.cipher_suite == tls.AES_128_GCM_SHA256 or state.cipher_suite == tls.CHACHA20_POLY1305_SHA256, "tls suite")
            testing.is_true(state.handshake_complete, "tls complete")
            testing.is_true(state.verified_chains, "tls verified")
            testing.equal(state.peer_certificates.length(), 1, "tls peer cert count")
            when tls.conn_write(conn, bytes.from_string("hello")) is {
                Result.ok(value: n) => { testing.equal(n, 5, "tls write count") }
                Result.error(problem: e) => { testing.fail("tls write: " + e.message) }
            }
            when tls.conn_read(conn, 100) is {
                Result.ok(value: data) => {
                    when bytes.to_string(data) is {
                        Result.ok(value: text) => { testing.equal(text, "pong:hello", "tls echo") }
                        Result.error(problem: e) => { testing.fail("tls echo decode") }
                    }
                }
                Result.error(problem: e) => { testing.fail("tls read: " + e.message) }
            }
            when tls.conn_read(conn, 100) is {
                Result.ok(value: eof) => { testing.equal(bytes.length(eof), 0, "tls close_notify eof") }
                Result.error(problem: e) => { testing.fail("tls eof read: " + e.message) }
            }
            let closed = tls.conn_close(conn)
            print("tls secure ok")
        }
        Result.error(problem: e) => { testing.fail("tls dial: " + e.message) }
    }
    let bad_config = TlsConfig(server_name: "wrong.example", ca_certs: pool, insecure_skip_verify: false, certificates: [], min_version: 0, max_version: 0, next_protos: [], verify_peer_certificate: Option.none, verify_connection: Option.none, cipher_suites: [], client_auth: 0, client_cas: x509.new_cert_pool(), client_session_cache: Option.none, curve_preferences: [], dynamic_record_sizing_disabled: false, encrypted_client_hello_config_list: bytes.new(), encrypted_client_hello_keys: [], encrypted_client_hello_rejection_verify: Option.none, get_certificate: Option.none, get_client_certificate: Option.none, get_config_for_client: Option.none, get_encrypted_client_hello_keys: Option.none, key_log_writer: Option.none, name_to_certificate: {}, prefer_server_cipher_suites: false, rand: Option.none, renegotiation: 0, session_ticket_key: bytes.new(), session_tickets_disabled: false, time: Option.none, unwrap_session: Option.none, wrap_session: Option.none, ticket_keys: [])
    when tls.dial("127.0.0.1", 24443, bad_config) is {
        Result.ok(value: conn_value) => { testing.fail("wrong hostname should fail") }
        Result.error(problem: e) => { print("hostname rejected ok") }
    }
    let insecure = TlsConfig(server_name: "localhost", ca_certs: x509.new_cert_pool(), insecure_skip_verify: true, certificates: [], min_version: 0, max_version: 0, next_protos: [], verify_peer_certificate: Option.none, verify_connection: Option.none, cipher_suites: [], client_auth: 0, client_cas: x509.new_cert_pool(), client_session_cache: Option.none, curve_preferences: [], dynamic_record_sizing_disabled: false, encrypted_client_hello_config_list: bytes.new(), encrypted_client_hello_keys: [], encrypted_client_hello_rejection_verify: Option.none, get_certificate: Option.none, get_client_certificate: Option.none, get_config_for_client: Option.none, get_encrypted_client_hello_keys: Option.none, key_log_writer: Option.none, name_to_certificate: {}, prefer_server_cipher_suites: false, rand: Option.none, renegotiation: 0, session_ticket_key: bytes.new(), session_tickets_disabled: false, time: Option.none, unwrap_session: Option.none, wrap_session: Option.none, ticket_keys: [])
    when tls.dial("127.0.0.1", 24443, insecure) is {
        Result.ok(value: conn_value) => {
            let mutable conn = conn_value
            let insecure_state = tls.conn_connection_state(conn)
            testing.is_false(insecure_state.verified_chains, "insecure not verified")
            when tls.conn_write(conn, bytes.from_string("world")) is {
                Result.ok(value: n) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when tls.conn_read(conn, 100) is {
                Result.ok(value: data) => {
                    when bytes.to_string(data) is {
                        Result.ok(value: text) => { testing.equal(text, "pong:world", "tls insecure echo") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("tls insecure read: " + e.message) }
            }
            let closed2 = tls.conn_close(conn)
            print("tls insecure ok")
        }
        Result.error(problem: e) => { testing.fail("tls insecure dial: " + e.message) }
    }
}
