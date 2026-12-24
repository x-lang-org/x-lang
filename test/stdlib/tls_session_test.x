import bytes
import hex
import testing
import tls
import tls_session

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return bytes.new()
}

function expect_parse_error(data: Bytes, label: string) {
    when tls_session.parse_session_state(data) is {
        Result.ok(value: _) => { testing.fail(label + ": invalid session accepted") }
        Result.error(problem: e) => {
            testing.is_true(e.message.length() > 0, label + ": error message")
        }
    }
}

function main() {
    let secret = from_hex("00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff")
    let extra1 = bytes.from_string("extra-one")
    let mutable extra: [[Bytes]] = []
    extra.push(extra1)
    let state = TlsSessionState(version: 772, is_client: false, cipher_suite: 4865, created_at: 1234, secret: secret, extra: extra, ext_master_secret: true, early_data: false, peer_certificates_der: [], ocsp_response: bytes.new(), signed_certificate_timestamps: [], verified_chains_der: [], alpn_protocol: "", use_by: 0, age_add: 0, ticket: bytes.new(), curve_id: 0)
    let encoded = tls_session.session_state_bytes(state)
    let mutable bytes_value = bytes.new()
    when encoded is {
        Result.ok(value: b) => { bytes_value = b }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(hex.encode(bytes_value), "030401130100000000000004d22000112233445566778899aabbccddeeff00112233445566778899aabbccddeeff00000c00000965787472612d6f6e6501000000000000000000", "session encoding")
    let parsed = tls_session.parse_session_state(bytes_value)
    when parsed is {
        Result.ok(value: p) => {
            testing.equal(p.version, 772, "version")
            testing.equal(p.is_client, false, "server")
            testing.equal(p.cipher_suite, 4865, "suite")
            testing.equal(p.created_at, 1234, "created")
            testing.equal(p.extra.length(), 1, "extra len")
            testing.equal(bytes.equal(p.extra[0], extra1), true, "extra bytes")
            testing.equal(p.early_data, false, "early")
            testing.equal(p.curve_id, 0, "server curve id roundtrip")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Load a real certificate for certificate-carrying session states.
    let cert_pem = "-----BEGIN CERTIFICATE-----\nMIIBfzCCASagAwIBAgIBBzAKBggqhkjOPQQDAjApMRIwEAYDVQQDDAlsb2NhbGhv\nc3QxEzARBgNVBAoMClggVExTIFRlc3QwHhcNMjYwMTAxMDAwMDAwWhcNMzUxMjMw\nMDAwMDAwWjApMRIwEAYDVQQDDAlsb2NhbGhvc3QxEzARBgNVBAoMClggVExTIFRl\nc3QwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAAQ9nvT+7D7zCrjYg2rrzL50h+2l\nYsDI3NKyHb0A+iA1zb48CFJq4C0awGUmF7YBVF+2iD0a8OpHabXxNfjcc7yDoz8w\nPTAaBgNVHREEEzARgglsb2NhbGhvc3SHBH8AAAEwDwYDVR0TAQH/BAUwAwEB/zAO\nBgNVHQ8BAf8EBAMCAoQwCgYIKoZIzj0EAwIDRwAwRAIgRa6nDHk2I40KQ0VTWA0A\nWkwaM6AYkUuKGqU5weuJxTECIFW5XEBIJeAp22qXI4pEBL2br5Z0udJa75gXXmYM\nDzJS\n-----END CERTIFICATE-----\n"
    let key_pem = "-----BEGIN PRIVATE KEY-----\nMIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgoOgZZmCGc/XfU+ji\nvrr+99zPamhJFK9belfbcustteehRANCAAQ9nvT+7D7zCrjYg2rrzL50h+2lYsDI\n3NKyHb0A+iA1zb48CFJq4C0awGUmF7YBVF+2iD0a8OpHabXxNfjcc7yD\n-----END PRIVATE KEY-----\n"
    let mutable cert_der = bytes.new()
    when tls.load_x509_key_pair(cert_pem, key_pem) is {
        Result.error(problem: e) => { testing.fail("load cert failed: " + e.message) }
        Result.ok(value: cert) => { cert_der = cert.leaf.raw }
    }
    let ocsp = bytes.from_string("ocsp-response-bytes")
    let sct1 = bytes.from_string("sct-one")
    let sct2 = bytes.from_string("sct-two")
    let mutable peer_ders: [Bytes] = []
    peer_ders.push(cert_der)
    let mutable scts: [[Bytes]] = []
    scts.push(sct1)
    scts.push(sct2)
    let mutable chain: [Bytes] = []
    chain.push(cert_der)
    let mutable chains: [[Bytes]] = []
    chains.push(chain)
    let mutable extra2: [[Bytes]] = []
    extra2.push(extra1)
    extra2.push(bytes.from_string("extra-two"))
    let client_state = TlsSessionState(
        version: 772,
        is_client: true,
        cipher_suite: 4867,
        created_at: 987654321,
        secret: secret,
        extra: extra2,
        ext_master_secret: false,
        early_data: true,
        peer_certificates_der: peer_ders,
        ocsp_response: ocsp,
        signed_certificate_timestamps: scts,
        verified_chains_der: chains,
        alpn_protocol: "h3",
        use_by: 1700000000,
        age_add: 305419896,
        ticket: bytes.from_string("ticket-label"),
        curve_id: 0)
    let mutable client_bytes = bytes.new()
    when tls_session.session_state_bytes(client_state) is {
        Result.error(problem: e) => { testing.fail("client session encode failed: " + e.message) }
        Result.ok(value: data) => { client_bytes = data }
    }
    when tls_session.parse_session_state(client_bytes) is {
        Result.error(problem: e) => { testing.fail("client session parse failed: " + e.message) }
        Result.ok(value: p) => {
            testing.is_true(p.is_client, "client session flag")
            testing.equal(p.version, 772, "client version")
            testing.equal(p.cipher_suite, 4867, "client suite")
            testing.equal(p.created_at, 987654321, "client created")
            testing.equal(p.extra.length(), 2, "client extra count")
            testing.is_true(bytes.equal(p.extra[1], bytes.from_string("extra-two")), "client extra two")
            testing.is_true(p.early_data, "client early data")
            testing.equal(p.alpn_protocol, "h3", "client alpn")
            testing.equal(p.use_by, 1700000000, "client use_by")
            testing.equal(p.age_add, 305419896, "client age_add")
            testing.equal(p.peer_certificates_der.length(), 1, "client peer cert count")
            testing.is_true(bytes.equal(p.peer_certificates_der[0], cert_der), "client peer cert bytes")
            testing.is_true(bytes.equal(p.ocsp_response, ocsp), "client ocsp")
            testing.equal(p.signed_certificate_timestamps.length(), 2, "client scts")
            testing.is_true(bytes.equal(p.signed_certificate_timestamps[0], sct1), "client sct one")
            testing.is_true(bytes.equal(p.signed_certificate_timestamps[1], sct2), "client sct two")
            testing.equal(p.verified_chains_der.length(), 1, "client verified chains")
            testing.equal(p.verified_chains_der[0].length(), 1, "verified chain reconstructed leaf")
            testing.is_true(bytes.equal(p.verified_chains_der[0][0], cert_der), "verified chain leaf")
            testing.equal(p.curve_id, 0, "client curve id roundtrip")
        }
    }

    // TLS 1.2 server session encodes curve ID.
    let legacy_state = TlsSessionState(version: 771, is_client: false, cipher_suite: 49195, created_at: 42, secret: secret, extra: extra, ext_master_secret: false, early_data: false, peer_certificates_der: [], ocsp_response: bytes.new(), signed_certificate_timestamps: [], verified_chains_der: [], alpn_protocol: "", use_by: 0, age_add: 0, ticket: bytes.new(), curve_id: 29)
    let mutable legacy_bytes = bytes.new()
    when tls_session.session_state_bytes(legacy_state) is {
        Result.error(problem: e) => { testing.fail("legacy session encode failed: " + e.message) }
        Result.ok(value: data) => { legacy_bytes = data }
    }
    when tls_session.parse_session_state(legacy_bytes) is {
        Result.error(problem: e) => { testing.fail("legacy session parse failed: " + e.message) }
        Result.ok(value: p) => {
            testing.equal(p.version, 771, "legacy version")
            testing.equal(p.curve_id, 29, "legacy curve id")
        }
    }

    // TLS 1.3 server session encodes and round-trips the negotiated curve ID.
    let server13_state = TlsSessionState(version: 772, is_client: false, cipher_suite: 4865, created_at: 99, secret: secret, extra: [], ext_master_secret: true, early_data: false, peer_certificates_der: [], ocsp_response: bytes.new(), signed_certificate_timestamps: [], verified_chains_der: [], alpn_protocol: "", use_by: 0, age_add: 0, ticket: bytes.new(), curve_id: 29)
    when tls_session.session_state_bytes(server13_state) is {
        Result.error(problem: e) => { testing.fail("server13 encode failed: " + e.message) }
        Result.ok(value: data) => {
            when tls_session.parse_session_state(data) is {
                Result.error(problem: e) => { testing.fail("server13 parse failed: " + e.message) }
                Result.ok(value: p) => {
                    testing.equal(p.version, 772, "server13 version")
                    testing.equal(p.is_client, false, "server13 flag")
                    testing.equal(p.curve_id, 29, "server13 curve id")
                }
            }
        }
    }

    // Invalid encodings.
    expect_parse_error(bytes.new(), "empty session")
    expect_parse_error(bytes.from_string("bad"), "short session")
    expect_parse_error(from_hex("030403130100000000000004d22000112233445566778899aabbccddeeff00112233445566778899aabbccddeeff00000c00000965787472612d6f6e650100000000000000"), "bad session type")
    expect_parse_error(from_hex("030401130100000000000004d22000112233445566778899aabbccddeeff00112233445566778899aabbccddeeff00000c00000965787472612d6f6e650200000000000000"), "bad ext master byte")
    expect_parse_error(from_hex("030401130100000000000004d22000112233445566778899aabbccddeeff00112233445566778899aabbccddeeff00000c00000965787472612d6f6e650102000000000000"), "bad early data byte")
    let empty_certs_state = TlsSessionState(version: 772, is_client: true, cipher_suite: 4865, created_at: 1, secret: secret, extra: extra, ext_master_secret: false, early_data: false, peer_certificates_der: [], ocsp_response: bytes.new(), signed_certificate_timestamps: [], verified_chains_der: [], alpn_protocol: "", use_by: 10, age_add: 1, ticket: bytes.new(), curve_id: 0)
    when tls_session.session_state_bytes(empty_certs_state) is {
        Result.error(problem: e) => { testing.fail("empty cert client encode failed") }
        Result.ok(value: data) => { expect_parse_error(data, "client without certificates") }
    }
    let mutable bad_der: [Bytes] = []
    bad_der.push(bytes.from_string("not-a-certificate"))
    let malformed_cert_state = TlsSessionState(version: 772, is_client: true, cipher_suite: 4865, created_at: 1, secret: secret, extra: extra, ext_master_secret: false, early_data: false, peer_certificates_der: bad_der, ocsp_response: bytes.new(), signed_certificate_timestamps: [], verified_chains_der: [], alpn_protocol: "", use_by: 10, age_add: 1, ticket: bytes.new(), curve_id: 0)
    when tls_session.session_state_bytes(malformed_cert_state) is {
        Result.error(problem: e) => { testing.fail("malformed cert encode failed") }
        Result.ok(value: data) => { expect_parse_error(data, "malformed certificate DER") }
    }

    // NewResumptionState and ResumptionState.
    let mutable cache = tls_session.new_lru_client_session_cache(2)
    let cs_res = tls_session.new_resumption_state(bytes.from_string("ticket"), state)
    let mutable cs = TlsClientSessionState(state: state)
    when cs_res is {
        Result.ok(value: c) => { cs = c }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when tls_session.client_session_state_resumption_state(cs) is {
        Result.error(problem: e) => { testing.fail("resumption state failed: " + e.message) }
        Result.ok(value: pair) => {
            let (ticket, inner) = pair
            when bytes.to_string(ticket) is {
                Result.ok(value: text) => { testing.equal(text, "ticket", "resumption ticket") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.equal(inner.cipher_suite, state.cipher_suite, "resumption state suite")
            testing.is_true(bytes.equal(inner.secret, state.secret), "resumption state secret")
        }
    }
    tls_session.client_session_cache_put(cache, "a", Option.some(value: cs))
    tls_session.client_session_cache_put(cache, "b", Option.some(value: cs))
    when tls_session.client_session_cache_get(cache, "a") is {
        Option.some(value: got) => {
            when bytes.to_string(got.state.ticket) is {
                Result.ok(value: text) => { testing.equal(text, "ticket", "ticket") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Option.none => { testing.fail("missing a") }
    }
    tls_session.client_session_cache_put(cache, "c", Option.some(value: cs))
    when tls_session.client_session_cache_get(cache, "b") is {
        Option.none => { testing.is_true(true, "b evicted") }
        Option.some(value: _) => { testing.fail("b should be evicted") }
    }
    when tls_session.client_session_cache_get(cache, "a") is {
        Option.none => { testing.fail("recently used a should survive") }
        Option.some(value: _) => { }
    }
    tls_session.client_session_cache_put(cache, "c", Option.none)
    when tls_session.client_session_cache_get(cache, "c") is {
        Option.none => { }
        Option.some(value: _) => { testing.fail("removed cache entry still present") }
    }
    let default_cache = tls_session.new_lru_client_session_cache(0)
    testing.equal(default_cache.capacity, 64, "default LRU capacity")
    print("tls session ok")
}
