import bigint
import bytes
import crypto
import hex
import pkix
import testing
import x509

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return bytes.new()
}

function make_name(cn: string) -> PkixName {
    let mutable name = pkix.name_new()
    name.common_name = cn
    name.organization = "X Test Org"
    name.country = "US"
    return name
}

function make_name_parts(cn: string, country: string, organization: string) -> PkixName {
    let mutable name = pkix.name_new()
    name.common_name = cn
    name.organization = organization
    name.country = country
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

function make_key_pair() -> (X509PrivateKey, X509PublicKey) {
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
    return (priv, pub)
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

function signed_cert_from(template: X509Certificate, parent: X509Certificate, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> X509Certificate {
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

function expect_verify_error_with(leaf: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, dns_name: string, now: string, label: string, wanted: string) {
    when x509.verify_chain(leaf, roots, intermediates, dns_name, now) is {
        Result.ok(value: _) => { testing.fail(label + ": invalid chain accepted") }
        Result.error(problem: e) => {
            testing.is_true(e.message.length() >= wanted.length(), label + ": error message length")
            testing.equal(e.message[from 0 until wanted.length()], wanted, label + ": error message")
        }
    }
}

function general_name(tag_byte: integer, text: string) -> Bytes {
    return x509.der_encode(tag_byte, bytes.from_string(text))
}

function general_name_raw(tag_byte: integer, raw: Bytes) -> Bytes {
    return x509.der_encode(tag_byte, raw)
}

function directory_name_general_name(name: PkixName) -> Bytes {
    let seq = x509.name_encode(name)
    when x509.der_node(seq, 0) is {
        Result.ok(value: node) => {
            let content = x509.der_content(node)
            return x509.der_encode(0xA4, content)
        }
        Result.error(problem: e) => { testing.fail("directory name encode: " + e.message) }
    }
    return bytes.new()
}

function der_integer_content(value: integer) -> Bytes {
    let encoded = x509.der_integer_encode(bigint_from_integer(value))
    when x509.der_node(encoded, 0) is {
        Result.ok(value: node) => { return x509.der_content(node) }
        Result.error(problem: e) => { testing.fail("integer encode: " + e.message) }
    }
    return bytes.new()
}

function subtree_from(general_name_bytes: Bytes) -> Bytes {
    return x509.der_sequence(general_name_bytes)
}

function subtree_with_minimum(general_name_bytes: Bytes, minimum: integer) -> Bytes {
    let body = bytes.new()
    bytes.append_bytes(body, general_name_bytes)
    bytes.append_bytes(body, x509.der_encode(0x80, der_integer_content(minimum)))
    return x509.der_sequence(body)
}

function subtree_with_maximum(general_name_bytes: Bytes, maximum: integer) -> Bytes {
    let body = bytes.new()
    bytes.append_bytes(body, general_name_bytes)
    bytes.append_bytes(body, x509.der_encode(0x81, der_integer_content(maximum)))
    return x509.der_sequence(body)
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

function nc_extension(permitted: [Bytes], excluded: [Bytes], critical: boolean) -> PkixExtension {
    let body = bytes.new()
    if permitted.length() > 0 then {
        bytes.append_bytes(body, section_bytes(0xA0, permitted))
    }
    if excluded.length() > 0 then {
        bytes.append_bytes(body, section_bytes(0xA1, excluded))
    }
    return PkixExtension(id: "2.5.29.30", critical: critical, value: x509.der_sequence(body))
}

function nc_extension_value(value: Bytes, critical: boolean) -> PkixExtension {
    return PkixExtension(id: "2.5.29.30", critical: critical, value: value)
}

function root_with_extensions(tpl: X509Certificate, exts: [PkixExtension], pub: X509PublicKey, priv: X509PrivateKey, label: string) -> X509Certificate {
    let mutable mutable_tpl = tpl
    mutable_tpl.extra_extensions = exts
    return root_cert_from(mutable_tpl, pub, priv, label)
}

function leaf_with_san(parent: X509Certificate, cn: string, serial: integer, dns_name: string, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> X509Certificate {
    let tpl = leaf_template(cn, serial, dns_name, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    return signed_cert_from(tpl, parent, pub, priv, label)
}

function leaf_with_email(parent: X509Certificate, cn: string, serial: integer, email: string, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> X509Certificate {
    let mutable tpl = base_template(cn, serial, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    let mutable emails: [string] = []
    emails.push(email)
    tpl.email_addresses = emails
    return signed_cert_from(tpl, parent, pub, priv, label)
}

function leaf_with_uri(parent: X509Certificate, cn: string, serial: integer, uri: string, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> X509Certificate {
    let mutable tpl = base_template(cn, serial, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    let mutable uris: [string] = []
    uris.push(uri)
    tpl.uris = uris
    return signed_cert_from(tpl, parent, pub, priv, label)
}

function leaf_with_ip(parent: X509Certificate, cn: string, serial: integer, ip: string, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> X509Certificate {
    let mutable tpl = base_template(cn, serial, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    let mutable ips: [string] = []
    ips.push(ip)
    tpl.ip_addresses = ips
    return signed_cert_from(tpl, parent, pub, priv, label)
}

function leaf_with_subject(parent: X509Certificate, subject: PkixName, serial: integer, pub: X509PublicKey, priv: X509PrivateKey, label: string) -> X509Certificate {
    let mutable tpl = base_template("unused", serial, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    tpl.subject = subject
    return signed_cert_from(tpl, parent, pub, priv, label)
}

function main() {
    let (root_priv, root_pub) = make_key_pair()
    let (other_priv, other_pub) = make_key_pair()
    let now = "2028-01-01T00:00:00Z"
    let empty_intermediates = x509.new_cert_pool()

    // ================================================= pure DNS/host/email/URI/IP helpers
    testing.is_true(x509.domain_constraint_match("example.test", "example.test"), "dns exact")
    testing.is_true(x509.domain_constraint_match("example.test", "www.example.test"), "dns subdomain")
    testing.is_true(x509.domain_constraint_match("EXAMPLE.TEST.", "WWW.Example.Test."), "dns case and dot")
    testing.is_true(x509.domain_constraint_match(".example.test", "a.example.test"), "dns leading dot subdomain")
    testing.is_true(x509.domain_constraint_match(".example.test", "a.b.example.test"), "dns leading dot deep")
    testing.is_false(x509.domain_constraint_match(".example.test", "example.test"), "dns leading dot apex")
    testing.is_false(x509.domain_constraint_match("example.test", "badexample.test"), "dns label boundary")
    testing.is_false(x509.domain_constraint_match("example.test", "example.test.evil"), "dns trailing label")
    testing.is_false(x509.domain_constraint_match("", "example.test"), "dns empty constraint")
    testing.is_false(x509.domain_constraint_match(".", "example.test"), "dns dot-only constraint")

    testing.is_true(x509.host_constraint_match("example.test", "EXAMPLE.TEST."), "host exact")
    testing.is_false(x509.host_constraint_match("example.test", "sub.example.test"), "host exact rejects subdomain")
    testing.is_true(x509.host_constraint_match(".example.test", "sub.example.test"), "host leading dot")
    testing.is_false(x509.host_constraint_match(".example.test", "example.test"), "host leading dot apex")
    testing.is_false(x509.host_constraint_match("", "example.test"), "host empty")

    testing.is_true(x509.email_constraint_match("root@example.test", "root@example.test"), "email mailbox exact")
    testing.is_true(x509.email_constraint_match("root@example.test", "root@EXAMPLE.TEST"), "email mailbox domain case")
    testing.is_false(x509.email_constraint_match("root@example.test", "Root@example.test"), "email mailbox local case")
    testing.is_false(x509.email_constraint_match("root@example.test", "other@example.test"), "email mailbox other local")
    testing.is_true(x509.email_constraint_match("example.test", "any@example.test"), "email host exact")
    testing.is_false(x509.email_constraint_match("example.test", "any@sub.example.test"), "email host rejects subdomain")
    testing.is_true(x509.email_constraint_match(".example.test", "any@sub.example.test"), "email domain subdomain")
    testing.is_false(x509.email_constraint_match(".example.test", "any@example.test"), "email domain apex")
    testing.is_false(x509.email_constraint_match("example.test", "not-an-email"), "email malformed value")
    testing.is_false(x509.email_constraint_match("@example.test", "a@example.test"), "email malformed constraint local")
    testing.is_false(x509.email_constraint_match("root@", "a@example.test"), "email malformed constraint domain")

    testing.equal(x509.uri_host("https://example.test/path"), "example.test", "uri host plain")
    testing.equal(x509.uri_host("https://user:pass@example.test:8443/path?x=1#f"), "example.test", "uri host userinfo port")
    testing.equal(x509.uri_host("spiffe://svc.example.test/workload"), "svc.example.test", "uri host spiffe")
    testing.equal(x509.uri_host("https://[2001:db8::1]:443/x"), "2001:db8::1", "uri host ipv6 bracket")
    testing.equal(x509.uri_host("https://example.test?x=1"), "example.test", "uri host query")
    testing.equal(x509.uri_host("https://example.test#frag"), "example.test", "uri host fragment")
    testing.equal(x509.uri_host("mailto:ops@example.test"), "", "uri host missing authority")
    testing.equal(x509.uri_host("https:///path"), "", "uri host empty authority")
    testing.equal(x509.uri_host("https://example.test:abc/"), "", "uri host bad port")
    testing.equal(x509.uri_host("1http://example.test/"), "", "uri host bad scheme")

    testing.is_true(x509.uri_host_valid("example.test"), "uri host valid fqdn")
    testing.is_true(x509.uri_host_valid("EXAMPLE.TEST."), "uri host valid trailing dot")
    testing.is_false(x509.uri_host_valid("192.0.2.1"), "uri host rejects ipv4")
    testing.is_false(x509.uri_host_valid("2001:db8::1"), "uri host rejects ipv6")
    testing.is_false(x509.uri_host_valid("localhost"), "uri host rejects single label")
    testing.is_false(x509.uri_host_valid("-bad.test"), "uri host rejects leading hyphen")
    testing.is_false(x509.uri_host_valid("bad-.test"), "uri host rejects trailing hyphen")
    testing.is_false(x509.uri_host_valid("bad..test"), "uri host rejects empty label")
    testing.is_false(x509.uri_host_valid(""), "uri host rejects empty")

    testing.is_true(x509.uri_constraint_match("example.test", "https://example.test/x"), "uri exact host")
    testing.is_false(x509.uri_constraint_match("example.test", "https://sub.example.test/x"), "uri exact rejects subdomain")
    testing.is_true(x509.uri_constraint_match(".example.test", "https://sub.example.test/x"), "uri leading dot")
    testing.is_true(x509.uri_constraint_match(".example.test", "https://a.b.example.test/x"), "uri leading dot deep")
    testing.is_false(x509.uri_constraint_match(".example.test", "https://example.test/x"), "uri leading dot apex")
    testing.is_false(x509.uri_constraint_match(".example.test", "mailto:ops@a.example.test"), "uri rejects no authority")
    testing.is_false(x509.uri_constraint_match(".example.test", "https://192.0.2.1/"), "uri rejects ip host")

    testing.is_true(x509.ip_constraint_match("192.0.2.5", "192.0.2.0/24"), "ipv4 contains")
    testing.is_false(x509.ip_constraint_match("192.0.3.5", "192.0.2.0/24"), "ipv4 outside")
    testing.is_true(x509.ip_constraint_match("2001:db8::1", "2001:db8::/32"), "ipv6 contains")
    testing.is_false(x509.ip_constraint_match("2001:db9::1", "2001:db8::/32"), "ipv6 outside")
    testing.is_false(x509.ip_constraint_match("192.0.2.5", "2001:db8::/32"), "ip family mismatch")
    testing.is_false(x509.ip_constraint_match("10.1.2.3", "not-a-prefix"), "ip invalid prefix")
    testing.is_false(x509.ip_constraint_match("10.1.2.3", "10.0.0.0/33"), "ip prefix out of range")
    testing.is_false(x509.ip_constraint_match("10.1.2.3%eth0", "10.0.0.0/8"), "ip zone rejected")

    testing.equal(x509.format_ip_constraint(from_hex("0a000000ff000000")), "10.0.0.0/8", "format ipv4 constraint")
    testing.equal(x509.format_ip_constraint(from_hex("0a010203ff000000")), "10.0.0.0/8", "format ipv4 masks host bits")
    testing.equal(x509.format_ip_constraint(from_hex("c0000200ffffff00")), "192.0.2.0/24", "format ipv4 /24")
    testing.equal(x509.format_ip_constraint(from_hex("0a000000ff00ff00")), "", "format ipv4 non-contiguous mask")
    testing.equal(x509.format_ip_constraint(from_hex("0a000000")), "", "format ipv4 wrong length")
    testing.equal(x509.format_ip_constraint(from_hex("20010db8000000000000000000000000ffffffff000000000000000000000000")), "2001:db8::/32", "format ipv6 /32")
    testing.equal(x509.format_ip_constraint(from_hex("20010db8000000000000000000000000ffffffff00000000000000000000ff00")), "", "format ipv6 non-contiguous mask")
    testing.equal(x509.format_ip_constraint(from_hex("20010db8000000000000000000000000ffffffff00000000000000000000000000")), "", "format ipv6 wrong length")

    // ================================================= empty / malformed name constraints
    let empty_nc_root = root_cert_from(ca_template("Empty NC Root", 1, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), root_pub, root_priv, "empty nc root")
    testing.is_false(empty_nc_root.name_constraints_invalid, "empty nc root valid")
    let empty_nc_leaf = leaf_with_san(empty_nc_root, "anything", 2, "anything.invalid", root_pub, root_priv, "empty nc leaf")
    expect_verify_ok(empty_nc_leaf, pool_with(empty_nc_root), empty_intermediates, "anything.invalid", now, "no name constraints accepts any name")

    let invalid_empty_seq = nc_extension_value(x509.der_sequence(bytes.new()), true)
    let invalid_empty_seq_root = root_with_extensions(ca_template("Empty Seq Root", 3, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), [invalid_empty_seq], root_pub, root_priv, "empty seq root")
    testing.is_true(invalid_empty_seq_root.name_constraints_invalid, "empty name constraints marked invalid")
    let empty_seq_leaf = leaf_with_san(invalid_empty_seq_root, "leaf", 4, "leaf.example.test", root_pub, root_priv, "empty seq leaf")
    expect_verify_error_with(empty_seq_leaf, pool_with(invalid_empty_seq_root), empty_intermediates, "", now, "empty name constraints rejected", "x509: invalid name constraints extension")

    let invalid_empty_section = nc_extension_value(x509.der_sequence(x509.der_encode(0xA0, bytes.new())), true)
    let invalid_empty_section_root = root_with_extensions(ca_template("Empty Section Root", 5, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), [invalid_empty_section], root_pub, root_priv, "empty section root")
    testing.is_true(invalid_empty_section_root.name_constraints_invalid, "empty name constraint section marked invalid")

    let invalid_outer = nc_extension_value(x509.der_null(), true)
    let invalid_outer_root = root_with_extensions(ca_template("Bad Outer Root", 6, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), [invalid_outer], root_pub, root_priv, "bad outer root")
    testing.is_true(invalid_outer_root.name_constraints_invalid, "non-sequence name constraints invalid")

    let registered_id = general_name_raw(0x88, x509.der_oid_encode("1.2.3"))
    let invalid_gn_ext = nc_extension([subtree_from(registered_id)], [], true)
    let invalid_gn_root = root_with_extensions(ca_template("Bad GeneralName Root", 7, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), [invalid_gn_ext], root_pub, root_priv, "bad general name root")
    testing.is_true(invalid_gn_root.name_constraints_invalid, "unsupported general name invalid")

    // minimum 0 is accepted; minimum 1 and maximum present are rejected (degree fields).
    let min_zero_subtree = subtree_with_minimum(general_name(0x82, ".example.test"), 0)
    let min_zero_root = root_with_extensions(ca_template("Min Zero Root", 8, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), [nc_extension([min_zero_subtree], [], true)], root_pub, root_priv, "min zero root")
    testing.is_false(min_zero_root.name_constraints_invalid, "minimum zero accepted")
    let min_zero_leaf = leaf_with_san(min_zero_root, "good", 9, "good.example.test", root_pub, root_priv, "min zero leaf")
    expect_verify_ok(min_zero_leaf, pool_with(min_zero_root), empty_intermediates, "", now, "minimum zero constraint works")

    let min_one_root = root_with_extensions(ca_template("Min One Root", 10, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), [nc_extension([subtree_with_minimum(general_name(0x82, ".example.test"), 1)], [], true)], root_pub, root_priv, "min one root")
    testing.is_true(min_one_root.name_constraints_invalid, "minimum one rejected")
    let max_root = root_with_extensions(ca_template("Max Root", 11, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), [nc_extension([subtree_with_maximum(general_name(0x82, ".example.test"), 0)], [], true)], root_pub, root_priv, "max root")
    testing.is_true(max_root.name_constraints_invalid, "maximum field rejected")

    let invalid_len_ext = nc_extension([subtree_from(general_name_raw(0x87, from_hex("0a000000")))], [], true)
    let invalid_len_root = root_with_extensions(ca_template("Bad IP Length Root", 12, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), [invalid_len_ext], root_pub, root_priv, "bad ip length root")
    testing.is_true(invalid_len_root.name_constraints_invalid, "ip constraint wrong length invalid")
    let invalid_mask_ext = nc_extension([subtree_from(general_name_raw(0x87, from_hex("0a000000ff00ff00")))], [], true)
    let invalid_mask_root = root_with_extensions(ca_template("Bad IP Mask Root", 13, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), [invalid_mask_ext], root_pub, root_priv, "bad ip mask root")
    testing.is_true(invalid_mask_root.name_constraints_invalid, "ip constraint non-contiguous mask invalid")

    let invalid_dns_text = nc_extension([subtree_from(general_name(0x82, ""))], [], true)
    let invalid_dns_root = root_with_extensions(ca_template("Empty DNS Text Root", 14, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), [invalid_dns_text], root_pub, root_priv, "empty dns text root")
    testing.is_true(invalid_dns_root.name_constraints_invalid, "empty dns constraint invalid")

    // ================================================= DNS constraints (verify)
    let permitted_dns_root = root_with_extensions(
        ca_template("Permitted DNS Root", 20, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name(0x82, "example.test"))], [], true)],
        root_pub, root_priv, "permitted dns root")
    testing.equal(permitted_dns_root.permitted_dns_domains.length(), 1, "permitted dns count")
    testing.equal(permitted_dns_root.permitted_dns_domains[0], "example.test", "permitted dns value")
    testing.is_true(permitted_dns_root.permitted_dns_domains_critical, "permitted dns critical recorded")
    let dns_pool = pool_with(permitted_dns_root)
    expect_verify_ok(leaf_with_san(permitted_dns_root, "apex", 21, "example.test", root_pub, root_priv, "dns apex leaf"), dns_pool, empty_intermediates, "", now, "dns apex accepted")
    expect_verify_ok(leaf_with_san(permitted_dns_root, "sub", 22, "www.example.test", root_pub, root_priv, "dns sub leaf"), dns_pool, empty_intermediates, "", now, "dns subdomain accepted")
    expect_verify_error(leaf_with_san(permitted_dns_root, "bad", 23, "badexample.test", root_pub, root_priv, "dns bad leaf"), dns_pool, empty_intermediates, "", now, "dns label boundary rejected")

    let lead_dot_root = root_with_extensions(
        ca_template("Leading Dot DNS Root", 24, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name(0x82, ".example.test"))], [], true)],
        root_pub, root_priv, "leading dot dns root")
    let lead_dot_pool = pool_with(lead_dot_root)
    expect_verify_ok(leaf_with_san(lead_dot_root, "sub", 25, "a.b.example.test", root_pub, root_priv, "lead dot sub leaf"), lead_dot_pool, empty_intermediates, "", now, "leading dot subdomain accepted")
    expect_verify_error(leaf_with_san(lead_dot_root, "apex", 26, "example.test", root_pub, root_priv, "lead dot apex leaf"), lead_dot_pool, empty_intermediates, "", now, "leading dot apex rejected")

    let excluded_dns_root = root_with_extensions(
        ca_template("Excluded DNS Root", 27, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([], [subtree_from(general_name(0x82, ".bad.test"))], true)],
        root_pub, root_priv, "excluded dns root")
    let excluded_dns_pool = pool_with(excluded_dns_root)
    expect_verify_error(leaf_with_san(excluded_dns_root, "x", 28, "x.bad.test", root_pub, root_priv, "excluded dns leaf"), excluded_dns_pool, empty_intermediates, "", now, "excluded dns subdomain rejected")
    expect_verify_ok(leaf_with_san(excluded_dns_root, "apex", 29, "bad.test", root_pub, root_priv, "excluded dns apex leaf"), excluded_dns_pool, empty_intermediates, "", now, "excluded dns apex accepted")
    expect_verify_ok(leaf_with_san(excluded_dns_root, "ok", 30, "ok.other.test", root_pub, root_priv, "excluded dns other leaf"), excluded_dns_pool, empty_intermediates, "", now, "excluded dns other accepted")

    let combined_root = root_with_extensions(
        ca_template("Combined DNS Root", 31, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name(0x82, ".example.test"))], [subtree_from(general_name(0x82, ".blocked.example.test"))], true)],
        root_pub, root_priv, "combined dns root")
    let combined_pool = pool_with(combined_root)
    expect_verify_error(leaf_with_san(combined_root, "blocked", 32, "a.blocked.example.test", root_pub, root_priv, "blocked leaf"), combined_pool, empty_intermediates, "", now, "excluded wins over permitted")
    expect_verify_ok(leaf_with_san(combined_root, "ok", 33, "a.ok.example.test", root_pub, root_priv, "combined ok leaf"), combined_pool, empty_intermediates, "", now, "permitted non-excluded accepted")

    // Non-critical NameConstraints extension is still enforced and recorded.
    let noncritical_root = root_with_extensions(
        ca_template("Noncritical NC Root", 34, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name(0x82, ".example.test"))], [], false)],
        root_pub, root_priv, "noncritical nc root")
    testing.is_false(noncritical_root.permitted_dns_domains_critical, "noncritical nc flag false")
    let noncritical_pool = pool_with(noncritical_root)
    expect_verify_ok(leaf_with_san(noncritical_root, "ok", 35, "ok.example.test", root_pub, root_priv, "noncritical ok leaf"), noncritical_pool, empty_intermediates, "", now, "noncritical nc permitted accepted")
    expect_verify_error(leaf_with_san(noncritical_root, "bad", 36, "evil.test", root_pub, root_priv, "noncritical bad leaf"), noncritical_pool, empty_intermediates, "", now, "noncritical nc still enforced")

    // Unknown critical extension still rejected even with valid permitted name.
    let mutable unknown_critical_exts: [PkixExtension] = []
    unknown_critical_exts.push(nc_extension([subtree_from(general_name(0x82, ".example.test"))], [], true))
    unknown_critical_exts.push(PkixExtension(id: "1.2.3.4.5.6", critical: true, value: x509.der_null()))
    let unknown_crit_root = root_with_extensions(
        ca_template("Unknown Critical NC Root", 37, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        unknown_critical_exts, root_pub, root_priv, "unknown critical nc root")
    expect_verify_error(leaf_with_san(unknown_crit_root, "ok", 38, "ok.example.test", root_pub, root_priv, "unknown critical leaf"), pool_with(unknown_crit_root), empty_intermediates, "", now, "unknown critical extension rejected")

    // SAN fallback to CN only when no DNS SAN is present.
    let mutable cn_only_tpl = base_template("cn.example.test", 39, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    let cn_only_leaf = signed_cert_from(cn_only_tpl, empty_nc_root, root_pub, root_priv, "cn only leaf")
    expect_verify_ok(cn_only_leaf, pool_with(empty_nc_root), empty_intermediates, "cn.example.test", now, "cn fallback without san")
    expect_verify_error(cn_only_leaf, pool_with(empty_nc_root), empty_intermediates, "other.example.test", now, "cn fallback mismatch")
    let sanitized_leaf = leaf_with_san(empty_nc_root, "cn.example.test", 40, "san.example.test", root_pub, root_priv, "san precedence leaf")
    expect_verify_ok(sanitized_leaf, pool_with(empty_nc_root), empty_intermediates, "san.example.test", now, "san match")
    expect_verify_error(sanitized_leaf, pool_with(empty_nc_root), empty_intermediates, "cn.example.test", now, "cn ignored when dns san present")

    // No SAN at all under active DNS constraints is still rejected.
    let mutable no_san_tpl = base_template("no-san.example.test", 41, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    let no_san_leaf = signed_cert_from(no_san_tpl, permitted_dns_root, root_pub, root_priv, "no san leaf")
    expect_verify_error_with(no_san_leaf, dns_pool, empty_intermediates, "", now, "missing san under constraints rejected", "x509: issuer has name constraints but leaf doesn't have a SAN extension")

    // ================================================= email constraints
    let mailbox_root = root_with_extensions(
        ca_template("Mailbox Root", 50, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name(0x81, "Root@example.test"))], [], true)],
        root_pub, root_priv, "mailbox root")
    let mailbox_pool = pool_with(mailbox_root)
    expect_verify_ok(leaf_with_email(mailbox_root, "m1", 51, "Root@example.test", root_pub, root_priv, "mailbox exact leaf"), mailbox_pool, empty_intermediates, "", now, "mailbox exact accepted")
    expect_verify_ok(leaf_with_email(mailbox_root, "m2", 52, "Root@EXAMPLE.TEST", root_pub, root_priv, "mailbox domain case leaf"), mailbox_pool, empty_intermediates, "", now, "mailbox domain case accepted")
    expect_verify_error(leaf_with_email(mailbox_root, "m3", 53, "root@example.test", root_pub, root_priv, "mailbox local case leaf"), mailbox_pool, empty_intermediates, "", now, "mailbox local case rejected")

    let host_email_root = root_with_extensions(
        ca_template("Host Email Root", 54, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name(0x81, "example.test"))], [], true)],
        root_pub, root_priv, "host email root")
    let host_email_pool = pool_with(host_email_root)
    expect_verify_ok(leaf_with_email(host_email_root, "h1", 55, "a@example.test", root_pub, root_priv, "email host leaf"), host_email_pool, empty_intermediates, "", now, "email host exact accepted")
    expect_verify_error(leaf_with_email(host_email_root, "h2", 56, "a@sub.example.test", root_pub, root_priv, "email sub leaf"), host_email_pool, empty_intermediates, "", now, "email host subdomain rejected")

    let domain_email_root = root_with_extensions(
        ca_template("Domain Email Root", 57, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name(0x81, ".example.test"))], [], true)],
        root_pub, root_priv, "domain email root")
    let domain_email_pool = pool_with(domain_email_root)
    expect_verify_ok(leaf_with_email(domain_email_root, "d1", 58, "a@sub.example.test", root_pub, root_priv, "email domain sub leaf"), domain_email_pool, empty_intermediates, "", now, "email domain subdomain accepted")
    expect_verify_error(leaf_with_email(domain_email_root, "d2", 59, "a@example.test", root_pub, root_priv, "email domain apex leaf"), domain_email_pool, empty_intermediates, "", now, "email domain apex rejected")

    let excluded_mailbox_root = root_with_extensions(
        ca_template("Excluded Mailbox Root", 60, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([], [subtree_from(general_name(0x81, "ops@bad.test"))], true)],
        root_pub, root_priv, "excluded mailbox root")
    let excluded_mailbox_pool = pool_with(excluded_mailbox_root)
    expect_verify_error(leaf_with_email(excluded_mailbox_root, "e1", 61, "ops@bad.test", root_pub, root_priv, "excluded mailbox leaf"), excluded_mailbox_pool, empty_intermediates, "", now, "excluded mailbox rejected")
    expect_verify_ok(leaf_with_email(excluded_mailbox_root, "e2", 62, "other@bad.test", root_pub, root_priv, "other mailbox leaf"), excluded_mailbox_pool, empty_intermediates, "", now, "other mailbox accepted")

    // ================================================= URI constraints
    let uri_host_root = root_with_extensions(
        ca_template("URI Host Root", 70, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name(0x86, "example.test"))], [], true)],
        root_pub, root_priv, "uri host root")
    let uri_host_pool = pool_with(uri_host_root)
    expect_verify_ok(leaf_with_uri(uri_host_root, "u1", 71, "https://user:pass@example.test:8443/path", root_pub, root_priv, "uri userinfo leaf"), uri_host_pool, empty_intermediates, "", now, "uri userinfo exact host accepted")
    expect_verify_error(leaf_with_uri(uri_host_root, "u2", 72, "https://sub.example.test/path", root_pub, root_priv, "uri sub leaf"), uri_host_pool, empty_intermediates, "", now, "uri non-dot host rejects subdomain")

    let uri_domain_root = root_with_extensions(
        ca_template("URI Domain Root", 73, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name(0x86, ".example.test"))], [], true)],
        root_pub, root_priv, "uri domain root")
    let uri_domain_pool = pool_with(uri_domain_root)
    expect_verify_ok(leaf_with_uri(uri_domain_root, "u3", 74, "https://a.b.example.test/x", root_pub, root_priv, "uri domain leaf"), uri_domain_pool, empty_intermediates, "", now, "uri leading dot subdomain accepted")
    expect_verify_error(leaf_with_uri(uri_domain_root, "u4", 75, "https://example.test/x", root_pub, root_priv, "uri apex leaf"), uri_domain_pool, empty_intermediates, "", now, "uri leading dot apex rejected")

    let uri_excl_root = root_with_extensions(
        ca_template("URI Excluded Root", 76, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([], [subtree_from(general_name(0x86, ".bad.test"))], true)],
        root_pub, root_priv, "uri excluded root")
    let uri_excl_pool = pool_with(uri_excl_root)
    expect_verify_error(leaf_with_uri(uri_excl_root, "u5", 77, "https://x.bad.test/y", root_pub, root_priv, "uri excluded leaf"), uri_excl_pool, empty_intermediates, "", now, "excluded uri rejected")
    expect_verify_ok(leaf_with_uri(uri_excl_root, "u6", 78, "https://good.test/y", root_pub, root_priv, "uri other leaf"), uri_excl_pool, empty_intermediates, "", now, "other uri accepted")
    expect_verify_error(leaf_with_uri(uri_excl_root, "u7", 79, "mailto:ops@good.test", root_pub, root_priv, "uri no authority leaf"), uri_excl_pool, empty_intermediates, "", now, "uri without authority rejected under uri constraints")
    expect_verify_error(leaf_with_uri(uri_excl_root, "u8", 80, "https://192.0.2.1/", root_pub, root_priv, "uri ip host leaf"), uri_excl_pool, empty_intermediates, "", now, "uri ip host rejected under uri constraints")
    expect_verify_error(leaf_with_uri(uri_excl_root, "u9", 81, "https://[2001:db8::1]/", root_pub, root_priv, "uri ipv6 host leaf"), uri_excl_pool, empty_intermediates, "", now, "uri ipv6 host rejected under uri constraints")

    // ================================================= IP constraints
    let ipv4_root = root_with_extensions(
        ca_template("IPv4 Root", 90, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name_raw(0x87, from_hex("c0000200ffffff00")))], [], true)],
        root_pub, root_priv, "ipv4 root")
    testing.equal(ipv4_root.permitted_ip_ranges[0], "192.0.2.0/24", "ipv4 parsed range")
    let ipv4_pool = pool_with(ipv4_root)
    expect_verify_ok(leaf_with_ip(ipv4_root, "ip1", 91, "192.0.2.44", root_pub, root_priv, "ipv4 in leaf"), ipv4_pool, empty_intermediates, "", now, "ipv4 in range accepted")
    expect_verify_error(leaf_with_ip(ipv4_root, "ip2", 92, "192.0.3.1", root_pub, root_priv, "ipv4 out leaf"), ipv4_pool, empty_intermediates, "", now, "ipv4 out of range rejected")
    expect_verify_error(leaf_with_ip(ipv4_root, "ip3", 93, "2001:db8::1", root_pub, root_priv, "ipv4 family leaf"), ipv4_pool, empty_intermediates, "", now, "ipv6 rejected by ipv4 permitted range")

    let ipv6_root = root_with_extensions(
        ca_template("IPv6 Root", 94, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name_raw(0x87, from_hex("20010db8000000000000000000000000ffffffff000000000000000000000000")))], [], true)],
        root_pub, root_priv, "ipv6 root")
    testing.equal(ipv6_root.permitted_ip_ranges[0], "2001:db8::/32", "ipv6 parsed range")
    let ipv6_pool = pool_with(ipv6_root)
    expect_verify_ok(leaf_with_ip(ipv6_root, "ip6a", 95, "2001:db8::1", root_pub, root_priv, "ipv6 in leaf"), ipv6_pool, empty_intermediates, "", now, "ipv6 in range accepted")
    expect_verify_error(leaf_with_ip(ipv6_root, "ip6b", 96, "2001:db9::1", root_pub, root_priv, "ipv6 out leaf"), ipv6_pool, empty_intermediates, "", now, "ipv6 out of range rejected")

    let ipv6_excl_root = root_with_extensions(
        ca_template("IPv6 Excluded Root", 97, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([], [subtree_from(general_name_raw(0x87, from_hex("20010db8000000000000000000000000ffffffff000000000000000000000000")))], true)],
        root_pub, root_priv, "ipv6 excluded root")
    let ipv6_excl_pool = pool_with(ipv6_excl_root)
    expect_verify_error(leaf_with_ip(ipv6_excl_root, "ip6c", 98, "2001:db8::1", root_pub, root_priv, "ipv6 excluded leaf"), ipv6_excl_pool, empty_intermediates, "", now, "excluded ipv6 rejected")
    expect_verify_ok(leaf_with_ip(ipv6_excl_root, "ip6d", 99, "2001:db9::1", root_pub, root_priv, "ipv6 other leaf"), ipv6_excl_pool, empty_intermediates, "", now, "excluded ipv6 other accepted")

    let host_bits_root = root_with_extensions(
        ca_template("Host Bits Mask Root", 100, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name_raw(0x87, from_hex("0a010203ff000000")))], [], true)],
        root_pub, root_priv, "host bits root")
    testing.equal(host_bits_root.permitted_ip_ranges[0], "10.0.0.0/8", "host bits masked range")
    expect_verify_ok(leaf_with_ip(host_bits_root, "ip4", 101, "10.9.8.7", root_pub, root_priv, "host bits in leaf"), pool_with(host_bits_root), empty_intermediates, "", now, "masked ip range accepts host bits address")
    expect_verify_error(leaf_with_ip(host_bits_root, "ip4b", 144, "11.0.0.1", root_pub, root_priv, "host bits out leaf"), pool_with(host_bits_root), empty_intermediates, "", now, "masked ip range rejects outside")
    let invalid_ip_pool = pool_with(invalid_mask_root)
    expect_verify_error(leaf_with_ip(invalid_mask_root, "badmask", 102, "10.1.2.3", root_pub, root_priv, "bad mask leaf"), invalid_ip_pool, empty_intermediates, "", now, "invalid cidr constraint rejected")

    // ================================================= directoryName constraints
    let dn_constraint = make_name_parts("", "US", "X Test Org")
    let dn_root = root_with_extensions(
        ca_template("Directory Root", 110, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(directory_name_general_name(dn_constraint))], [], true)],
        root_pub, root_priv, "directory root")
    testing.equal(dn_root.permitted_directory_names.length(), 1, "directory constraint parsed")
    let dn_pool = pool_with(dn_root)
    let dn_ok_leaf = leaf_with_san(dn_root, "dn-ok", 111, "", root_pub, root_priv, "dn ok leaf")
    expect_verify_ok(dn_ok_leaf, dn_pool, empty_intermediates, "", now, "directory subject matches without san")
    let dn_bad_leaf = leaf_with_subject(dn_root, make_name_parts("dn-bad", "US", "Other Org"), 112, root_pub, root_priv, "dn bad leaf")
    expect_verify_error(dn_bad_leaf, dn_pool, empty_intermediates, "", now, "directory subject mismatch rejected")
    let dn_case_leaf = leaf_with_subject(dn_root, make_name_parts("dn-case", "us", "x test org"), 113, root_pub, root_priv, "dn case leaf")
    expect_verify_ok(dn_case_leaf, dn_pool, empty_intermediates, "", now, "directory subject case-insensitive match")

    let dn_excl_constraint = make_name_parts("Blocked", "", "")
    let dn_excl_root = root_with_extensions(
        ca_template("Directory Excluded Root", 114, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([], [subtree_from(directory_name_general_name(dn_excl_constraint))], true)],
        root_pub, root_priv, "directory excluded root")
    let dn_excl_pool = pool_with(dn_excl_root)
    let dn_blocked_leaf = leaf_with_subject(dn_excl_root, make_name_parts("Blocked", "US", "X Test Org"), 115, root_pub, root_priv, "dn blocked leaf")
    expect_verify_error(dn_blocked_leaf, dn_excl_pool, empty_intermediates, "", now, "excluded directory subject rejected")
    let dn_allowed_leaf = leaf_with_subject(dn_excl_root, make_name_parts("Allowed", "US", "X Test Org"), 116, root_pub, root_priv, "dn allowed leaf")
    expect_verify_ok(dn_allowed_leaf, dn_excl_pool, empty_intermediates, "", now, "excluded directory other accepted")

    testing.is_true(x509.name_equal(make_name_parts("A", "US", "Org"), make_name_parts("a", "us", "org")), "name equal case-insensitive")
    testing.is_false(x509.name_equal(make_name_parts("A", "US", "Org"), make_name_parts("B", "US", "Org")), "name equal cn mismatch")
    testing.is_true(x509.directory_name_matches(dn_constraint, make_name("leaf")), "directory helper subset")
    testing.is_false(x509.directory_name_matches(dn_constraint, make_name_parts("leaf", "CA", "X Test Org")), "directory helper country mismatch")

    // ================================================= self-issued pathLen exception
    let mutable self_root_tpl = ca_template("Self-Issued Root", 120, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    self_root_tpl.max_path_len = 0
    self_root_tpl.max_path_len_zero = true
    let self_root = root_cert_from(self_root_tpl, root_pub, root_priv, "self root")
    let self_inter_tpl = ca_template("Self-Issued Root", 121, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let self_inter = signed_cert_from(self_inter_tpl, self_root, other_pub, root_priv, "self-issued intermediate")
    testing.is_true(x509.certificate_self_issued(self_inter), "intermediate is self-issued")
    testing.is_true(x509.certificate_self_issued(self_root), "self-signed root is self-issued")
    let self_path_leaf = signed_cert_from(leaf_template("self-leaf", 122, "self.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"), self_inter, root_pub, other_priv, "self leaf")
    expect_verify_ok(self_path_leaf, pool_with(self_root), pool_with(self_inter), "self.example.test", now, "self-issued intermediate excluded from pathlen")

    let normal_inter = signed_cert_from(ca_template("Normal Inter", 123, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), self_root, other_pub, root_priv, "normal inter")
    testing.is_false(x509.certificate_self_issued(normal_inter), "normal intermediate not self-issued")
    let normal_leaf = signed_cert_from(leaf_template("normal-leaf", 124, "normal.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"), normal_inter, root_pub, other_priv, "normal leaf")
    expect_verify_error(normal_leaf, pool_with(self_root), pool_with(normal_inter), "normal.example.test", now, "normal intermediate counts toward pathlen")

    // Self-issued intermediate is exempt from upper CA name constraints, but a
    // self-issued leaf (final certificate) is not exempt.
    let self_nc_root = root_with_extensions(
        ca_template("Self NC Root", 125, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name(0x82, ".example.test"))], [], true)],
        root_pub, root_priv, "self nc root")
    let mutable self_nc_inter_tpl = ca_template("Self NC Root", 126, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let mutable inter_dns: [string] = []
    inter_dns.push("evil.other.test")
    self_nc_inter_tpl.dns_names = inter_dns
    let self_nc_inter = signed_cert_from(self_nc_inter_tpl, self_nc_root, other_pub, root_priv, "self nc intermediate")
    testing.is_true(x509.certificate_self_issued(self_nc_inter), "self nc intermediate is self-issued")
    let self_nc_leaf = signed_cert_from(leaf_template("self-nc-leaf", 127, "good.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"), self_nc_inter, root_pub, other_priv, "self nc leaf")
    expect_verify_ok(self_nc_leaf, pool_with(self_nc_root), pool_with(self_nc_inter), "", now, "self-issued intermediate skips name constraints")

    let mutable self_leaf_tpl = leaf_template("ignored", 128, "evil.other.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    self_leaf_tpl.subject = make_name("Self NC Root")
    let self_leaf = signed_cert_from(self_leaf_tpl, self_nc_root, other_pub, root_priv, "self-issued leaf")
    testing.is_true(x509.certificate_self_issued(self_leaf), "leaf is self-issued")
    expect_verify_error(self_leaf, pool_with(self_nc_root), empty_intermediates, "", now, "self-issued leaf still constrained")

    // ================================================= intermediate CA validity and constraint propagation
    let mid_root = root_with_extensions(
        ca_template("Constrained Root", 130, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"),
        [nc_extension([subtree_from(general_name(0x82, ".example.test"))], [], true)],
        root_pub, root_priv, "constrained root")
    let mid_inter = signed_cert_from(ca_template("Constrained Inter", 131, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z"), mid_root, other_pub, root_priv, "constrained inter")
    let mid_leaf_ok = signed_cert_from(leaf_template("mid-ok", 132, "a.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"), mid_inter, root_pub, other_priv, "mid ok leaf")
    expect_verify_ok(mid_leaf_ok, pool_with(mid_root), pool_with(mid_inter), "", now, "constrained root applies through intermediate")
    let mid_leaf_bad = signed_cert_from(leaf_template("mid-bad", 133, "evil.other.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"), mid_inter, root_pub, other_priv, "mid bad leaf")
    expect_verify_error(mid_leaf_bad, pool_with(mid_root), pool_with(mid_inter), "", now, "constrained root rejects through intermediate")

    let mutable not_ca_inter_tpl = base_template("Not CA Inter", 134, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let not_ca_inter = signed_cert_from(not_ca_inter_tpl, mid_root, other_pub, root_priv, "not ca inter")
    let not_ca_leaf = signed_cert_from(leaf_template("not-ca-leaf", 135, "a.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"), not_ca_inter, root_pub, other_priv, "not ca leaf")
    expect_verify_error(not_ca_leaf, pool_with(mid_root), pool_with(not_ca_inter), "", now, "intermediate without basic constraints rejected")

    let mutable no_sign_inter_tpl = ca_template("No Sign Inter", 136, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    no_sign_inter_tpl.key_usage = 1
    let no_sign_inter = signed_cert_from(no_sign_inter_tpl, mid_root, other_pub, root_priv, "no sign inter")
    let no_sign_leaf = signed_cert_from(leaf_template("no-sign-leaf", 137, "a.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"), no_sign_inter, root_pub, other_priv, "no sign leaf")
    expect_verify_error(no_sign_leaf, pool_with(mid_root), pool_with(no_sign_inter), "", now, "intermediate without keyCertSign rejected")

    let expired_inter = signed_cert_from(ca_template("Expired Inter", 138, "2025-01-01T00:00:00Z", "2026-01-01T00:00:00Z"), mid_root, other_pub, root_priv, "expired inter")
    let expired_leaf = signed_cert_from(leaf_template("expired-leaf", 139, "a.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"), expired_inter, root_pub, other_priv, "expired leaf")
    expect_verify_error(expired_leaf, pool_with(mid_root), pool_with(expired_inter), "", now, "expired intermediate rejected")

    let mutable ic_exts: [PkixExtension] = []
    ic_exts.push(nc_extension([subtree_from(general_name(0x82, ".sub.example.test"))], [], true))
    let ic_tpl = ca_template("Inter Constrained", 141, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    let mutable ic_tpl_mut = ic_tpl
    ic_tpl_mut.extra_extensions = ic_exts
    let ic_cert = signed_cert_from(ic_tpl_mut, empty_nc_root, other_pub, root_priv, "inter own nc")
    let ic_ok = signed_cert_from(leaf_template("ic-ok", 142, "a.sub.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"), ic_cert, root_pub, other_priv, "ic ok leaf")
    expect_verify_ok(ic_ok, pool_with(empty_nc_root), pool_with(ic_cert), "", now, "intermediate own constraint accepts")
    let ic_bad = signed_cert_from(leaf_template("ic-bad", 143, "a.other.example.test", "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z"), ic_cert, root_pub, other_priv, "ic bad leaf")
    expect_verify_error(ic_bad, pool_with(empty_nc_root), pool_with(ic_cert), "", now, "intermediate own constraint rejects")

        // DN canonicalization: case, whitespace and RDN order are normalized.
    testing.is_true(pkix.name_canonical_equal(make_name_parts("  Example  Corp ", "us", "X Test Org"),
        make_name_parts("example corp", "US", "x test org")), "pkix canonical equal ignores ASCII whitespace/case")
    testing.is_false(pkix.name_canonical_equal(make_name_parts("Example Corp", "US", "X Test Org"),
        make_name_parts("Other Corp", "US", "X Test Org")), "pkix canonical equal rejects value mismatch")
    testing.equal(pkix.canonical_value("  a\t\n b  "), "a b", "pkix canonical collapses ASCII whitespace")
    testing.equal(pkix.canonical_value("Straße"), "straße", "pkix canonical preserves non-ASCII")
    testing.is_true(x509.name_equal(make_name_parts("Example   Corp", "US", "X Test Org"),
        make_name_parts(" example corp ", "us", "x test org")), "x509 name equal canonical whitespace/case")
    let dn_ws_constraint = make_name_parts("Example   Corp", "US", "X Test Org")
    testing.is_true(x509.directory_name_matches(dn_ws_constraint, make_name_parts("example corp", "us", "x test org")),
        "directoryName matches canonical whitespace/case")
print("tls name constraints full ok")
}
