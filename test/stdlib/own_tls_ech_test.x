import bigint
import bytes
import crypto
import network
import pkix
import testing
import tls
import tls_ech
import x25519
import x509

record EchFixture {
    ca_cert: X509Certificate,
    ca_pool: X509CertPool,
    server_certs: [TlsCertificate],
    client_certs: [TlsCertificate],
}

record RoundtripResult {
    client_ok: boolean,
    client_error: string,
    client_ech: boolean,
    client_server_name: string,
    client_peer_count: integer,
    client_verified: boolean,
    client_local_cert: boolean,
    server_status: integer,
    exchange_ok: boolean,
}

function name_with_cn(cn: string) -> PkixName {
    let mutable name = pkix.name_new()
    name.common_name = cn
    name.organization = "X Test Org"
    name.country = "US"
    return name
}

function make_ed_private(seed: Bytes) -> X509PrivateKey {
    return X509PrivateKey(kind: "Ed25519", rsa_key: x509.dummy_rsa_private(), ec_key: x509.dummy_ec_private(), ed25519_seed: seed)
}

function random_seed() -> Bytes {
    let seed_res = crypto.random_bytes(32)
    let mutable seed = bytes.new()
    when seed_res is {
        Result.ok(value: s) => { seed = s }
        Result.error(problem: e) => { testing.fail("random seed: " + e.message) }
    }
    return seed
}

function create_cert(template: X509Certificate, parent: X509Certificate, pub: X509PublicKey, priv: X509PrivateKey) -> Bytes {
    let created = x509.create_certificate(template, parent, pub, priv)
    let mutable der = bytes.new()
    when created is {
        Result.ok(value: d) => { der = d }
        Result.error(problem: e) => { testing.fail("create cert: " + e.message) }
    }
    return der
}

function make_fixture() -> EchFixture {
    let ca_priv = make_ed_private(random_seed())
    let mutable ca_pub = x509.dummy_public_key()
    when x509.public_key_from_private(ca_priv) is {
        Result.ok(value: p) => { ca_pub = p }
        Result.error(problem: e) => { testing.fail("ca pub: " + e.message) }
    }
    let mutable ca_template = x509.dummy_certificate()
    ca_template.serial_number = bigint_from_integer(1)
    ca_template.subject = name_with_cn("X TLS Test CA")
    ca_template.issuer = name_with_cn("X TLS Test CA")
    ca_template.not_before = "2025-01-01T00:00:00Z"
    ca_template.not_after = "2035-01-01T00:00:00Z"
    ca_template.is_ca = true
    ca_template.basic_constraints_valid = true
    ca_template.key_usage = 32 | 64
    ca_template.subject_key_id = bytes.from_string("ech-ca-key-id")
    let ca_der = create_cert(ca_template, ca_template, ca_pub, ca_priv)
    let mutable ca_cert = x509.dummy_certificate()
    when x509.parse_certificate(ca_der) is {
        Result.ok(value: c) => { ca_cert = c }
        Result.error(problem: e) => { testing.fail("ca parse: " + e.message) }
    }

    // Server leaf certificate with two DNS names (public and hidden).
    let server_priv = make_ed_private(random_seed())
    let mutable server_pub = x509.dummy_public_key()
    when x509.public_key_from_private(server_priv) is {
        Result.ok(value: p) => { server_pub = p }
        Result.error(problem: e) => { testing.fail("server pub: " + e.message) }
    }
    let mutable server_template = x509.dummy_certificate()
    server_template.serial_number = bigint_from_integer(2)
    server_template.subject = name_with_cn("localhost")
    server_template.not_before = "2025-01-01T00:00:00Z"
    server_template.not_after = "2035-01-01T00:00:00Z"
    server_template.key_usage = 1
    let mutable server_eku: [integer] = []
    server_eku.push(1)
    server_template.ext_key_usage = server_eku
    let mutable server_dns: [string] = []
    server_dns.push("localhost")
    server_dns.push("hidden.example")
    server_dns.push("public.example")
    server_template.dns_names = server_dns
    server_template.signature_algorithm = "Ed25519"
    let server_der = create_cert(server_template, ca_cert, server_pub, ca_priv)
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
    let mutable server_scts: [[Bytes]] = []
    let server_cert = TlsCertificate(
        certificate_der: server_ders,
        leaf: server_leaf,
        chain: server_chain,
        private_key: server_priv,
        ocsp_staple: bytes.new(),
        signed_certificate_timestamps: server_scts,
        supported_signature_algorithms: tls.cert_leaf_signature_schemes(server_leaf))
    let mutable server_certs: [TlsCertificate] = []
    server_certs.push(server_cert)

    // Client leaf certificate with clientAuth EKU.
    let client_priv = make_ed_private(random_seed())
    let mutable client_pub = x509.dummy_public_key()
    when x509.public_key_from_private(client_priv) is {
        Result.ok(value: p) => { client_pub = p }
        Result.error(problem: e) => { testing.fail("client pub: " + e.message) }
    }
    let mutable client_template = x509.dummy_certificate()
    client_template.serial_number = bigint_from_integer(3)
    client_template.subject = name_with_cn("x-tls-client")
    client_template.not_before = "2025-01-01T00:00:00Z"
    client_template.not_after = "2035-01-01T00:00:00Z"
    client_template.key_usage = 1
    let mutable client_eku: [integer] = []
    client_eku.push(2)
    client_template.ext_key_usage = client_eku
    client_template.signature_algorithm = "Ed25519"
    let client_der = create_cert(client_template, ca_cert, client_pub, ca_priv)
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
    let mutable client_scts: [[Bytes]] = []
    let client_cert = TlsCertificate(
        certificate_der: client_ders,
        leaf: client_leaf,
        chain: client_chain,
        private_key: client_priv,
        ocsp_staple: bytes.new(),
        signed_certificate_timestamps: client_scts,
        supported_signature_algorithms: tls.cert_leaf_signature_schemes(client_leaf))
    let mutable client_certs: [TlsCertificate] = []
    client_certs.push(client_cert)

    let ca_pool = x509.new_cert_pool()
    x509.cert_pool_add_cert(ca_pool, ca_cert)
    return EchFixture(ca_cert: ca_cert, ca_pool: ca_pool, server_certs: server_certs, client_certs: client_certs)
}

function test_time() -> integer {
    return 1767225600
}

function append_u16(out: Bytes, value: integer) {
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function append_vec16(out: Bytes, data: Bytes) {
    append_u16(out, bytes.length(data))
    bytes.append_bytes(out, data)
}

function make_ech_config(public_key: Bytes, max_name: integer, public_name: string) -> Bytes {
    let content = bytes.new()
    bytes.append(content, 7)
    append_u16(content, 0x0020)
    append_vec16(content, public_key)
    let suites = bytes.new()
    append_u16(suites, 1)
    append_u16(suites, 1)
    append_vec16(content, suites)
    bytes.append(content, max_name & 255)
    let name_bytes = bytes.from_string(public_name)
    bytes.append(content, bytes.length(name_bytes) & 255)
    bytes.append_bytes(content, name_bytes)
    append_vec16(content, bytes.new())
    let out = bytes.new()
    append_u16(out, 0xfe0d)
    append_u16(out, bytes.length(content))
    bytes.append_bytes(out, content)
    return out
}

function make_ech_list(config: Bytes) -> Bytes {
    let out = bytes.new()
    append_vec16(out, config)
    return out
}

function make_ech_key(scalar: Bytes, config: Bytes, send_as_retry: boolean) -> TlsEncryptedClientHelloKey {
    return TlsEncryptedClientHelloKey(config: config, private_key: scalar, send_as_retry: send_as_retry)
}

function ech_reject_cb_error(state: TlsConnectionState) -> Result<unit, Error> {
    return Result.error(problem: tls.error("rejection callback invoked"))
}

function run_roundtrip(server_cfg: TlsConfig, client_cfg: TlsConfig) -> RoundtripResult {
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
                    Result.error(problem: _) => { return -2 }
                    Result.ok(value: conn_value) => {
                        let mutable conn = conn_value
                        let mutable status = 1
                        if conn.state.ech_accepted then { status += 2 }
                        if conn.state.server_name == "hidden.example" then { status += 4 }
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
    let mutable client_ech = false
    let mutable client_sni = ""
    let mutable client_peers = 0
    let mutable client_verified = false
    let mutable client_local = false
    let mutable exchange_ok = false
    when client_res is {
        Result.ok(value: conn_value) => {
            let mutable conn = conn_value
            client_ok = true
            client_ech = conn.state.ech_accepted
            client_sni = conn.state.server_name
            client_peers = conn.state.peer_certificates.length()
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
        Result.error(problem: e) => { client_error = e.message }
    }
    let (join_status, server_status) = _runtime_thread_join(server_handle)
    let _ = network.listener_close(listener)
    return RoundtripResult(
        client_ok: client_ok,
        client_error: client_error,
        client_ech: client_ech,
        client_server_name: client_sni,
        client_peer_count: client_peers,
        client_verified: client_verified,
        client_local_cert: client_local,
        server_status: server_status,
        exchange_ok: exchange_ok)
}

function main() {
    // ---------------------------------------------- ECH core unit checks
    let inner_random = bytes.from_string("0123456789abcdef0123456789abcdef")
    let public_res = x25519.scalarmult_base(inner_random)
    let mutable public_key = bytes.new()
    when public_res is {
        Result.ok(value: p) => { public_key = p }
        Result.error(problem: e) => { testing.fail("x25519 base: " + e.message) }
    }
    let ech_config = make_ech_config(public_key, 64, "public.example")
    let ech_list = make_ech_list(ech_config)
    let parsed = tls_ech.parse_config_list_valid(ech_list)
    when parsed is {
        Result.ok(value: configs) => {
            testing.equal(configs.length(), 1, "ECH config list count")
            testing.equal(configs[0].public_name, "public.example", "ECH public name")
            when tls_ech.select_config(configs) is {
                Option.some(value: selection) => {
                    testing.equal(selection.config.config_id, 7, "ECH selection config id")
                    testing.equal(selection.kdf_id, 1, "ECH selection kdf")
                    testing.equal(selection.aead_id, 1, "ECH selection aead")
                }
                Option.none => { testing.fail("ECH selection failed") }
            }
        }
        Result.error(problem: e) => { testing.fail("ECH parse failed: " + e.message) }
    }
    // Padding to a multiple of 32 bytes.
    let sample_body = make_ech_config(public_key, 64, "public.example")
    let padded = tls_ech.pad_inner_hello(sample_body, 64, 9, true)
    testing.equal(bytes.length(padded) % 32, 0, "inner hello padded multiple of 32")
    testing.is_true(bytes.length(padded) >= bytes.length(sample_body) + 55, "inner hello min padding")
    // Extension encode/parse and AAD payload zeroing.
    let inner_ext = tls_ech.extension_inner()
    testing.equal(bytes.length(inner_ext), 1, "inner ECH ext length")
    testing.equal(_runtime_bytes_get(inner_ext, 0) & 255, 1, "inner ECH ext type")
    let outer_ext = tls_ech.extension_outer(7, 1, 1, public_key, tls_ech.zeros(24))
    when tls_ech.parse_extension(outer_ext) is {
        Result.ok(value: p) => {
            testing.equal(p.kind, 0, "outer ECH kind")
            testing.equal(p.kdf_id, 1, "outer ECH kdf")
            testing.equal(p.aead_id, 1, "outer ECH aead")
            testing.equal(p.config_id, 7, "outer ECH config id")
            testing.is_true(bytes.equal(p.enc, public_key), "outer ECH enc")
            testing.equal(bytes.length(p.payload), 24, "outer ECH payload length")
        }
        Result.error(problem: e) => { testing.fail("outer ECH parse: " + e.message) }
    }
    when tls_ech.parse_extension(inner_ext) is {
        Result.ok(value: p) => { testing.equal(p.kind, 1, "inner ECH parsed kind") }
        Result.error(problem: e) => { testing.fail("inner ECH parse: " + e.message) }
    }
    // accept_confirmation is deterministic, 8 bytes, and distinct for HRR.
    let transcript_hash = crypto.sha256(bytes.from_string("transcript"))
    let conf1 = tls_ech.accept_confirmation(inner_random, transcript_hash, false)
    let conf2 = tls_ech.accept_confirmation(inner_random, transcript_hash, false)
    let conf_hrr = tls_ech.accept_confirmation(inner_random, transcript_hash, true)
    when conf1 is {
        Result.ok(value: c1) => {
            testing.equal(bytes.length(c1), 8, "accept confirmation length")
            when conf2 is {
                Result.ok(value: c2) => { testing.is_true(bytes.equal(c1, c2), "accept confirmation deterministic") }
                Result.error(problem: e) => { testing.fail("confirmation 2: " + e.message) }
            }
            when conf_hrr is {
                Result.ok(value: ch) => { testing.is_false(bytes.equal(c1, ch), "HRR confirmation distinct") }
                Result.error(problem: e) => { testing.fail("confirmation hrr: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("confirmation: " + e.message) }
    }
    // retry_config_list keeps only send_as_retry keys.
    let key_retry = make_ech_key(inner_random, ech_config, true)
    let key_other = make_ech_key(inner_random, ech_config, false)
    let mutable keys: [TlsEncryptedClientHelloKey] = []
    keys.push(key_other)
    keys.push(key_retry)
    let retry_list = tls_ech.retry_config_list(keys)
    when retry_list is {
        Result.ok(value: rl) => {
            testing.equal(bytes.length(rl), 2 + bytes.length(ech_config), "retry config list length")
            when tls_ech.parse_config_list_valid(rl) is {
                Result.ok(value: cfgs) => { testing.equal(cfgs.length(), 1, "retry list config count") }
                Result.error(problem: e) => { testing.fail("retry list parse: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("retry list: " + e.message) }
    }

    // ---------------------------------------------- End-to-end ECH accepted
    let fixture = make_fixture()
    let mutable server_cfg = tls.server_config(fixture.server_certs)
    let mutable keys_ok: [TlsEncryptedClientHelloKey] = []
    keys_ok.push(make_ech_key(inner_random, ech_config, true))
    server_cfg.encrypted_client_hello_keys = keys_ok
    server_cfg.time = Option.some(value: test_time)
    let mutable accepted_client = tls.default_config("hidden.example")
    accepted_client.ca_certs = fixture.ca_pool
    accepted_client.encrypted_client_hello_config_list = ech_list
    accepted_client.time = Option.some(value: test_time)
    let accepted = run_roundtrip(server_cfg, accepted_client)
    testing.is_true(accepted.client_ok, "ECH accepted client handshake ok: " + accepted.client_error)
    testing.is_true(accepted.client_ech, "client state ech_accepted")
    testing.equal(accepted.client_server_name, "hidden.example", "client state hidden server name")
    testing.equal(accepted.client_peer_count, 2, "client peer certificate count")
    testing.is_true(accepted.client_verified, "client verified chain")
    testing.is_true(accepted.exchange_ok, "ECH accepted app data roundtrip")
    testing.equal(accepted.server_status, 1 + 2 + 4 + 8, "server accepted ECH with hidden SNI and app data")

    // ---------------------------------------------- End-to-end ECH rejected: wrong key
    let wrong_scalar = bytes.from_string("fedcba9876543210fedcba9876543210")
    let mutable wrong_public = bytes.new()
    when x25519.scalarmult_base(wrong_scalar) is {
        Result.ok(value: p) => { wrong_public = p }
        Result.error(problem: e) => { testing.fail("wrong x25519 base: " + e.message) }
    }
    let wrong_config = make_ech_config(wrong_public, 64, "public.example")
    let mutable keys_wrong: [TlsEncryptedClientHelloKey] = []
    keys_wrong.push(make_ech_key(wrong_scalar, wrong_config, true))
    let mutable reject_server_cfg = tls.server_config(fixture.server_certs)
    reject_server_cfg.encrypted_client_hello_keys = keys_wrong
    reject_server_cfg.time = Option.some(value: test_time)
    let mutable reject_client = tls.default_config("hidden.example")
    reject_client.ca_certs = fixture.ca_pool
    reject_client.encrypted_client_hello_config_list = ech_list
    reject_client.time = Option.some(value: test_time)
    let rejected = run_roundtrip(reject_server_cfg, reject_client)
    testing.is_false(rejected.client_ok, "ECH rejected client fails")
    testing.equal(rejected.client_error, "tls: server rejected ECH", "ECH rejected client error")
    let _ = rejected

    // ---------------------------------------------- ECH rejection callback invoked
    let mutable callback_client = tls.default_config("hidden.example")
    callback_client.ca_certs = fixture.ca_pool
    callback_client.encrypted_client_hello_config_list = ech_list
    callback_client.time = Option.some(value: test_time)
    callback_client.encrypted_client_hello_rejection_verify = Option.some(value: ech_reject_cb_error)
    let callback_rejected = run_roundtrip(reject_server_cfg, callback_client)
    testing.is_false(callback_rejected.client_ok, "ECH rejection callback fails handshake")
    testing.equal(callback_rejected.client_error, "rejection callback invoked", "ECH rejection callback used")

    // ---------------------------------------------- End-to-end ECH rejected: no server keys
    let mutable plain_server_cfg = tls.server_config(fixture.server_certs)
    plain_server_cfg.time = Option.some(value: test_time)
    let mutable no_keys_client = tls.default_config("hidden.example")
    no_keys_client.ca_certs = fixture.ca_pool
    no_keys_client.encrypted_client_hello_config_list = ech_list
    no_keys_client.time = Option.some(value: test_time)
    let no_keys = run_roundtrip(plain_server_cfg, no_keys_client)
    testing.is_false(no_keys.client_ok, "ECH rejected without server keys")
    testing.equal(no_keys.client_error, "tls: server rejected ECH", "ECH rejection without server keys error")

    // ---------------------------------------------- Non-ECH handshake still works
    let mutable plain_client = tls.default_config("localhost")
    plain_client.ca_certs = fixture.ca_pool
    plain_client.time = Option.some(value: test_time)
    let plain = run_roundtrip(plain_server_cfg, plain_client)
    testing.is_true(plain.client_ok, "plain handshake ok: " + plain.client_error)
    testing.is_false(plain.client_ech, "plain client ech_accepted false")
    testing.is_true(plain.exchange_ok, "plain app data roundtrip")
    testing.is_true(plain.server_status >= 1 + 8, "plain server handshake ok")

    print("own tls ech ok")
}
