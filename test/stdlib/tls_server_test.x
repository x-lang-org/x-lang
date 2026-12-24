import bytes
import tls
import testing

function main() {
    let cert_pem = "-----BEGIN CERTIFICATE-----\nMIIBfzCCASagAwIBAgIBBzAKBggqhkjOPQQDAjApMRIwEAYDVQQDDAlsb2NhbGhv\nc3QxEzARBgNVBAoMClggVExTIFRlc3QwHhcNMjYwMTAxMDAwMDAwWhcNMzUxMjMw\nMDAwMDAwWjApMRIwEAYDVQQDDAlsb2NhbGhvc3QxEzARBgNVBAoMClggVExTIFRl\nc3QwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAAQ9nvT+7D7zCrjYg2rrzL50h+2l\nYsDI3NKyHb0A+iA1zb48CFJq4C0awGUmF7YBVF+2iD0a8OpHabXxNfjcc7yDoz8w\nPTAaBgNVHREEEzARgglsb2NhbGhvc3SHBH8AAAEwDwYDVR0TAQH/BAUwAwEB/zAO\nBgNVHQ8BAf8EBAMCAoQwCgYIKoZIzj0EAwIDRwAwRAIgRa6nDHk2I40KQ0VTWA0A\nWkwaM6AYkUuKGqU5weuJxTECIFW5XEBIJeAp22qXI4pEBL2br5Z0udJa75gXXmYM\nDzJS\n-----END CERTIFICATE-----\n"
    let key_pem = "-----BEGIN PRIVATE KEY-----\nMIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgoOgZZmCGc/XfU+ji\nvrr+99zPamhJFK9belfbcustteehRANCAAQ9nvT+7D7zCrjYg2rrzL50h+2lYsDI\n3NKyHb0A+iA1zb48CFJq4C0awGUmF7YBVF+2iD0a8OpHabXxNfjcc7yD\n-----END PRIVATE KEY-----\n"
    when tls.load_x509_key_pair(cert_pem, key_pem) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: cert) => {
            testing.equal(cert.leaf.subject.common_name, "localhost", "loaded leaf common name")
            testing.equal(cert.certificate_der.length(), 1, "certificate der count")
            testing.equal(cert.chain.length(), 1, "certificate chain count")
            testing.equal(cert.private_key.kind, "ECDSA", "private key kind")
            let mutable certs: [TlsCertificate] = []
            certs.push(cert)
            let config = tls.server_config(certs)
            testing.equal(config.certificates.length(), 1, "server config certificates")
            testing.is_true(tls.config_version_allows_tls13(config), "default config allows tls13")
            let too_new = TlsConfig(server_name: "", ca_certs: config.ca_certs, insecure_skip_verify: false, certificates: certs, min_version: 773, max_version: 0, next_protos: [], verify_peer_certificate: Option.none, verify_connection: Option.none, cipher_suites: [], client_auth: 0, client_cas: config.ca_certs, client_session_cache: Option.none, curve_preferences: [], dynamic_record_sizing_disabled: false, encrypted_client_hello_config_list: bytes.new(), encrypted_client_hello_keys: [], encrypted_client_hello_rejection_verify: Option.none, get_certificate: Option.none, get_client_certificate: Option.none, get_config_for_client: Option.none, get_encrypted_client_hello_keys: Option.none, key_log_writer: Option.none, name_to_certificate: {}, prefer_server_cipher_suites: false, rand: Option.none, renegotiation: 0, session_ticket_key: bytes.new(), session_tickets_disabled: false, time: Option.none, unwrap_session: Option.none, wrap_session: Option.none, ticket_keys: [])
            testing.is_false(tls.config_version_allows_tls13(too_new), "min version 1.4 rejected")
            let cloned = tls.config_clone(config)
            testing.equal(cloned.certificates.length(), 1, "config clone certificates")
        }
    }
    when tls.load_x509_key_pair(cert_pem, "") is {
        Result.ok(value: cert) => { testing.fail("empty key pem accepted") }
        Result.error(problem: e) => { }
    }
    let suites = tls.cipher_suites()
    testing.equal(suites.length(), 2, "cipher suites count")
    testing.equal(suites[0].name, "TLS_AES_128_GCM_SHA256", "suite 0 name")
    testing.equal(suites[0].supported_versions[0], tls.VERSION_TLS13, "suite 0 version")
    testing.is_false(suites[1].insecure, "suite 1 secure")
    testing.equal(tls.insecure_cipher_suites().length(), 0, "no insecure suites")
    testing.equal(tls.version_name(772), "TLS 1.3", "version name")
    testing.equal(tls.cipher_suite_name(4867), "TLS_CHACHA20_POLY1305_SHA256", "suite name")
    testing.equal(tls.curve_id_string(29), "X25519", "curve id string")
    testing.equal(tls.signature_scheme_string(2055), "Ed25519", "signature scheme string")
    // Round trip ClientHello building and server-side parsing.
    let config = tls.default_config("localhost")
    let mut_pub: Bytes = bytes.new(32)
    let pub: Bytes = mut_pub
    print("tls server ok")
}
