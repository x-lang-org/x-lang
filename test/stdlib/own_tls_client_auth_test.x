import bigint
import bytes
import crypto
import network
import pkix
import testing
import tls
import x509

record AuthFixture {
    ca_pool: X509CertPool,
    server_certs: [TlsCertificate],
    client_certs: [TlsCertificate],
    client_leaf_raw: Bytes,
}

record AuthRoundtrip {
    client_ok: boolean,
    client_error: string,
    client_local_cert: boolean,
    client_verified: boolean,
    exchange_ok: boolean,
    server_status: integer,
}

function auth_name(cn: string) -> PkixName {
    let mutable name = pkix.name_new()
    name.common_name = cn
    name.organization = "X Test Org"
    name.country = "US"
    return name
}

function auth_ed_private(seed: Bytes) -> X509PrivateKey {
    return X509PrivateKey(kind: "Ed25519", rsa_key: x509.dummy_rsa_private(), ec_key: x509.dummy_ec_private(), ed25519_seed: seed)
}

function auth_random_seed() -> Bytes {
    let seed_res = crypto.random_bytes(32)
    let mutable seed = bytes.new()
    when seed_res is {
        Result.ok(value: s) => { seed = s }
        Result.error(problem: e) => { testing.fail("random seed: " + e.message) }
    }
    return seed
}

function auth_create_cert(template: X509Certificate, parent: X509Certificate, pub: X509PublicKey, priv: X509PrivateKey) -> Bytes {
    let created = x509.create_certificate(template, parent, pub, priv)
    let mutable der = bytes.new()
    when created is {
        Result.ok(value: d) => { der = d }
        Result.error(problem: e) => { testing.fail("create cert: " + e.message) }
    }
    return der
}

function auth_make_fixture() -> AuthFixture {
    let ca_priv = auth_ed_private(auth_random_seed())
    let mutable ca_pub = x509.dummy_public_key()
    when x509.public_key_from_private(ca_priv) is {
        Result.ok(value: p) => { ca_pub = p }
        Result.error(problem: e) => { testing.fail("ca pub: " + e.message) }
    }
    let mutable ca_template = x509.dummy_certificate()
    ca_template.serial_number = bigint_from_integer(11)
    ca_template.subject = auth_name("X Auth Test CA")
    ca_template.issuer = auth_name("X Auth Test CA")
    ca_template.not_before = "2025-01-01T00:00:00Z"
    ca_template.not_after = "2035-01-01T00:00:00Z"
    ca_template.is_ca = true
    ca_template.basic_constraints_valid = true
    ca_template.key_usage = 32 | 64
    ca_template.subject_key_id = bytes.from_string("auth-ca-key-id")
    let ca_der = auth_create_cert(ca_template, ca_template, ca_pub, ca_priv)
    let mutable ca_cert = x509.dummy_certificate()
    when x509.parse_certificate(ca_der) is {
        Result.ok(value: c) => { ca_cert = c }
        Result.error(problem: e) => { testing.fail("ca parse: " + e.message) }
    }

    let server_priv = auth_ed_private(auth_random_seed())
    let mutable server_pub = x509.dummy_public_key()
    when x509.public_key_from_private(server_priv) is {
        Result.ok(value: p) => { server_pub = p }
        Result.error(problem: e) => { testing.fail("server pub: " + e.message) }
    }
    let mutable server_template = x509.dummy_certificate()
    server_template.serial_number = bigint_from_integer(12)
    server_template.subject = auth_name("localhost")
    server_template.not_before = "2025-01-01T00:00:00Z"
    server_template.not_after = "2035-01-01T00:00:00Z"
    server_template.key_usage = 1
    let mutable server_eku: [integer] = []
    server_eku.push(1)
    server_template.ext_key_usage = server_eku
    let mutable server_dns: [string] = []
    server_dns.push("localhost")
    server_template.dns_names = server_dns
    server_template.signature_algorithm = "Ed25519"
    let server_der = auth_create_cert(server_template, ca_cert, server_pub, ca_priv)
    let mutable server_leaf = x509.dummy_certificate()
    when x509.parse_certificate(server_der) is {
        Result.ok(value: c) => { server_leaf = c }
        Result.error(problem: e) => { testing.fail("server leaf parse: " + e.message) }
    }
    let mutable server_ders: [Bytes] = []
    server_ders.push(server_der)
    server_ders.push(ca_der)
    let mutable server_chain: [X509Certificate] = []
    server_chain.push(server_leaf)
    server_chain.push(ca_cert)
    let mutable no_scts: [[Bytes]] = []
    let server_cert = TlsCertificate(
        certificate_der: server_ders,
        leaf: server_leaf,
        chain: server_chain,
        private_key: server_priv,
        ocsp_staple: bytes.new(),
        signed_certificate_timestamps: no_scts,
        supported_signature_algorithms: tls.cert_leaf_signature_schemes(server_leaf))
    let mutable server_certs: [TlsCertificate] = []
    server_certs.push(server_cert)

    let client_priv = auth_ed_private(auth_random_seed())
    let mutable client_pub = x509.dummy_public_key()
    when x509.public_key_from_private(client_priv) is {
        Result.ok(value: p) => { client_pub = p }
        Result.error(problem: e) => { testing.fail("client pub: " + e.message) }
    }
    let mutable client_template = x509.dummy_certificate()
    client_template.serial_number = bigint_from_integer(13)
    client_template.subject = auth_name("x-tls-client")
    client_template.not_before = "2025-01-01T00:00:00Z"
    client_template.not_after = "2035-01-01T00:00:00Z"
    client_template.key_usage = 1
    let mutable client_eku: [integer] = []
    client_eku.push(2)
    client_template.ext_key_usage = client_eku
    client_template.signature_algorithm = "Ed25519"
    let client_der = auth_create_cert(client_template, ca_cert, client_pub, ca_priv)
    let mutable client_leaf = x509.dummy_certificate()
    when x509.parse_certificate(client_der) is {
        Result.ok(value: c) => { client_leaf = c }
        Result.error(problem: e) => { testing.fail("client leaf parse: " + e.message) }
    }
    let mutable client_ders: [Bytes] = []
    client_ders.push(client_der)
    client_ders.push(ca_der)
    let mutable client_chain: [X509Certificate] = []
    client_chain.push(client_leaf)
    client_chain.push(ca_cert)
    let client_cert = TlsCertificate(
        certificate_der: client_ders,
        leaf: client_leaf,
        chain: client_chain,
        private_key: client_priv,
        ocsp_staple: bytes.new(),
        signed_certificate_timestamps: no_scts,
        supported_signature_algorithms: tls.cert_leaf_signature_schemes(client_leaf))
    let mutable client_certs: [TlsCertificate] = []
    client_certs.push(client_cert)

    let ca_pool = x509.new_cert_pool()
    x509.cert_pool_add_cert(ca_pool, ca_cert)
    return AuthFixture(ca_pool: ca_pool, server_certs: server_certs, client_certs: client_certs, client_leaf_raw: client_leaf.raw)
}

function auth_time() -> integer {
    return 1767225600
}

function run_auth_roundtrip(server_cfg: TlsConfig, client_cfg: TlsConfig) -> AuthRoundtrip {
    let loopback = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    let addr_res = network.socket_address(loopback, 0)
    let mutable addr = SocketAddress(ip: loopback, port: 0)
    when addr_res is {
        Result.ok(value: a) => { addr = a }
        Result.error(problem: e) => { testing.fail("socket addr: " + e.message) }
    }
    let listener_res = network.tcp_listen(addr, 4)
    let mutable listener = TcpListener(handle: 0, address: addr)
    when listener_res is {
        Result.ok(value: l) => { listener = l }
        Result.error(problem: e) => { testing.fail("listen: " + e.message) }
    }
    let local = network.listener_address(listener)
    let server_handle = _runtime_thread_spawn(function() -> integer {
        let accepted = network.tcp_accept(listener)
        when accepted is {
            Result.error(problem: _) => { return -1 }
            Result.ok(value: connection) => {
                let s = connection.stream
                let _ = network.stream_set_timeout(s, 5000)
                let srv = tls.server(s, server_cfg)
                when srv is {
                    Result.error(problem: _) => {
                        let _ = network.stream_close(s)
                        return -2
                    }
                    Result.ok(value: conn_value) => {
                        let mutable conn = conn_value
                        let mutable status = 1
                        if conn.state.peer_certificates.length() == 2 then { status += 2 }
                        if conn.state.verified_chains then { status += 4 }
                        when conn.state.local_certificate is {
                            Option.some(value: _) => { status += 16 }
                            Option.none => { }
                        }
                        let got = tls.conn_read(conn, 4)
                        when got is {
                            Result.error(problem: _) => { }
                            Result.ok(value: data) => {
                                let sent = tls.conn_write(conn, data)
                                when sent is {
                                    Result.ok(value: _) => { status += 8 }
                                    Result.error(problem: _) => { }
                                }
                            }
                        }
                        tls.conn_close(conn)
                        return status
                    }
                }
            }
        }
        return 0
    })
    let connected = network.tcp_connect(local)
    let mutable stream = TcpStream(handle: 0)
    when connected is {
        Result.ok(value: s) => { stream = s }
        Result.error(problem: e) => { testing.fail("connect: " + e.message) }
    }
    let _ = network.stream_set_timeout(stream, 5000)
    let client_res = tls.client(stream, client_cfg)
    let mutable client_ok = false
    let mutable client_error = ""
    let mutable client_local = false
    let mutable client_verified = false
    let mutable exchange_ok = false
    when client_res is {
        Result.ok(value: conn_value) => {
            let mutable conn = conn_value
            client_ok = true
            client_verified = conn.state.verified_chains
            when conn.state.local_certificate is {
                Option.some(value: _) => { client_local = true }
                Option.none => { }
            }
            let ping = bytes.from_string("ping")
            let sent = tls.conn_write(conn, ping)
            let mutable wrote = false
            when sent is {
                Result.ok(value: _) => { wrote = true }
                Result.error(problem: e) => { client_error = e.message }
            }
            if wrote then {
                let got = tls.conn_read(conn, 4)
                when got is {
                    Result.ok(value: data) => {
                        if bytes.equal(data, ping) then { exchange_ok = true }
                    }
                    Result.error(problem: e) => { client_error = e.message }
                }
            }
            tls.conn_close(conn)
        }
        Result.error(problem: e) => {
            client_error = e.message
            let _ = network.stream_close(stream)
        }
    }
    let (join_status, server_status) = _runtime_thread_join(server_handle)
    let _ = network.listener_close(listener)
    return AuthRoundtrip(
        client_ok: client_ok,
        client_error: client_error,
        client_local_cert: client_local,
        client_verified: client_verified,
        exchange_ok: exchange_ok,
        server_status: server_status)
}

function auth_contains_int(items: [integer], wanted: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == wanted then { return true }
        i = i + 1
    }
    return false
}

function main() {
    let fixture = auth_make_fixture()

    // Require + verify client certificate.
    let mutable server_cfg = tls.server_config(fixture.server_certs)
    server_cfg.client_auth = tls.REQUIRE_AND_VERIFY_CLIENT_CERT
    server_cfg.client_cas = fixture.ca_pool
    server_cfg.time = Option.some(value: auth_time)
    let mutable client_cfg = tls.default_config("localhost")
    client_cfg.ca_certs = fixture.ca_pool
    client_cfg.certificates = fixture.client_certs
    client_cfg.time = Option.some(value: auth_time)
    let required = run_auth_roundtrip(server_cfg, client_cfg)
    testing.is_true(required.client_ok, "mutual TLS client handshake ok: " + required.client_error)
    testing.is_true(required.client_local_cert, "client state local_certificate set")
    testing.is_true(required.client_verified, "client verified server")
    testing.is_true(required.exchange_ok, "mutual TLS app data roundtrip")
    testing.equal(required.server_status, 1 + 2 + 4 + 8 + 16, "server verified client cert, local cert, app data")

    // VerifyClientCertIfGiven accepts a client with no certificate.
    let mutable optional_cfg = tls.server_config(fixture.server_certs)
    optional_cfg.client_auth = tls.VERIFY_CLIENT_CERT_IF_GIVEN
    optional_cfg.client_cas = fixture.ca_pool
    optional_cfg.time = Option.some(value: auth_time)
    let mutable no_cert_client = tls.default_config("localhost")
    no_cert_client.ca_certs = fixture.ca_pool
    no_cert_client.time = Option.some(value: auth_time)
    let optional_none = run_auth_roundtrip(optional_cfg, no_cert_client)
    testing.is_true(optional_none.client_ok, "optional client auth without cert ok: " + optional_none.client_error)
    testing.is_false(optional_none.client_local_cert, "client without cert has no local_certificate")
    testing.is_true(optional_none.exchange_ok, "optional client auth without cert app data")
    testing.equal(optional_none.server_status, 1 + 8 + 16, "server accepted empty client certificate")

    // VerifyClientCertIfGiven verifies a provided certificate.
    let optional_some = run_auth_roundtrip(optional_cfg, client_cfg)
    testing.is_true(optional_some.client_ok, "optional client auth with cert ok: " + optional_some.client_error)
    testing.is_true(optional_some.client_local_cert, "optional client sent cert")
    testing.is_true(optional_some.exchange_ok, "optional client auth with cert app data")
    testing.equal(optional_some.server_status, 1 + 2 + 4 + 8 + 16, "optional client cert verified")

    // RequireAnyClientCert accepts a certificate without chain verification.
    let mutable any_cfg = tls.server_config(fixture.server_certs)
    any_cfg.client_auth = tls.REQUIRE_ANY_CLIENT_CERT
    any_cfg.client_cas = x509.new_cert_pool()
    any_cfg.time = Option.some(value: auth_time)
    let any_cert = run_auth_roundtrip(any_cfg, client_cfg)
    testing.is_true(any_cert.client_ok, "REQUIRE_ANY client auth ok: " + any_cert.client_error)
    testing.is_true(any_cert.exchange_ok, "REQUIRE_ANY app data")
    testing.equal(any_cert.server_status, 1 + 2 + 8 + 16, "REQUIRE_ANY accepted unverified client cert")

    // RequireAndVerifyClientCert rejects a missing certificate.
    let missing = run_auth_roundtrip(server_cfg, no_cert_client)
    testing.equal(missing.server_status, -2, "server rejected missing required client certificate")

    // RequireAndVerifyClientCert rejects an untrusted client certificate.
    let mutable untrusted_cfg = tls.server_config(fixture.server_certs)
    untrusted_cfg.client_auth = tls.REQUIRE_AND_VERIFY_CLIENT_CERT
    untrusted_cfg.client_cas = x509.new_cert_pool()
    untrusted_cfg.time = Option.some(value: auth_time)
    let untrusted = run_auth_roundtrip(untrusted_cfg, client_cfg)
    testing.equal(untrusted.server_status, -2, "server rejected untrusted client certificate")

    // get_client_certificate callback selects the certificate.
    let selected_cert = fixture.client_certs[0]
    let client_cert_cb = function(info: TlsCertificateRequestInfo) -> Result<TlsCertificate, Error> {
        if not auth_contains_int(info.signature_schemes, 0x0807) then {
            return Result.error(problem: tls.error("missing ed25519 signature scheme"))
        }
        if info.acceptable_cas.length() == 0 then {
            return Result.error(problem: tls.error("missing acceptable CA"))
        }
        return Result.ok(value: selected_cert)
    }
    let mutable callback_client = tls.default_config("localhost")
    callback_client.ca_certs = fixture.ca_pool
    callback_client.get_client_certificate = Option.some(value: client_cert_cb)
    callback_client.time = Option.some(value: auth_time)
    let callback = run_auth_roundtrip(server_cfg, callback_client)
    testing.is_true(callback.client_ok, "get_client_certificate handshake ok: " + callback.client_error)
    testing.is_true(callback.client_local_cert, "get_client_certificate set local_certificate")
    testing.is_true(callback.exchange_ok, "get_client_certificate app data")
    testing.equal(callback.server_status, 1 + 2 + 4 + 8 + 16, "get_client_certificate server verified client")

    print("own tls client auth ok")
}
