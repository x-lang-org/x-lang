import bigint
import bytes
import pkix
import strings
import testing
import x509

function make_key_pair() -> (X509PrivateKey, X509PublicKey) {
    let seed = bytes.from_string("0123456789abcdef0123456789abcdef")
    let priv = X509PrivateKey(
        kind: "Ed25519",
        rsa_key: x509.dummy_rsa_private(),
        ec_key: x509.dummy_ec_private(),
        ed25519_seed: seed)
    let mutable pub = x509.dummy_public_key()
    when x509.public_key_from_private(priv) is {
        Result.ok(value: p) => { pub = p }
        Result.error(problem: e) => { testing.fail("public key: " + e.message) }
    }
    return (priv, pub)
}

function make_name_parts(cn: string, country: string, org: string) -> PkixName {
    let mutable name = pkix.name_new()
    name.common_name = cn
    name.country = country
    name.organization = org
    return name
}

function make_name(cn: string) -> PkixName {
    return make_name_parts(cn, "US", "X Test Org")
}

function make_name_with_email(cn: string, email: string) -> PkixName {
    let mutable name = make_name(cn)
    let mutable extra: [PkixAttributeTypeAndValue] = []
    extra.push(PkixAttributeTypeAndValue(type: "1.2.840.113549.1.9.1", value: email))
    name.extra_names = extra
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

function ca_template(cn: string, serial: integer) -> X509Certificate {
    let mutable tpl = base_template(cn, serial, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    tpl.is_ca = true
    tpl.basic_constraints_valid = true
    tpl.key_usage = 32 | 64
    return tpl
}

function leaf_template(cn: string, serial: integer) -> X509Certificate {
    return base_template(cn, serial, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
}

function create_or_fail(template: X509Certificate, parent: X509Certificate, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> Bytes {
    when x509.create_certificate(template, parent, pub, priv) is {
        Result.ok(value: der) => { return der }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return bytes.new()
}

function parse_or_fail(der: Bytes, label: string) -> X509Certificate {
    when x509.parse_certificate(der) is {
        Result.ok(value: cert) => { return cert }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return x509.dummy_certificate()
}

function pool_with(cert: X509Certificate) -> X509CertPool {
    let mutable pool = x509.new_cert_pool()
    x509.cert_pool_add_cert(pool, cert)
    return pool
}

function expect_parse_error(der: Bytes, label: string) {
    when x509.parse_certificate(der) is {
        Result.ok(value: _) => { testing.fail(label + ": malformed certificate accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, label + ": error message") }
    }
}

function expect_parse_error_prefix(der: Bytes, prefix: string, label: string) {
    when x509.parse_certificate(der) is {
        Result.ok(value: _) => { testing.fail(label + ": malformed certificate accepted") }
        Result.error(problem: e) => {
            testing.is_true(strings.starts_with(e.message, prefix), label + ": error prefix, got " + e.message)
        }
    }
}

function expect_verify_ok(leaf: X509Certificate, roots: X509CertPool, dns_name: string, label: string) {
    when x509.verify_chain(leaf, roots, x509.new_cert_pool(), dns_name, "2028-01-01T00:00:00Z") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function expect_verify_error(leaf: X509Certificate, roots: X509CertPool, dns_name: string, label: string) {
    when x509.verify_chain(leaf, roots, x509.new_cert_pool(), dns_name, "2028-01-01T00:00:00Z") is {
        Result.ok(value: _) => { testing.fail(label + ": invalid chain accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, label + ": error message") }
    }
}

function expect_verify_error_prefix(leaf: X509Certificate, roots: X509CertPool, dns_name: string, prefix: string, label: string) {
    when x509.verify_chain(leaf, roots, x509.new_cert_pool(), dns_name, "2028-01-01T00:00:00Z") is {
        Result.ok(value: _) => { testing.fail(label + ": invalid chain accepted") }
        Result.error(problem: e) => {
            testing.is_true(strings.starts_with(e.message, prefix), label + ": error prefix, got " + e.message)
        }
    }
}

function dummy_node() -> Asn1Node {
    return Asn1Node(
        data: bytes.new(), start: 0, content_start: 0, content_end: 0,
        end: 0, tag_class: 0, constructed: false, tag: 0)
}

function node_or_fail(der: Bytes, label: string) -> Asn1Node {
    when x509.der_node(der, 0) is {
        Result.ok(value: node) => { return node }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return dummy_node()
}

function children_or_fail(node: Asn1Node, label: string) -> [Asn1Node] {
    when x509.der_children(node) is {
        Result.ok(value: kids) => { return kids }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    let mutable empty: [Asn1Node] = []
    return empty
}

// Replace a top-level TBS field (0-based) and reassemble the outer SEQUENCE.
function replace_tbs_field(der: Bytes, field_index: integer, replacement: Bytes, label: string) -> Bytes {
    let root = node_or_fail(der, label + " root")
    let parts = children_or_fail(root, label + " parts")
    let tbs = parts[0]
    let fields = children_or_fail(tbs, label + " tbs")
    let body = bytes.new()
    let mutable i = 0
    while i < fields.length() {
        if i == field_index then {
            bytes.append_bytes(body, replacement)
        } else {
            bytes.append_bytes(body, x509.der_raw(fields[i]))
        }
        i += 1
    }
    let out = bytes.new()
    bytes.append_bytes(out, x509.der_sequence(body))
    bytes.append_bytes(out, x509.der_raw(parts[1]))
    bytes.append_bytes(out, x509.der_raw(parts[2]))
    return x509.der_sequence(out)
}

function replace_outer_algorithm(der: Bytes, replacement: Bytes, label: string) -> Bytes {
    let root = node_or_fail(der, label + " root")
    let parts = children_or_fail(root, label + " parts")
    let out = bytes.new()
    bytes.append_bytes(out, x509.der_raw(parts[0]))
    bytes.append_bytes(out, replacement)
    bytes.append_bytes(out, x509.der_raw(parts[2]))
    return x509.der_sequence(out)
}

function validity_der(tag: integer, first_time: string, second_time: string) -> Bytes {
    let body = bytes.new()
    bytes.append_bytes(body, x509.der_encode(tag, bytes.from_string(first_time)))
    bytes.append_bytes(body, x509.der_encode(tag, bytes.from_string(second_time)))
    return x509.der_sequence(body)
}

function make_rsa_spki(n_field: Bytes, e_field: Bytes) -> Bytes {
    let rsa_body = bytes.new()
    bytes.append_bytes(rsa_body, n_field)
    bytes.append_bytes(rsa_body, e_field)
    let rsa_der = x509.der_sequence(rsa_body)
    let bit_content = bytes.new()
    bytes.append(bit_content, 0)
    bytes.append_bytes(bit_content, rsa_der)
    let alg_body = bytes.new()
    bytes.append_bytes(alg_body, x509.der_oid_encode("1.2.840.113549.1.1.1"))
    bytes.append_bytes(alg_body, x509.der_null())
    let body = bytes.new()
    bytes.append_bytes(body, x509.der_sequence(alg_body))
    bytes.append_bytes(body, x509.der_encode(3, bit_content))
    return x509.der_sequence(body)
}

function expect_spki_error(der: Bytes, label: string) {
    when x509.parse_pkix_public_key(der) is {
        Result.ok(value: _) => { testing.fail(label + ": malformed SPKI accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, label + ": error message") }
    }
}

function cert_with_extra_extension(ext: PkixExtension, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> Bytes {
    let mutable tpl = base_template("ext.example.test", 900, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    let mutable exts: [PkixExtension] = []
    exts.push(ext)
    tpl.extra_extensions = exts
    return create_or_fail(tpl, tpl, pub, priv, label)
}

function cert_with_extra_extensions(ext_a: PkixExtension, ext_b: PkixExtension, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> Bytes {
    let mutable tpl = base_template("ext.example.test", 901, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    let mutable exts: [PkixExtension] = []
    exts.push(ext_a)
    exts.push(ext_b)
    tpl.extra_extensions = exts
    return create_or_fail(tpl, tpl, pub, priv, label)
}

function general_name_string(tag_byte: integer, text: string) -> Bytes {
    return x509.der_encode(tag_byte, bytes.from_string(text))
}

function directory_name_general_name(name: PkixName) -> Bytes {
    let seq = x509.name_encode(name)
    let node = node_or_fail(seq, "directory name encode")
    return x509.der_encode(0xA4, x509.der_content(node))
}

function concat_bytes(first: Bytes, second: Bytes) -> Bytes {
    let out = bytes.new()
    bytes.append_bytes(out, first)
    bytes.append_bytes(out, second)
    return out
}

function subtree_from(gn: Bytes) -> Bytes {
    return x509.der_sequence(gn)
}

function section_bytes(section_tag: integer, subtrees: [Bytes]) -> Bytes {
    let content = bytes.new()
    let mutable i = 0
    while i < subtrees.length() {
        bytes.append_bytes(content, subtrees[i])
        i += 1
    }
    return x509.der_encode(section_tag, content)
}

function nc_extension(permitted: [Bytes], excluded: [Bytes], label: string) -> PkixExtension {
    let body = bytes.new()
    if permitted.length() > 0 then {
        bytes.append_bytes(body, section_bytes(0xA0, permitted))
    }
    if excluded.length() > 0 then {
        bytes.append_bytes(body, section_bytes(0xA1, excluded))
    }
    return PkixExtension(id: "2.5.29.30", critical: true, value: x509.der_sequence(body))
}

function san_extension_for(gn: Bytes) -> PkixExtension {
    return PkixExtension(id: "2.5.29.17", critical: false, value: x509.der_sequence(gn))
}

function root_cert_from(tpl: X509Certificate, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> X509Certificate {
    let der = create_or_fail(tpl, tpl, pub, priv, label)
    return parse_or_fail(der, label)
}

function signed_cert_from(tpl: X509Certificate, parent: X509Certificate, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> X509Certificate {
    let der = create_or_fail(tpl, parent, pub, priv, label)
    return parse_or_fail(der, label)
}

function with_extensions(tpl: X509Certificate, exts: [PkixExtension]) -> X509Certificate {
    let mutable out = tpl
    out.extra_extensions = exts
    return out
}

function main() {
    let (priv, pub) = make_key_pair()

    // ------------------------------------------------ valid baseline certificate
    let valid_root_tpl = ca_template("Parser Root", 1)
    let valid_root_der = create_or_fail(valid_root_tpl, valid_root_tpl, pub, priv, "valid root")
    let valid_root = parse_or_fail(valid_root_der, "valid root")
    expect_verify_ok(valid_root, pool_with(valid_root), "", "valid baseline root verifies")
    testing.equal(valid_root.signature_algorithm, "Ed25519", "baseline signature algorithm")
    testing.equal(valid_root.subject.common_name, "Parser Root", "baseline subject")

    // ------------------------------------------------ TBS vs outer signature algorithm equality
    let other_alg = x509.der_sequence(x509.der_oid_encode("1.2.840.10045.4.3.2"))
    let outer_mismatch = replace_outer_algorithm(valid_root_der, other_alg, "outer alg mismatch")
    expect_parse_error_prefix(outer_mismatch, "x509: signature algorithm mismatch", "outer sig alg mismatch rejected")
    let inner_mismatch = replace_tbs_field(valid_root_der, 2, other_alg, "inner alg mismatch")
    expect_parse_error_prefix(inner_mismatch, "x509: signature algorithm mismatch", "inner sig alg mismatch rejected")

    // ------------------------------------------------ negative and non-minimal DER INTEGERs
    let negative_serial = replace_tbs_field(valid_root_der, 1,
        x509.der_encode(2, bytes.from_string("\x80")), "negative serial")
    expect_parse_error_prefix(negative_serial, "x509: negative INTEGER", "negative serial rejected")
    let nonminimal_serial = replace_tbs_field(valid_root_der, 1,
        x509.der_encode(2, bytes.from_string("\x00\x01")), "nonminimal serial")
    expect_parse_error_prefix(nonminimal_serial, "x509: non-minimal INTEGER", "non-minimal serial rejected")
    let padded_serial = replace_tbs_field(valid_root_der, 1,
        x509.der_encode(2, bytes.from_string("\x00\x80")), "padded serial")
    let padded_cert = parse_or_fail(padded_serial, "padded positive serial")
    testing.equal(bigint.to_string(padded_cert.serial_number), "128", "padded serial value preserved")

    // ------------------------------------------------ malformed Validity times
    testing.is_true(x509.time_text_valid("250101000000Z", 2), "valid UTCTime text")
    testing.is_false(x509.time_text_valid("251301000000Z", 2), "UTCTime month 13 rejected")
    testing.is_false(x509.time_text_valid("250101000000", 2), "UTCTime missing Z rejected")
    testing.is_false(x509.time_text_valid("25010100000aZ", 2), "UTCTime non-digit rejected")
    testing.is_true(x509.time_text_valid("20500101000000Z", 4), "valid GeneralizedTime text")
    testing.is_false(x509.time_text_valid("20500101000000", 4), "GeneralizedTime missing Z rejected")
    let bad_month_validity = validity_der(23, "251301000000Z", "300101000000Z")
    let bad_month_cert = replace_tbs_field(valid_root_der, 4, bad_month_validity, "bad month")
    expect_parse_error_prefix(bad_month_cert, "x509: invalid UTCTime", "invalid UTCTime month rejected")
    let short_validity = validity_der(23, "250101000000", "300101000000Z")
    let short_cert = replace_tbs_field(valid_root_der, 4, short_validity, "short time")
    expect_parse_error_prefix(short_cert, "x509: invalid UTCTime", "truncated UTCTime rejected")
    let generalized_validity = validity_der(24, "20500101000000Z", "20600101000000Z")
    let generalized_cert = parse_or_fail(replace_tbs_field(valid_root_der, 4, generalized_validity, "generalized time"), "valid GeneralizedTime")
    testing.equal(generalized_cert.not_before, "2050-01-01T00:00:00Z", "GeneralizedTime parsed")

    // ------------------------------------------------ RSA SPKI strictness
    let rsa_n = x509.der_integer_encode(bigint_from_integer(3233))
    let rsa_e = x509.der_integer_encode(bigint_from_integer(17))
    let good_rsa_spki = make_rsa_spki(rsa_n, rsa_e)
    when x509.parse_pkix_public_key(good_rsa_spki) is {
        Result.ok(value: key) => {
            testing.equal(key.algorithm, "RSA", "valid RSA SPKI algorithm")
            testing.equal(bigint.to_string(key.rsa_n), "3233", "valid RSA SPKI n")
            testing.equal(bigint.to_string(key.rsa_e), "17", "valid RSA SPKI e")
        }
        Result.error(problem: e) => { testing.fail("valid RSA SPKI: " + e.message) }
    }
    expect_spki_error(make_rsa_spki(x509.der_encode(2, bytes.from_string("\x80")), rsa_e), "negative RSA n")
    expect_spki_error(make_rsa_spki(rsa_n, x509.der_encode(2, bytes.from_string("\x00\x11"))), "non-minimal RSA e")
    expect_spki_error(make_rsa_spki(x509.der_null(), rsa_e), "wrong tag RSA n")
    expect_spki_error(make_rsa_spki(rsa_n, bytes.new()), "missing RSA e")
    expect_spki_error(make_rsa_spki(x509.der_encode(2, bytes.from_string("\x00")), rsa_e), "zero RSA n")
    let embedded_bad_spki = replace_tbs_field(valid_root_der, 6,
        make_rsa_spki(x509.der_encode(2, bytes.from_string("\x80")), rsa_e), "embedded bad spki")
    expect_parse_error_prefix(embedded_bad_spki, "x509: negative INTEGER", "certificate propagates SPKI error")
    // Ed25519 SPKI must carry exactly 32 key bytes.
    let bad_ed_alg = x509.der_sequence(x509.der_oid_encode("1.3.101.112"))
    let bad_ed_bits = x509.der_encode(3, bytes.from_string("\x00\x01\x02"))
    let bad_ed_body = bytes.new()
    bytes.append_bytes(bad_ed_body, bad_ed_alg)
    bytes.append_bytes(bad_ed_body, bad_ed_bits)
    expect_spki_error(x509.der_sequence(bad_ed_body), "invalid Ed25519 key length")

    // ------------------------------------------------ key usage strict BIT STRING validation
    let bad_ku_unused = PkixExtension(id: "2.5.29.15", critical: true,
        value: x509.der_encode(3, bytes.from_string("\x08\x80")))
    expect_parse_error(cert_with_extra_extension(bad_ku_unused, pub, priv, "bad ku unused"),
        "key usage unused > 7 rejected")
    let bad_ku_nonminimal = PkixExtension(id: "2.5.29.15", critical: true,
        value: x509.der_encode(3, bytes.from_string("\x00\x80")))
    expect_parse_error(cert_with_extra_extension(bad_ku_nonminimal, pub, priv, "bad ku nonminimal"),
        "non-minimal key usage unused count rejected")
    let bad_ku_padding = PkixExtension(id: "2.5.29.15", critical: true,
        value: x509.der_encode(3, bytes.from_string("\x01\x81")))
    expect_parse_error(cert_with_extra_extension(bad_ku_padding, pub, priv, "bad ku padding"),
        "non-zero key usage padding bits rejected")
    let bad_ku_wide = PkixExtension(id: "2.5.29.15", critical: false,
        value: x509.der_encode(3, bytes.from_string("\x00\x80\x00\x01")))
    expect_parse_error(cert_with_extra_extension(bad_ku_wide, pub, priv, "bad ku wide"),
        "key usage with too many data octets rejected")
    let bad_ku_zero = PkixExtension(id: "2.5.29.15", critical: false,
        value: x509.der_encode(3, bytes.from_string("\x00\x00")))
    expect_parse_error(cert_with_extra_extension(bad_ku_zero, pub, priv, "bad ku zero"),
        "empty key usage bits rejected")

    // ------------------------------------------------ basicConstraints strictness
    let bad_bc_bool = PkixExtension(id: "2.5.29.19", critical: true,
        value: x509.der_sequence(x509.der_encode(1, bytes.from_string("\x01"))))
    expect_parse_error(cert_with_extra_extension(bad_bc_bool, pub, priv, "bad bc boolean"),
        "invalid DER BOOLEAN rejected")
    let bad_bc_negative = PkixExtension(id: "2.5.29.19", critical: true,
        value: x509.der_sequence(concat_bytes(x509.der_encode(1, bytes.from_string("\xff")),
            x509.der_encode(2, bytes.from_string("\x80")))))
    expect_parse_error(cert_with_extra_extension(bad_bc_negative, pub, priv, "bad bc negative"),
        "negative pathLenConstraint rejected")
    let bad_bc_nonminimal = PkixExtension(id: "2.5.29.19", critical: true,
        value: x509.der_sequence(concat_bytes(x509.der_encode(1, bytes.from_string("\xff")),
            x509.der_encode(2, bytes.from_string("\x00\x01")))))
    expect_parse_error(cert_with_extra_extension(bad_bc_nonminimal, pub, priv, "bad bc nonminimal"),
        "non-minimal pathLenConstraint rejected")

    // ------------------------------------------------ malformed SAN / duplicate extensions
    let empty_san = PkixExtension(id: "2.5.29.17", critical: false,
        value: x509.der_sequence(bytes.new()))
    expect_parse_error(cert_with_extra_extension(empty_san, pub, priv, "empty san"), "empty SAN rejected")
    let bad_ip_san = PkixExtension(id: "2.5.29.17", critical: false,
        value: x509.der_sequence(x509.der_encode(0x87, bytes.from_string("\x0a\x00\x00"))))
    expect_parse_error(cert_with_extra_extension(bad_ip_san, pub, priv, "bad ip san"), "malformed IP SAN rejected")
    let bad_dir_san = PkixExtension(id: "2.5.29.17", critical: false,
        value: x509.der_sequence(x509.der_encode(0xA4, bytes.from_string("\x02\x01\x00"))))
    expect_parse_error(cert_with_extra_extension(bad_dir_san, pub, priv, "bad dir san"), "malformed directoryName SAN rejected")
    let dup_ext = PkixExtension(id: "1.2.3.4.5", critical: false, value: x509.der_null())
    expect_parse_error(cert_with_extra_extensions(dup_ext, dup_ext, pub, priv, "duplicate extension"),
        "duplicate extension rejected")

    // ------------------------------------------------ policy constraints: SkipCerts 128 and non-minimal INTEGER
    let skip128 = PkixExtension(id: "2.5.29.36", critical: true,
        value: x509.der_sequence(x509.der_encode(0x80, bytes.from_string("\x00\x80"))))
    let skip128_der = cert_with_extra_extension(skip128, pub, priv, "skip128")
    let skip128_cert = parse_or_fail(skip128_der, "policy constraints 128")
    testing.equal(skip128_cert.require_explicit_policy, 128, "padded SkipCerts 128 parsed")
    testing.is_false(skip128_cert.require_explicit_policy_zero, "SkipCerts 128 not zero")
    testing.equal(skip128_cert.unhandled_critical_extensions.length(), 0, "valid policy constraints handled")
    let skip_nonminimal = PkixExtension(id: "2.5.29.36", critical: true,
        value: x509.der_sequence(x509.der_encode(0x80, bytes.from_string("\x00\x01"))))
    let skip_nonminimal_cert = parse_or_fail(
        cert_with_extra_extension(skip_nonminimal, pub, priv, "skip nonminimal"), "non-minimal SkipCerts")
    testing.equal(skip_nonminimal_cert.unhandled_critical_extensions.length(), 1,
        "non-minimal SkipCerts marked unhandled critical")
    expect_verify_error_prefix(skip_nonminimal_cert, pool_with(skip_nonminimal_cert), "",
        "x509: unhandled critical extension", "non-minimal SkipCerts certificate rejected")

    // ------------------------------------------------ empty EKU critical rejection
    let empty_eku = PkixExtension(id: "2.5.29.37", critical: true,
        value: x509.der_sequence(bytes.new()))
    let empty_eku_cert = parse_or_fail(cert_with_extra_extension(empty_eku, pub, priv, "empty eku"), "empty EKU parse")
    testing.equal(empty_eku_cert.unhandled_critical_extensions.length(), 1, "empty EKU marked unhandled critical")
    testing.equal(empty_eku_cert.unhandled_critical_extensions[0], "2.5.29.37", "empty EKU OID recorded")
    expect_verify_error_prefix(empty_eku_cert, pool_with(empty_eku_cert), "",
        "x509: unhandled critical extension", "empty EKU certificate rejected")

    // ------------------------------------------------ NameConstraints minimum INTEGER strictness
    let dns_gn = general_name_string(0x82, ".example.test")
    let negative_min_subtree = x509.der_sequence(concat_bytes(dns_gn, x509.der_encode(0x80, bytes.from_string("\x80"))))
    let neg_min_root_tpl = with_extensions(ca_template("Negative Min Root", 910),
        [nc_extension([negative_min_subtree], [], "negative min")])
    let neg_min_root = root_cert_from(neg_min_root_tpl, pub, priv, "negative min root")
    testing.is_true(neg_min_root.name_constraints_invalid, "negative minimum marks constraints invalid")
    let nonminimal_min_subtree = x509.der_sequence(concat_bytes(dns_gn, x509.der_encode(0x80, bytes.from_string("\x00\x01"))))
    let nonmin_root_tpl = with_extensions(ca_template("Nonminimal Min Root", 911),
        [nc_extension([nonminimal_min_subtree], [], "nonminimal min")])
    let nonmin_root = root_cert_from(nonmin_root_tpl, pub, priv, "nonminimal min root")
    testing.is_true(nonmin_root.name_constraints_invalid, "non-minimal minimum marks constraints invalid")

    // ------------------------------------------------ legacy email subject-DN fallback
    let permitted_email_root_tpl = with_extensions(ca_template("Permitted Email Root", 920),
        [nc_extension([subtree_from(general_name_string(0x81, "example.test"))], [], "permitted email")])
    let permitted_email_root = root_cert_from(permitted_email_root_tpl, pub, priv, "permitted email root")
    let mutable legacy_ok_tpl = leaf_template("legacy-ok", 921)
    legacy_ok_tpl.subject = make_name_with_email("legacy-ok", "user@example.test")
    let legacy_ok_der = create_or_fail(legacy_ok_tpl, permitted_email_root, pub, priv, "legacy ok")
    let legacy_ok_leaf = parse_or_fail(legacy_ok_der, "legacy ok leaf")
    testing.equal(x509.subject_email_addresses(legacy_ok_leaf.subject).length(), 1, "legacy email parsed from subject DN")
    testing.equal(legacy_ok_leaf.email_addresses.length(), 0, "legacy email is not a SAN")
    expect_verify_ok(legacy_ok_leaf, pool_with(permitted_email_root), "", "legacy subject email matches permitted constraint")
    let mutable legacy_bad_tpl = leaf_template("legacy-bad", 922)
    legacy_bad_tpl.subject = make_name_with_email("legacy-bad", "user@other.test")
    let legacy_bad_leaf = signed_cert_from(legacy_bad_tpl, permitted_email_root, pub, priv, "legacy bad leaf")
    expect_verify_error(legacy_bad_leaf, pool_with(permitted_email_root), "", "legacy subject email mismatch rejected")
    let excluded_email_root_tpl = with_extensions(ca_template("Excluded Legacy Email Root", 923),
        [nc_extension([], [subtree_from(general_name_string(0x81, ".bad.test"))], "excluded email")])
    let excluded_email_root = root_cert_from(excluded_email_root_tpl, pub, priv, "excluded email legacy root")
    let mutable legacy_excl_bad_tpl = leaf_template("legacy-excl-bad", 924)
    legacy_excl_bad_tpl.subject = make_name_with_email("legacy-excl-bad", "ops@x.bad.test")
    let legacy_excl_bad = signed_cert_from(legacy_excl_bad_tpl, excluded_email_root, pub, priv, "legacy excluded bad")
    expect_verify_error(legacy_excl_bad, pool_with(excluded_email_root), "", "legacy subject email excluded rejected")
    let mutable legacy_excl_ok_tpl = leaf_template("legacy-excl-ok", 925)
    legacy_excl_ok_tpl.subject = make_name_with_email("legacy-excl-ok", "ops@good.test")
    let legacy_excl_ok = signed_cert_from(legacy_excl_ok_tpl, excluded_email_root, pub, priv, "legacy excluded ok")
    expect_verify_ok(legacy_excl_ok, pool_with(excluded_email_root), "", "legacy subject email outside excluded accepted")
    // No SAN and no legacy email under email constraints is still rejected.
    let plain_no_san = signed_cert_from(leaf_template("plain-no-san", 926), excluded_email_root, pub, priv, "plain no san")
    expect_verify_error_prefix(plain_no_san, pool_with(excluded_email_root), "",
        "x509: issuer has name constraints but leaf doesn't have a SAN extension", "missing SAN and legacy email rejected")

    // ------------------------------------------------ directoryName SAN matching
    let dir_constraint = make_name_parts("", "US", "X Test Org")
    let dir_root_tpl = with_extensions(ca_template("Directory SAN Root", 930),
        [nc_extension([subtree_from(directory_name_general_name(dir_constraint))], [], "directory permitted")])
    let dir_root = root_cert_from(dir_root_tpl, pub, priv, "directory san root")
    let mutable dir_ok_tpl = leaf_template("dir-ok", 931)
    dir_ok_tpl.extra_extensions = [san_extension_for(directory_name_general_name(make_name_parts("dir-ok", "us", "x test org")))]
    let dir_ok_leaf = signed_cert_from(dir_ok_tpl, dir_root, pub, priv, "directory san match leaf")
    testing.equal(dir_ok_leaf.directory_names.length(), 1, "directoryName SAN parsed")
    expect_verify_ok(dir_ok_leaf, pool_with(dir_root), "", "directoryName SAN within permitted constraint accepted")
    let mutable dir_bad_tpl = leaf_template("dir-bad", 932)
    dir_bad_tpl.extra_extensions = [san_extension_for(directory_name_general_name(make_name_parts("dir-bad", "US", "Other Org")))]
    let dir_bad_leaf = signed_cert_from(dir_bad_tpl, dir_root, pub, priv, "directory san mismatch leaf")
    expect_verify_error(dir_bad_leaf, pool_with(dir_root), "", "directoryName SAN outside permitted constraint rejected")
    let mutable blank_dir_tpl = base_template("ignored", 933, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    blank_dir_tpl.subject = pkix.name_new()
    blank_dir_tpl.extra_extensions = [san_extension_for(directory_name_general_name(make_name_parts("", "US", "X Test Org")))]
    let blank_dir_leaf = signed_cert_from(blank_dir_tpl, dir_root, pub, priv, "blank subject directory san leaf")
    expect_verify_ok(blank_dir_leaf, pool_with(dir_root), "", "blank subject with matching directoryName SAN accepted")
    let dir_excl_root_tpl = with_extensions(ca_template("Directory SAN Excluded Root", 934),
        [nc_extension([], [subtree_from(directory_name_general_name(make_name_parts("Blocked", "", "")))], "directory excluded")])
    let dir_excl_root = root_cert_from(dir_excl_root_tpl, pub, priv, "directory san excluded root")
    let mutable dir_excl_bad_tpl = leaf_template("dir-excl-bad", 935)
    dir_excl_bad_tpl.extra_extensions = [san_extension_for(directory_name_general_name(make_name_parts("Blocked", "", "")))]
    let dir_excl_bad = signed_cert_from(dir_excl_bad_tpl, dir_excl_root, pub, priv, "directory excluded san leaf")
    expect_verify_error(dir_excl_bad, pool_with(dir_excl_root), "", "excluded directoryName SAN rejected")
    let mutable dir_excl_ok_tpl = leaf_template("dir-excl-ok", 936)
    dir_excl_ok_tpl.extra_extensions = [san_extension_for(directory_name_general_name(make_name_parts("Allowed", "", "")))]
    let dir_excl_ok = signed_cert_from(dir_excl_ok_tpl, dir_excl_root, pub, priv, "directory allowed san leaf")
    expect_verify_ok(dir_excl_ok, pool_with(dir_excl_root), "", "non-excluded directoryName SAN accepted")

    // ------------------------------------------------ strict ASCII / IDNA A-label handling
    testing.is_true(x509.constraint_text_ok(0, "xn--bcher-kva.example"), "punycode A-label constraint accepted")
    testing.is_false(x509.constraint_text_ok(0, "bücher.example"), "raw UTF-8 DNS constraint rejected")
    testing.is_false(x509.constraint_text_ok(0, "-bad.example"), "leading hyphen DNS constraint rejected")
    testing.is_false(x509.constraint_text_ok(0, "bad-.example"), "trailing hyphen DNS constraint rejected")
    testing.is_false(x509.constraint_text_ok(2, "https://example.test"), "URI delimiter constraint rejected")
    testing.is_false(x509.domain_constraint_match("bücher.example", "bücher.example"), "non-ASCII domain match rejected")
    testing.is_true(x509.uri_host_valid("xn--bcher-kva.example"), "punycode URI host accepted")
    testing.is_false(x509.uri_host_valid("bücher.example"), "raw UTF-8 URI host rejected")
    testing.is_false(x509.match_host_pattern("bücher.example", "bücher.example"), "non-ASCII hostname match rejected")
    let idna_root_tpl = with_extensions(ca_template("IDNA Root", 940),
        [nc_extension([subtree_from(general_name_string(0x82, "xn--bcher-kva.example"))], [], "idna permitted")])
    let idna_root = root_cert_from(idna_root_tpl, pub, priv, "idna root")
    let mutable idna_leaf_tpl = leaf_template("idna-leaf", 941)
    let mutable idna_dns: [string] = []
    idna_dns.push("xn--bcher-kva.example")
    idna_leaf_tpl.dns_names = idna_dns
    let idna_leaf = signed_cert_from(idna_leaf_tpl, idna_root, pub, priv, "idna leaf")
    expect_verify_ok(idna_leaf, pool_with(idna_root), "xn--bcher-kva.example", "punycode SAN matches constraint")
    let raw_unicode_root_tpl = with_extensions(ca_template("Raw Unicode Root", 942),
        [nc_extension([subtree_from(general_name_string(0x82, "bücher.example"))], [], "unicode constraint")])
    let raw_unicode_root = root_cert_from(raw_unicode_root_tpl, pub, priv, "raw unicode root")
    testing.is_true(raw_unicode_root.name_constraints_invalid, "raw UTF-8 DNS constraint marks extension invalid")

    // ------------------------------------------------ CRL TBS vs outer signature algorithm equality
    let mutable revoked: [X509RevocationListEntry] = []
    let mutable empty_exts: [PkixExtension] = []
    revoked.push(X509RevocationListEntry(
        serial_number: bigint_from_integer(7),
        revocation_time: "2025-05-01T00:00:00Z",
        extensions: empty_exts,
        extra_extensions: empty_exts,
        raw: bytes.new(),
        reason_code: 1))
    when x509.create_crl(valid_root, priv, revoked, "2025-06-01T00:00:00Z", "2025-07-01T00:00:00Z") is {
        Result.ok(value: crl_der) => {
            when x509.parse_crl(crl_der) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("valid CRL parse: " + e.message) }
            }
            let crl_outer_mismatch = replace_outer_algorithm(crl_der, other_alg, "crl outer alg")
            when x509.parse_crl(crl_outer_mismatch) is {
                Result.ok(value: _) => { testing.fail("CRL signature algorithm mismatch accepted") }
                Result.error(problem: e) => {
                    testing.is_true(strings.starts_with(e.message, "x509: signature algorithm mismatch"),
                        "CRL signature algorithm mismatch error, got " + e.message)
                }
            }
        }
        Result.error(problem: e) => { testing.fail("CRL create: " + e.message) }
    }

    print("tls parser hardening ok")
}
