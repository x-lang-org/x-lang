import bigint
import bytes
import crypto
import hex
import pkix
import strings
import testing
import tls
import tls_ech
import tls_session
import x509

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return bytes.new()
}

function append_u16(out: Bytes, value: integer) {
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function append_u24(out: Bytes, value: integer) {
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function make_name(cn: string) -> PkixName {
    let mutable name = pkix.name_new()
    name.common_name = cn
    name.organization = "X Test Org"
    name.country = "US"
    return name
}

function base_template(cn: string, serial: integer, not_before: string, not_after: string) -> X509Certificate {
    let mutable tpl = x509.dummy_certificate()
    tpl.serial_number = bigint_from_integer(serial)
    tpl.subject = make_name(cn)
    tpl.issuer = make_name(cn)
    tpl.not_before = not_before
    tpl.not_after = not_after
    return tpl
}

function ca_template(cn: string, serial: integer, not_before: string, not_after: string) -> X509Certificate {
    let mutable tpl = base_template(cn, serial, not_before, not_after)
    tpl.is_ca = true
    tpl.basic_constraints_valid = true
    tpl.key_usage = 32 | 64
    return tpl
}

function leaf_template(cn: string, serial: integer, dns_name: string, not_before: string, not_after: string) -> X509Certificate {
    let mutable tpl = base_template(cn, serial, not_before, not_after)
    let mutable names: [string] = []
    if dns_name.length() > 0 then {
        names.push(dns_name)
        tpl.dns_names = names
    }
    return tpl
}

function create_cert_or_fail(template: X509Certificate, parent: X509Certificate, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> Bytes {
    when x509.create_certificate(template, parent, pub, priv) is {
        Result.ok(value: der) => { return der }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return bytes.new()
}

function parse_cert_or_fail(der: Bytes, label: string) -> X509Certificate {
    when x509.parse_certificate(der) is {
        Result.ok(value: cert) => { return cert }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return x509.dummy_certificate()
}

function root_cert_from(template: X509Certificate, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> X509Certificate {
    let der = create_cert_or_fail(template, template, pub, priv, label)
    return parse_cert_or_fail(der, label)
}

function leaf_cert_from(template: X509Certificate, parent: X509Certificate, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> X509Certificate {
    let der = create_cert_or_fail(template, parent, pub, priv, label)
    return parse_cert_or_fail(der, label)
}

function pool_with(cert: X509Certificate) -> X509CertPool {
    let mutable pool = x509.new_cert_pool()
    x509.cert_pool_add_cert(pool, cert)
    return pool
}

function expect_verify_ok(leaf: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, dns_name: string, now: string, label: string) {
    when x509.verify_chain(leaf, roots, intermediates, dns_name, now) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function expect_verify_error(leaf: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, dns_name: string, now: string, label: string) {
    when x509.verify_chain(leaf, roots, intermediates, dns_name, now) is {
        Result.ok(value: _) => { testing.fail(label + ": invalid chain accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, label + ": error message") }
    }
}

function name_constraint_ext(section_tag: integer, general_name: Bytes) -> PkixExtension {
    let subtree = x509.der_sequence(general_name)
    let section = x509.der_encode(section_tag, subtree)
    return PkixExtension(id: "2.5.29.30", critical: true, value: x509.der_sequence(section))
}

function make_ech_content() -> Bytes {
    let content = bytes.new()
    bytes.append(content, 7)
    append_u16(content, 0x0020)
    append_u16(content, 32)
    let mutable i = 0
    while i < 32 {
        bytes.append(content, i)
        i += 1
    }
    append_u16(content, 4)
    append_u16(content, 1)
    append_u16(content, 1)
    bytes.append(content, 64)
    let public_name = bytes.from_string("example.com")
    bytes.append(content, bytes.length(public_name))
    bytes.append_bytes(content, public_name)
    append_u16(content, 0)
    return content
}

function make_ech_single(content: Bytes) -> Bytes {
    let out = bytes.new()
    append_u16(out, 0xfe0d)
    append_u16(out, bytes.length(content))
    bytes.append_bytes(out, content)
    return out
}

function main() {
    // ------------------------------------------------ DER length >= 2^24
    testing.equal(hex.encode(x509.der_length_bytes(127)), "7f", "der length short")
    testing.equal(hex.encode(x509.der_length_bytes(128)), "8180", "der length one byte")
    testing.equal(hex.encode(x509.der_length_bytes(65536)), "83010000", "der length three bytes")
    testing.equal(hex.encode(x509.der_length_bytes(16777216)), "8401000000", "der length four bytes")
    testing.equal(hex.encode(x509.der_length_bytes(4294967296)), "850100000000", "der length five bytes")

    // ------------------------------------------------ OID first subidentifier base-128
    when x509.oid_new("2.999") is {
        Result.ok(value: oid) => {
            when x509.oid_marshal_binary(oid) is {
                Result.ok(value: raw) => { testing.equal(hex.encode(raw), "8837", "oid 2.999 encoding") }
                Result.error(problem: e) => { testing.fail("oid 2.999 marshal: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("oid 2.999 new: " + e.message) }
    }
    when x509.oid_unmarshal_binary(from_hex("8837")) is {
        Result.ok(value: oid) => { testing.equal(x509.oid_string(oid), "2.999", "oid 2.999 decoding") }
        Result.error(problem: e) => { testing.fail("oid 2.999 unmarshal: " + e.message) }
    }
    when x509.oid_new("2.16384") is {
        Result.ok(value: oid) => {
            when x509.oid_marshal_binary(oid) is {
                Result.ok(value: raw) => { testing.equal(hex.encode(raw), "818050", "oid 2.16384 encoding") }
                Result.error(problem: e) => { testing.fail("oid 2.16384 marshal: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("oid 2.16384 new: " + e.message) }
    }
    when x509.oid_unmarshal_binary(from_hex("818050")) is {
        Result.ok(value: oid) => { testing.equal(x509.oid_string(oid), "2.16384", "oid 2.16384 decoding") }
        Result.error(problem: e) => { testing.fail("oid 2.16384 unmarshal: " + e.message) }
    }

    // ------------------------------------------------ unknown PSS hash OID rejects
    testing.equal(x509.sha_oid_name("1.2.3.4"), "", "unknown sha oid name")
    testing.equal(x509.sha_name_oid("SHA256"), "2.16.840.1.101.3.4.2.1", "known sha oid name")
    let unknown_hash_body = bytes.new()
    bytes.append_bytes(unknown_hash_body, x509.der_oid_encode("1.2.3.4"))
    bytes.append_bytes(unknown_hash_body, x509.der_null())
    let unknown_hash_alg = x509.der_sequence(unknown_hash_body)
    let unknown_params = x509.der_sequence(x509.der_encode(0xA0, unknown_hash_alg))
    let unknown_alg = PkixAlgorithmIdentifier(algorithm: "1.2.840.113549.1.1.10", parameters: unknown_params)
    testing.equal(x509.signature_algorithm_from_alg(unknown_alg), "", "unknown pss hash rejected")

    // ------------------------------------------------ RSAPSS name/OID mapping
    testing.equal(x509.sig_algorithm_oid("RSAPSS"), "1.2.840.113549.1.1.10", "RSAPSS OID mapping")
    testing.equal(x509.signature_algorithm_name("1.2.840.113549.1.1.10"), "RSAPSS", "RSAPSS parsed name")
    when x509.sig_algorithm_der("RSAPSS") is {
        Result.ok(value: der) => {
            testing.is_true(bytes.length(der) > 0, "RSAPSS algorithm encoding")
        }
        Result.error(problem: e) => { testing.fail("RSAPSS algorithm encoding: " + e.message) }
    }

    // ------------------------------------------------ ECH trailing bytes
    let ech_content = make_ech_content()
    let ech_single = make_ech_single(ech_content)
    when tls_ech.parse_single(ech_single) is {
        Result.ok(value: maybe) => {
            when maybe is {
                Option.some(value: config) => { testing.equal(config.config_id, 7, "ech valid config id") }
                Option.none => { testing.fail("ech valid config skipped") }
            }
        }
        Result.error(problem: e) => { testing.fail("ech valid config: " + e.message) }
    }
    let trailing_content = bytes.copy(ech_content)
    bytes.append(trailing_content, 0)
    let ech_inside_trailing = make_ech_single(trailing_content)
    when tls_ech.parse_single(ech_inside_trailing) is {
        Result.ok(value: _) => { testing.fail("ech trailing content accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "ech trailing content error") }
    }
    let ech_after_trailing = bytes.copy(ech_single)
    bytes.append(ech_after_trailing, 0)
    when tls_ech.parse_single(ech_after_trailing) is {
        Result.ok(value: _) => { testing.fail("ech trailing bytes accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "ech trailing bytes error") }
    }

    // ------------------------------------------------ session trailing bytes and ALPN length
    let secret = from_hex("00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff")
    let base_state = TlsSessionState(
        version: 772,
        is_client: false,
        cipher_suite: 4865,
        created_at: 1234,
        secret: secret,
        extra: [],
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
    let mutable encoded_state = bytes.new()
    when tls_session.session_state_bytes(base_state) is {
        Result.ok(value: data) => { encoded_state = data }
        Result.error(problem: e) => { testing.fail("session encode: " + e.message) }
    }
    when tls_session.parse_session_state(encoded_state) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("session parse: " + e.message) }
    }
    let trailing_state = bytes.copy(encoded_state)
    bytes.append(trailing_state, 0)
    when tls_session.parse_session_state(trailing_state) is {
        Result.ok(value: _) => { testing.fail("session trailing byte accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "session trailing error") }
    }
    let max_alpn_state = TlsSessionState(
        version: 772,
        is_client: false,
        cipher_suite: 4865,
        created_at: 1234,
        secret: secret,
        extra: [],
        ext_master_secret: false,
        early_data: true,
        peer_certificates_der: [],
        ocsp_response: bytes.new(),
        signed_certificate_timestamps: [],
        verified_chains_der: [],
        alpn_protocol: strings.repeat("a", 255),
        use_by: 0,
        age_add: 0,
        ticket: bytes.new(),
        curve_id: 0)
    let mutable max_alpn_bytes = bytes.new()
    when tls_session.session_state_bytes(max_alpn_state) is {
        Result.ok(value: data) => { max_alpn_bytes = data }
        Result.error(problem: e) => { testing.fail("alpn 255 encode: " + e.message) }
    }
    when tls_session.parse_session_state(max_alpn_bytes) is {
        Result.ok(value: parsed) => {
            testing.equal(parsed.alpn_protocol.length(), 255, "alpn 255 roundtrip")
        }
        Result.error(problem: e) => { testing.fail("alpn 255 parse: " + e.message) }
    }
    let too_long_alpn_state = TlsSessionState(
        version: 772,
        is_client: false,
        cipher_suite: 4865,
        created_at: 1234,
        secret: secret,
        extra: [],
        ext_master_secret: false,
        early_data: true,
        peer_certificates_der: [],
        ocsp_response: bytes.new(),
        signed_certificate_timestamps: [],
        verified_chains_der: [],
        alpn_protocol: strings.repeat("a", 256),
        use_by: 0,
        age_add: 0,
        ticket: bytes.new(),
        curve_id: 0)
    when tls_session.session_state_bytes(too_long_alpn_state) is {
        Result.ok(value: _) => { testing.fail("alpn 256 accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "alpn 256 error") }
    }

    // ------------------------------------------------ certificate message trailing bytes
    let seed_result = crypto.random_bytes(32)
    let mutable seed = bytes.new()
    when seed_result is {
        Result.ok(value: value) => { seed = value }
        Result.error(problem: e) => { testing.fail("seed: " + e.message) }
    }
    let priv = X509PrivateKey(kind: "Ed25519", rsa_key: x509.dummy_rsa_private(), ec_key: x509.dummy_ec_private(), ed25519_seed: seed)
    let mutable pub = x509.dummy_public_key()
    when x509.public_key_from_private(priv) is {
        Result.ok(value: value) => { pub = value }
        Result.error(problem: e) => { testing.fail("public key: " + e.message) }
    }

    let root_tpl = ca_template("Hardening Root", 1, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let root_der = create_cert_or_fail(root_tpl, root_tpl, pub, priv, "root")
    let root_cert = parse_cert_or_fail(root_der, "root")

    let cert_entries = bytes.new()
    append_u24(cert_entries, bytes.length(root_der))
    bytes.append_bytes(cert_entries, root_der)
    append_u16(cert_entries, 0)
    let cert_body = bytes.new()
    bytes.append(cert_body, 0)
    append_u24(cert_body, bytes.length(cert_entries))
    bytes.append_bytes(cert_body, cert_entries)
    when tls.parse_certificates(cert_body) is {
        Result.ok(value: message) => { testing.equal(message.certificates.length(), 1, "certificate list valid") }
        Result.error(problem: e) => { testing.fail("certificate list valid: " + e.message) }
    }
    let trailing_list_entries = bytes.copy(cert_entries)
    bytes.append(trailing_list_entries, 0)
    let trailing_list_body = bytes.new()
    bytes.append(trailing_list_body, 0)
    append_u24(trailing_list_body, bytes.length(trailing_list_entries))
    bytes.append_bytes(trailing_list_body, trailing_list_entries)
    when tls.parse_certificates(trailing_list_body) is {
        Result.ok(value: _) => { testing.fail("certificate list inner trailing accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "certificate list inner trailing error") }
    }
    let trailing_cert_body = bytes.copy(cert_body)
    bytes.append(trailing_cert_body, 0)
    when tls.parse_certificates(trailing_cert_body) is {
        Result.ok(value: _) => { testing.fail("certificate list outer trailing accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "certificate list outer trailing error") }
    }
    let trailing_cert_der = bytes.copy(root_der)
    bytes.append(trailing_cert_der, 0)
    when x509.parse_certificate(trailing_cert_der) is {
        Result.ok(value: _) => { testing.fail("x509 certificate trailing accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "x509 certificate trailing error") }
    }

    // ------------------------------------------------ valid base chain
    let now = "2028-01-01T00:00:00Z"
    let empty_intermediates = x509.new_cert_pool()
    let root_pool = pool_with(root_cert)
    let leaf_tpl = leaf_template("leaf.example.test", 100, "leaf.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    let leaf = leaf_cert_from(leaf_tpl, root_cert, pub, priv, "leaf")
    expect_verify_ok(leaf, root_pool, empty_intermediates, "leaf.example.test", now, "base chain")

    // ------------------------------------------------ BasicConstraints / is_ca
    let missing_bc_tpl = ca_template("Missing BC CA", 2, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let mutable bad_bc_tpl = missing_bc_tpl
    bad_bc_tpl.is_ca = false
    bad_bc_tpl.basic_constraints_valid = false
    bad_bc_tpl.key_usage = 32
    let bad_bc_cert = root_cert_from(bad_bc_tpl, pub, priv, "missing bc root")
    let bad_bc_leaf = leaf_cert_from(
        leaf_template("bc.example.test", 101, "bc.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        bad_bc_cert, pub, priv, "bc leaf")
    expect_verify_error(bad_bc_leaf, pool_with(bad_bc_cert), empty_intermediates, "bc.example.test", now, "missing basic constraints")

    let mutable not_ca_tpl = ca_template("Not CA Cert", 3, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    not_ca_tpl.is_ca = false
    let not_ca_cert = root_cert_from(not_ca_tpl, pub, priv, "not ca root")
    let not_ca_leaf = leaf_cert_from(
        leaf_template("notca.example.test", 102, "notca.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        not_ca_cert, pub, priv, "not ca leaf")
    expect_verify_error(not_ca_leaf, pool_with(not_ca_cert), empty_intermediates, "notca.example.test", now, "basic constraints is_ca false")

    // ------------------------------------------------ keyCertSign
    let mutable bad_ku_tpl = ca_template("No KeyCertSign CA", 4, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    bad_ku_tpl.key_usage = 1
    let bad_ku_cert = root_cert_from(bad_ku_tpl, pub, priv, "bad key usage root")
    let bad_ku_leaf = leaf_cert_from(
        leaf_template("ku.example.test", 103, "ku.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        bad_ku_cert, pub, priv, "bad key usage leaf")
    expect_verify_error(bad_ku_leaf, pool_with(bad_ku_cert), empty_intermediates, "ku.example.test", now, "keyCertSign missing")

    // ------------------------------------------------ path length constraint
    let mutable pl0_tpl = ca_template("PathLen0 Root", 5, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    pl0_tpl.max_path_len = 0
    pl0_tpl.max_path_len_zero = true
    let pl0_root = root_cert_from(pl0_tpl, pub, priv, "pathlen0 root")
    let pl0_pool = pool_with(pl0_root)
    let direct_leaf = leaf_cert_from(
        leaf_template("direct.example.test", 104, "direct.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        pl0_root, pub, priv, "pathlen0 direct leaf")
    expect_verify_ok(direct_leaf, pl0_pool, empty_intermediates, "direct.example.test", now, "pathlen0 direct leaf")
    let inter_tpl = ca_template("PathLen0 Intermediate", 6, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let inter = leaf_cert_from(inter_tpl, pl0_root, pub, priv, "pathlen0 intermediate")
    let deep_leaf = leaf_cert_from(
        leaf_template("deep.example.test", 105, "deep.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        inter, pub, priv, "pathlen0 deep leaf")
    expect_verify_error(deep_leaf, pl0_pool, pool_with(inter), "deep.example.test", now, "pathlen0 exceeded")

    let mutable pl1_tpl = ca_template("PathLen1 Root", 7, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    pl1_tpl.max_path_len = 1
    let pl1_root = root_cert_from(pl1_tpl, pub, priv, "pathlen1 root")
    let inter2 = leaf_cert_from(ca_template("PathLen1 Intermediate", 8, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), pl1_root, pub, priv, "pathlen1 intermediate")
    let deep_leaf2 = leaf_cert_from(
        leaf_template("deep2.example.test", 106, "deep2.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        inter2, pub, priv, "pathlen1 deep leaf")
    expect_verify_ok(deep_leaf2, pool_with(pl1_root), pool_with(inter2), "deep2.example.test", now, "pathlen1 accepted")

    // ------------------------------------------------ intermediate validity
    let short_inter = leaf_cert_from(
        ca_template("Short Intermediate", 9, "2025-01-01T00:00:00Z", "2026-01-01T00:00:00Z"),
        root_cert, pub, priv, "short intermediate")
    let short_leaf = leaf_cert_from(
        leaf_template("short.example.test", 107, "short.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        short_inter, pub, priv, "short leaf")
    expect_verify_error(short_leaf, root_pool, pool_with(short_inter), "short.example.test", now, "expired intermediate")

    // ------------------------------------------------ unknown critical extension
    let mutable crit_tpl = ca_template("Critical Root", 10, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let mutable crit_exts: [PkixExtension] = []
    crit_exts.push(PkixExtension(id: "1.2.3.4.5.6", critical: true, value: x509.der_null()))
    crit_tpl.extra_extensions = crit_exts
    let crit_cert = root_cert_from(crit_tpl, pub, priv, "critical root")
    testing.equal(crit_cert.unhandled_critical_extensions.length(), 1, "unhandled critical recorded")
    let crit_leaf = leaf_cert_from(
        leaf_template("crit.example.test", 108, "crit.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        crit_cert, pub, priv, "critical leaf")
    expect_verify_error(crit_leaf, pool_with(crit_cert), empty_intermediates, "crit.example.test", now, "unknown critical extension")

    // ------------------------------------------------ permitted DNS name constraint
    let mutable nc_root_tpl = ca_template("Permitted DNS Root", 11, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let mutable nc_exts: [PkixExtension] = []
    nc_exts.push(name_constraint_ext(0xA0, x509.der_encode(0x82, bytes.from_string(".example.test"))))
    nc_root_tpl.extra_extensions = nc_exts
    let nc_root = root_cert_from(nc_root_tpl, pub, priv, "permitted dns root")
    testing.equal(nc_root.permitted_dns_domains.length(), 1, "permitted dns parsed count")
    testing.equal(nc_root.permitted_dns_domains[0], ".example.test", "permitted dns parsed value")
    let nc_pool = pool_with(nc_root)
    let good_nc_leaf = leaf_cert_from(
        leaf_template("good.example.test", 109, "good.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        nc_root, pub, priv, "good nc leaf")
    expect_verify_ok(good_nc_leaf, nc_pool, empty_intermediates, "good.example.test", now, "permitted dns accepted")
    let bad_nc_leaf = leaf_cert_from(
        leaf_template("evil.other.test", 110, "evil.other.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        nc_root, pub, priv, "bad nc leaf")
    expect_verify_error(bad_nc_leaf, nc_pool, empty_intermediates, "evil.other.test", now, "permitted dns rejected")

    // ------------------------------------------------ excluded DNS name constraint
    let mutable excl_tpl = ca_template("Excluded DNS Root", 12, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let mutable excl_exts: [PkixExtension] = []
    excl_exts.push(name_constraint_ext(0xA1, x509.der_encode(0x82, bytes.from_string(".bad.test"))))
    excl_tpl.extra_extensions = excl_exts
    let excl_root = root_cert_from(excl_tpl, pub, priv, "excluded dns root")
    let excl_pool = pool_with(excl_root)
    let bad_excl_leaf = leaf_cert_from(
        leaf_template("x.bad.test", 111, "x.bad.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        excl_root, pub, priv, "bad excluded leaf")
    expect_verify_error(bad_excl_leaf, excl_pool, empty_intermediates, "x.bad.test", now, "excluded dns rejected")
    let good_excl_leaf = leaf_cert_from(
        leaf_template("ok.other.test", 112, "ok.other.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"),
        excl_root, pub, priv, "good excluded leaf")
    expect_verify_ok(good_excl_leaf, excl_pool, empty_intermediates, "ok.other.test", now, "excluded dns other accepted")

    // ------------------------------------------------ permitted URI name constraint
    let mutable uri_tpl = ca_template("Permitted URI Root", 120, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let mutable uri_exts: [PkixExtension] = []
    uri_exts.push(name_constraint_ext(0xA0, x509.der_encode(0x86, bytes.from_string(".example.test"))))
    uri_tpl.extra_extensions = uri_exts
    let uri_root = root_cert_from(uri_tpl, pub, priv, "permitted uri root")
    let uri_pool = pool_with(uri_root)
    let mutable good_uri_names: [string] = []
    good_uri_names.push("spiffe://svc.example.test/workload")
    let mutable good_uri_tpl = base_template("good-uri", 121, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    good_uri_tpl.uris = good_uri_names
    let good_uri_leaf = leaf_cert_from(good_uri_tpl, uri_root, pub, priv, "good uri leaf")
    expect_verify_ok(good_uri_leaf, uri_pool, empty_intermediates, "", now, "permitted uri accepted")
    let mutable bad_uri_names: [string] = []
    bad_uri_names.push("spiffe://evil.test/workload")
    let mutable bad_uri_tpl = base_template("bad-uri", 122, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    bad_uri_tpl.uris = bad_uri_names
    let bad_uri_leaf = leaf_cert_from(bad_uri_tpl, uri_root, pub, priv, "bad uri leaf")
    expect_verify_error(bad_uri_leaf, uri_pool, empty_intermediates, "", now, "permitted uri rejected")

    // ------------------------------------------------ excluded email name constraint
    let mutable email_tpl = ca_template("Excluded Email Root", 123, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let mutable email_exts: [PkixExtension] = []
    email_exts.push(name_constraint_ext(0xA1, x509.der_encode(0x81, bytes.from_string(".bad.test"))))
    email_tpl.extra_extensions = email_exts
    let email_root = root_cert_from(email_tpl, pub, priv, "excluded email root")
    let email_pool = pool_with(email_root)
    let mutable bad_email_names: [string] = []
    bad_email_names.push("ops@x.bad.test")
    let mutable bad_email_tpl = base_template("bad-email", 124, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    bad_email_tpl.email_addresses = bad_email_names
    let bad_email_leaf = leaf_cert_from(bad_email_tpl, email_root, pub, priv, "bad email leaf")
    expect_verify_error(bad_email_leaf, email_pool, empty_intermediates, "", now, "excluded email rejected")
    let mutable good_email_names: [string] = []
    good_email_names.push("ops@good.test")
    let mutable good_email_tpl = base_template("good-email", 125, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    good_email_tpl.email_addresses = good_email_names
    let good_email_leaf = leaf_cert_from(good_email_tpl, email_root, pub, priv, "good email leaf")
    expect_verify_ok(good_email_leaf, email_pool, empty_intermediates, "", now, "excluded email other accepted")

    // ------------------------------------------------ excluded IP range constraint
    let mutable ip_tpl = ca_template("Excluded IP Root", 13, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let mutable ip_exts: [PkixExtension] = []
    ip_exts.push(name_constraint_ext(0xA1, x509.der_encode(0x87, from_hex("0a000000ff000000"))))
    ip_tpl.extra_extensions = ip_exts
    let ip_root = root_cert_from(ip_tpl, pub, priv, "excluded ip root")
    testing.equal(ip_root.excluded_ip_ranges.length(), 1, "excluded ip parsed count")
    testing.equal(ip_root.excluded_ip_ranges[0], "10.0.0.0/8", "excluded ip parsed value")
    let ip_pool = pool_with(ip_root)
    let mutable bad_ip_names: [string] = []
    bad_ip_names.push("10.1.2.3")
    let mutable bad_ip_tpl = base_template("bad-ip.example.test", 113, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    bad_ip_tpl.ip_addresses = bad_ip_names
    let bad_ip_leaf = leaf_cert_from(bad_ip_tpl, ip_root, pub, priv, "bad ip leaf")
    expect_verify_error(bad_ip_leaf, ip_pool, empty_intermediates, "10.1.2.3", now, "excluded ip rejected")
    let mutable good_ip_names: [string] = []
    good_ip_names.push("192.0.2.1")
    let mutable good_ip_tpl = base_template("good-ip.example.test", 114, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    good_ip_tpl.ip_addresses = good_ip_names
    let good_ip_leaf = leaf_cert_from(good_ip_tpl, ip_root, pub, priv, "good ip leaf")
    expect_verify_ok(good_ip_leaf, ip_pool, empty_intermediates, "good-ip.example.test", now, "excluded ip other accepted")

    print("tls hardening ok")
}
