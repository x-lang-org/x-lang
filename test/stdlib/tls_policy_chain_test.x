import bigint
import bytes
import crypto
import pkix
import testing
import x509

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

function ca_template(cn: string, serial: integer) -> X509Certificate {
    let mutable tpl = base_template(cn, serial, "2025-01-01T00:00:00Z", "2035-01-01T00:00:00Z")
    tpl.is_ca = true
    tpl.basic_constraints_valid = true
    tpl.key_usage = 32 | 64
    return tpl
}

function leaf_template(cn: string, serial: integer, dns_name: string) -> X509Certificate {
    let mutable tpl = base_template(cn, serial, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    tpl.key_usage = 1
    if dns_name.length() > 0 then {
        let mutable names: [string] = []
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

function with_exts(template: X509Certificate, exts: [PkixExtension]) -> X509Certificate {
    let mutable tpl = template
    tpl.extra_extensions = exts
    return tpl
}

function with_exts2(template: X509Certificate, first: PkixExtension, second: PkixExtension) -> X509Certificate {
    let mutable list: [PkixExtension] = []
    list.push(first)
    list.push(second)
    return with_exts(template, list)
}

function with_eku(template: X509Certificate, usages: [integer], unknown: [string]) -> X509Certificate {
    let mutable tpl = template
    tpl.ext_key_usage = usages
    tpl.unknown_ext_key_usage = unknown
    return tpl
}

function pool_of(cert: X509Certificate) -> X509CertPool {
    let mutable pool = x509.new_cert_pool()
    x509.cert_pool_add_cert(pool, cert)
    return pool
}

function pool_of2(first: X509Certificate, second: X509Certificate) -> X509CertPool {
    let mutable pool = x509.new_cert_pool()
    x509.cert_pool_add_cert(pool, first)
    x509.cert_pool_add_cert(pool, second)
    return pool
}

function int_list1(a: integer) -> [integer] {
    let mutable out: [integer] = []
    out.push(a)
    return out
}

function int_list2(a: integer, b: integer) -> [integer] {
    let mutable out: [integer] = []
    out.push(a)
    out.push(b)
    return out
}

function str_list1(a: string) -> [string] {
    let mutable out: [string] = []
    out.push(a)
    return out
}

function str_list2(a: string, b: string) -> [string] {
    let mutable out: [string] = []
    out.push(a)
    out.push(b)
    return out
}

function ext_list1(a: PkixExtension) -> [PkixExtension] {
    let mutable out: [PkixExtension] = []
    out.push(a)
    return out
}

function oid_list(oids: [string]) -> [X509OID] {
    let mutable out: [X509OID] = []
    let mutable i = 0
    while i < oids.length() {
        out.push(X509OID(dotted: oids[i]))
        i += 1
    }
    return out
}

function der_int_content(value: integer) -> Bytes {
    let encoded = x509.der_integer_encode(bigint_from_integer(value))
    when x509.der_node(encoded, 0) is {
        Result.ok(value: node) => { return x509.der_content(node) }
        Result.error(problem: e) => { testing.fail("integer encode: " + e.message) }
    }
    return bytes.new()
}

function policies_extension(oids: [string], critical: boolean) -> PkixExtension {
    let body = bytes.new()
    let mutable i = 0
    while i < oids.length() {
        let info = bytes.new()
        bytes.append_bytes(info, x509.der_oid_encode(oids[i]))
        bytes.append_bytes(body, x509.der_sequence(info))
        i += 1
    }
    return PkixExtension(id: "2.5.29.32", critical: critical, value: x509.der_sequence(body))
}

function mapping_extension(issuer_oid: string, subject_oid: string, critical: boolean) -> PkixExtension {
    let item = bytes.new()
    bytes.append_bytes(item, x509.der_oid_encode(issuer_oid))
    bytes.append_bytes(item, x509.der_oid_encode(subject_oid))
    let body = x509.der_sequence(item)
    return PkixExtension(id: "2.5.29.33", critical: critical, value: x509.der_sequence(body))
}

function policy_constraints_extension(has_require: boolean, require_value: integer, has_inhibit: boolean, inhibit_value: integer, critical: boolean) -> PkixExtension {
    let body = bytes.new()
    if has_require then {
        bytes.append_bytes(body, x509.der_encode(0x80, der_int_content(require_value)))
    }
    if has_inhibit then {
        bytes.append_bytes(body, x509.der_encode(0x81, der_int_content(inhibit_value)))
    }
    return PkixExtension(id: "2.5.29.36", critical: critical, value: x509.der_sequence(body))
}

function policy_constraints_raw_extension(fields: [Bytes], critical: boolean) -> PkixExtension {
    let body = bytes.new()
    let mutable i = 0
    while i < fields.length() {
        bytes.append_bytes(body, fields[i])
        i += 1
    }
    return PkixExtension(id: "2.5.29.36", critical: critical, value: x509.der_sequence(body))
}

function inhibit_any_extension(value: integer, critical: boolean) -> PkixExtension {
    return PkixExtension(id: "2.5.29.54", critical: critical, value: x509.der_integer_encode(bigint_from_integer(value)))
}

function directory_name_content(name: PkixName) -> Bytes {
    let seq = x509.name_encode(name)
    when x509.der_node(seq, 0) is {
        Result.ok(value: node) => { return x509.der_content(node) }
        Result.error(problem: e) => { testing.fail("name encode: " + e.message) }
    }
    return bytes.new()
}

function directory_constraint_extension(name: PkixName, excluded: boolean) -> PkixExtension {
    let general = x509.der_encode(0xA4, directory_name_content(name))
    let subtree = x509.der_sequence(general)
    let mutable section = bytes.new()
    if excluded then {
        section = x509.der_encode(0xA1, subtree)
    } else {
        section = x509.der_encode(0xA0, subtree)
    }
    return PkixExtension(id: "2.5.29.30", critical: true, value: x509.der_sequence(section))
}

function verify_config(leaf: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, dns_name: string, now: string, usages: [integer], policies: [X509OID]) -> Result<unit, Error> {
    let mutable opts = x509.verify_options()
    opts.roots = roots
    opts.intermediates = intermediates
    opts.dns_name = dns_name
    opts.current_time = now
    opts.key_usages = usages
    opts.certificate_policies = policies
    return x509.certificate_verify_with_options(leaf, opts)
}

function expect_ok(leaf: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, dns_name: string, now: string, usages: [integer], policies: [X509OID], label: string) {
    when verify_config(leaf, roots, intermediates, dns_name, now, usages, policies) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function expect_err(leaf: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, dns_name: string, now: string, usages: [integer], policies: [X509OID], label: string) {
    when verify_config(leaf, roots, intermediates, dns_name, now, usages, policies) is {
        Result.ok(value: _) => { testing.fail(label + ": invalid chain accepted") }
        Result.error(problem: e) => { testing.is_true(e.message.length() > 0, label + ": error message") }
    }
}

function expect_err_prefix(leaf: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, dns_name: string, now: string, usages: [integer], policies: [X509OID], wanted: string, label: string) {
    when verify_config(leaf, roots, intermediates, dns_name, now, usages, policies) is {
        Result.ok(value: _) => { testing.fail(label + ": invalid chain accepted") }
        Result.error(problem: e) => {
            testing.is_true(e.message.length() >= wanted.length(), label + ": error message length")
            testing.equal(e.message[from 0 until wanted.length()], wanted, label + ": error message")
        }
    }
}

function expect_chain_ok(leaf: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, dns_name: string, now: string, label: string) {
    when x509.verify_chain(leaf, roots, intermediates, dns_name, now) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function expect_chain_err_prefix(leaf: X509Certificate, roots: X509CertPool, intermediates: X509CertPool, dns_name: string, now: string, wanted: string, label: string) {
    when x509.verify_chain(leaf, roots, intermediates, dns_name, now) is {
        Result.ok(value: _) => { testing.fail(label + ": invalid chain accepted") }
        Result.error(problem: e) => {
            testing.is_true(e.message.length() >= wanted.length(), label + ": error message length")
            testing.equal(e.message[from 0 until wanted.length()], wanted, label + ": error message")
        }
    }
}

function main() {
    let now = "2026-06-01T00:00:00Z"
    let (root_priv, root_pub) = make_key_pair()
    let (inter_priv, inter_pub) = make_key_pair()
    let (leaf_priv, leaf_pub) = make_key_pair()
    let (other_priv, other_pub) = make_key_pair()
    let empty_intermediates = x509.new_cert_pool()
    let mutable no_usages: [integer] = []
    let mutable no_policies: [X509OID] = []
    let mutable no_unknown_eku: [string] = []

    // ================================================= CA and leaf EKU enforcement
    let eku_root = root_cert_from(ca_template("EKU Root", 200), root_pub, root_priv, "eku root")
    let eku_roots = pool_of(eku_root)
    let server_usages = int_list1(x509.EXT_KEY_USAGE_SERVER_AUTH)
    let client_usages = int_list1(x509.EXT_KEY_USAGE_CLIENT_AUTH)
    let unknown_usages = str_list1("1.2.3.4.99")

    let leaf_server = signed_cert_from(
        with_eku(leaf_template("eku-server", 201, "server.eku.test"), server_usages, no_unknown_eku),
        eku_root, leaf_pub, root_priv, "eku server leaf")
    expect_ok(leaf_server, eku_roots, empty_intermediates, "server.eku.test", now, server_usages, no_policies, "leaf serverAuth accepts serverAuth")
    expect_err_prefix(leaf_server, eku_roots, empty_intermediates, "", now, client_usages, no_policies, "x509: certificate specifies an incompatible key usage", "leaf serverAuth rejects clientAuth")
    expect_chain_ok(leaf_server, eku_roots, empty_intermediates, "server.eku.test", now, "verify_chain ignores unrequested leaf EKU")

    let leaf_no_eku = signed_cert_from(leaf_template("eku-none", 202, "none.eku.test"), eku_root, leaf_pub, root_priv, "eku none leaf")
    expect_ok(leaf_no_eku, eku_roots, empty_intermediates, "", now, server_usages, no_policies, "absent EKU accepts serverAuth")
    expect_ok(leaf_no_eku, eku_roots, empty_intermediates, "", now, client_usages, no_policies, "absent EKU accepts clientAuth")

    let any_usages = int_list1(x509.EXT_KEY_USAGE_ANY)
    let leaf_any = signed_cert_from(
        with_eku(leaf_template("eku-any", 203, "any.eku.test"), any_usages, no_unknown_eku),
        eku_root, leaf_pub, root_priv, "eku any leaf")
    expect_ok(leaf_any, eku_roots, empty_intermediates, "", now, server_usages, no_policies, "anyEKU leaf accepts serverAuth")
    expect_ok(leaf_any, eku_roots, empty_intermediates, "", now, client_usages, no_policies, "anyEKU leaf accepts clientAuth")

    let leaf_unknown = signed_cert_from(
        with_eku(leaf_template("eku-unknown", 204, "unknown.eku.test"), no_usages, unknown_usages),
        eku_root, leaf_pub, root_priv, "eku unknown leaf")
    expect_err_prefix(leaf_unknown, eku_roots, empty_intermediates, "", now, server_usages, no_policies, "x509: certificate specifies an incompatible key usage", "unknown-only EKU rejects serverAuth")

    let both_usages = int_list2(x509.EXT_KEY_USAGE_SERVER_AUTH, x509.EXT_KEY_USAGE_CLIENT_AUTH)
    expect_err_prefix(leaf_server, eku_roots, empty_intermediates, "", now, both_usages, no_policies, "x509: certificate specifies an incompatible key usage", "multi-usage request requires all usages")
    let any_request = int_list1(x509.EXT_KEY_USAGE_ANY)
    expect_ok(leaf_server, eku_roots, empty_intermediates, "", now, any_request, no_policies, "any requested usage accepts leaf")

    // Intermediate CA EKU restricts the chain.
    let inter_server_tpl = with_eku(ca_template("EKU Server Inter", 210), server_usages, no_unknown_eku)
    let inter_server = signed_cert_from(inter_server_tpl, eku_root, inter_pub, root_priv, "eku server inter")
    let leaf_under_server = signed_cert_from(leaf_template("under-eku-server", 211, "under.eku.test"), inter_server, leaf_pub, inter_priv, "leaf under eku inter")
    expect_ok(leaf_under_server, eku_roots, pool_of(inter_server), "", now, server_usages, no_policies, "intermediate serverAuth accepts serverAuth")
    expect_err_prefix(leaf_under_server, eku_roots, pool_of(inter_server), "", now, client_usages, no_policies, "x509: a root or intermediate certificate is not authorized for an extended key usage", "intermediate serverAuth rejects clientAuth")

    let inter_any = signed_cert_from(
        with_eku(ca_template("EKU Any Inter", 212), any_usages, no_unknown_eku),
        eku_root, inter_pub, root_priv, "eku any inter")
    let leaf_under_any = signed_cert_from(leaf_template("under-eku-any", 213, "under-any.eku.test"), inter_any, leaf_pub, inter_priv, "leaf under any inter")
    expect_ok(leaf_under_any, eku_roots, pool_of(inter_any), "", now, server_usages, no_policies, "intermediate anyEKU accepts serverAuth")
    expect_ok(leaf_under_any, eku_roots, pool_of(inter_any), "", now, client_usages, no_policies, "intermediate anyEKU accepts clientAuth")

    let inter_unknown = signed_cert_from(
        with_eku(ca_template("EKU Unknown Inter", 214), no_usages, unknown_usages),
        eku_root, inter_pub, root_priv, "eku unknown inter")
    let leaf_under_unknown = signed_cert_from(leaf_template("under-eku-unknown", 215, "under-unknown.eku.test"), inter_unknown, leaf_pub, inter_priv, "leaf under unknown inter")
    expect_err_prefix(leaf_under_unknown, eku_roots, pool_of(inter_unknown), "", now, server_usages, no_policies, "x509: a root or intermediate certificate is not authorized for an extended key usage", "intermediate unknown-only EKU rejects serverAuth")

    let root_eku_client = root_cert_from(
        with_eku(ca_template("EKU Client Root", 216), client_usages, no_unknown_eku),
        root_pub, root_priv, "eku client root")
    let leaf_client_anchor = signed_cert_from(leaf_template("leaf-eku-anchor", 217, "anchor.eku.test"), root_eku_client, leaf_pub, root_priv, "leaf under client root")
    expect_ok(leaf_client_anchor, pool_of(root_eku_client), empty_intermediates, "", now, client_usages, no_policies, "trust anchor clientAuth accepts clientAuth")
    expect_err_prefix(leaf_client_anchor, pool_of(root_eku_client), empty_intermediates, "", now, server_usages, no_policies, "x509: a root or intermediate certificate is not authorized for an extended key usage", "trust anchor clientAuth rejects serverAuth")

    // ================================================= explicit policy processing
    let policy_a = "1.2.3.4.5"
    let policy_b = "1.2.3.4.6"
    let policy_c = "1.2.3.4.7"
    let any_policy = "2.5.29.32.0"

    let pol_root = root_cert_from(
        with_exts(ca_template("Policy Root", 300), ext_list1(policies_extension(str_list1(policy_a), false))),
        root_pub, root_priv, "policy root")
    let pol_roots = pool_of(pol_root)
    let leaf_pol_a = signed_cert_from(
        with_exts(leaf_template("policy-leaf-a", 301, "a.policy.test"), ext_list1(policies_extension(str_list1(policy_a), false))),
        pol_root, leaf_pub, root_priv, "policy leaf a")
    expect_ok(leaf_pol_a, pol_roots, empty_intermediates, "", now, no_usages, oid_list(str_list1(policy_a)), "explicit policy A accepted")
    expect_err_prefix(leaf_pol_a, pol_roots, empty_intermediates, "", now, no_usages, oid_list(str_list1(policy_b)), "x509: certificate policies do not satisfy policy constraints", "requested policy B rejected")

    let leaf_pol_b = signed_cert_from(
        with_exts(leaf_template("policy-leaf-b", 302, "b.policy.test"), ext_list1(policies_extension(str_list1(policy_b), false))),
        pol_root, leaf_pub, root_priv, "policy leaf b")
    expect_err_prefix(leaf_pol_b, pol_roots, empty_intermediates, "", now, no_usages, oid_list(str_list1(policy_a)), "x509: certificate policies do not satisfy policy constraints", "mismatched leaf policy rejected")

    let leaf_no_policy = signed_cert_from(leaf_template("policy-leaf-none", 303, "none.policy.test"), pol_root, leaf_pub, root_priv, "policy leaf none")
    expect_err_prefix(leaf_no_policy, pol_roots, empty_intermediates, "", now, no_usages, oid_list(str_list1(policy_a)), "x509: certificate does not contain a certificate policies extension", "missing leaf policy extension rejected")
    expect_ok(leaf_no_policy, pol_roots, empty_intermediates, "", now, no_usages, no_policies, "no requested policy accepts policy-less leaf")

    // Trust anchor without certificatePolicies still permits a leaf policy.
    let plain_root = root_cert_from(ca_template("Plain Anchor", 304), root_pub, root_priv, "plain anchor")
    let leaf_plain_a = signed_cert_from(
        with_exts(leaf_template("plain-leaf-a", 305, "plain.policy.test"), ext_list1(policies_extension(str_list1(policy_a), false))),
        plain_root, leaf_pub, root_priv, "plain leaf a")
    expect_ok(leaf_plain_a, pool_of(plain_root), empty_intermediates, "", now, no_usages, oid_list(str_list1(policy_a)), "trust anchor without policies accepts requested leaf policy")

    // anyPolicy in the leaf satisfies a requested concrete policy.
    let leaf_any_policy = signed_cert_from(
        with_exts(leaf_template("policy-leaf-any", 306, "any.policy.test"), ext_list1(policies_extension(str_list1(any_policy), false))),
        pol_root, leaf_pub, root_priv, "policy leaf any")
    expect_ok(leaf_any_policy, pol_roots, empty_intermediates, "", now, no_usages, oid_list(str_list1(policy_a)), "leaf anyPolicy satisfies requested policy")
    expect_err_prefix(leaf_any_policy, pol_roots, empty_intermediates, "", now, no_usages, oid_list(str_list1(policy_b)), "x509: certificate policies do not satisfy policy constraints", "leaf anyPolicy cannot satisfy policy absent from root")

    // ================================================= inhibitAnyPolicy and self-issued skip counts
    let inh_root = root_cert_from(
        with_exts2(
            ca_template("Inhibit Root", 310),
            policies_extension(str_list1(policy_a), false),
            inhibit_any_extension(0, false)),
        root_pub, root_priv, "inhibit root")
    let inh_roots = pool_of(inh_root)
    let inh_leaf_any = signed_cert_from(
        with_exts(leaf_template("inhibit-leaf-any", 311, "any.inhibit.test"), ext_list1(policies_extension(str_list1(any_policy), false))),
        inh_root, leaf_pub, root_priv, "inhibit leaf any")
    expect_err_prefix(inh_leaf_any, inh_roots, empty_intermediates, "", now, no_usages, oid_list(str_list1(policy_a)), "x509: certificate policies do not satisfy policy constraints", "inhibitAnyPolicy 0 rejects leaf anyPolicy")
    let inh_leaf_a = signed_cert_from(
        with_exts(leaf_template("inhibit-leaf-a", 312, "a.inhibit.test"), ext_list1(policies_extension(str_list1(policy_a), false))),
        inh_root, leaf_pub, root_priv, "inhibit leaf a")
    expect_ok(inh_leaf_a, inh_roots, empty_intermediates, "", now, no_usages, oid_list(str_list1(policy_a)), "inhibitAnyPolicy 0 accepts explicit leaf policy")

    // inhibitAnyPolicy=1 permits anyPolicy in the leaf unless a non-self-issued
    // intermediate consumes the skip counter.
    let inh1_root = root_cert_from(
        with_exts2(
            ca_template("Inhibit One Root", 313),
            policies_extension(str_list1(policy_a), false),
            inhibit_any_extension(1, false)),
        root_pub, root_priv, "inhibit one root")
    let inh1_inter_tpl = with_exts(ca_template("Inhibit One Inter", 314), ext_list1(policies_extension(str_list1(policy_a), false)))
    let inh1_inter = signed_cert_from(inh1_inter_tpl, inh1_root, inter_pub, root_priv, "inhibit one inter")
    let inh1_leaf = signed_cert_from(
        with_exts(leaf_template("inhibit-one-leaf", 315, "one.inhibit.test"), ext_list1(policies_extension(str_list1(any_policy), false))),
        inh1_inter, leaf_pub, inter_priv, "inhibit one leaf")
    expect_err_prefix(inh1_leaf, pool_of(inh1_root), pool_of(inh1_inter), "", now, no_usages, oid_list(str_list1(policy_a)), "x509: certificate policies do not satisfy policy constraints", "normal intermediate consumes inhibitAnyPolicy skip")

    let inh1_self_tpl = with_exts(ca_template("Inhibit One Root", 316), ext_list1(policies_extension(str_list1(policy_a), false)))
    let inh1_self = signed_cert_from(inh1_self_tpl, inh1_root, inter_pub, root_priv, "inhibit one self-issued inter")
    testing.is_true(x509.certificate_self_issued(inh1_self), "inhibit one self-issued intermediate")
    let inh1_self_leaf = signed_cert_from(
        with_exts(leaf_template("inhibit-self-leaf", 317, "self.inhibit.test"), ext_list1(policies_extension(str_list1(any_policy), false))),
        inh1_self, leaf_pub, inter_priv, "inhibit self leaf")
    expect_ok(inh1_self_leaf, pool_of(inh1_root), pool_of(inh1_self), "", now, no_usages, oid_list(str_list1(policy_a)), "self-issued intermediate does not consume inhibitAnyPolicy skip")

    // ================================================= policyConstraints and self-issued handling
    let req_root = root_cert_from(
        with_exts(
            ca_template("Require Root", 320),
            ext_list1(policy_constraints_extension(true, 0, false, 0, false))),
        root_pub, root_priv, "require root")
    let req_roots = pool_of(req_root)
    let req_leaf_none = signed_cert_from(leaf_template("require-leaf-none", 327, "none.req.policy.test"), req_root, leaf_pub, root_priv, "require leaf none")
    expect_err_prefix(req_leaf_none, req_roots, empty_intermediates, "", now, no_usages, no_policies, "x509: certificate does not contain a certificate policies extension", "requireExplicitPolicy 0 rejects policy-less leaf")
    let req_leaf = signed_cert_from(
        with_exts(leaf_template("require-leaf", 321, "req.policy.test"), ext_list1(policies_extension(str_list1(policy_a), false))),
        req_root, leaf_pub, root_priv, "require leaf")
    expect_ok(req_leaf, req_roots, empty_intermediates, "", now, no_usages, no_policies, "requireExplicitPolicy 0 accepts explicit leaf policy")
    expect_err_prefix(req_leaf, req_roots, empty_intermediates, "", now, no_usages, oid_list(str_list1(policy_b)), "x509: certificate policies do not satisfy policy constraints", "requireExplicitPolicy 0 rejects wrong requested policy")

    // requireExplicitPolicy=2: self-issued intermediates do not decrement the
    // explicit-policy counter; a normal intermediate does.
    let skip_root = root_cert_from(
        with_exts(
            ca_template("Explicit Skip Root", 322),
            ext_list1(policy_constraints_extension(true, 2, false, 0, false))),
        root_pub, root_priv, "explicit skip root")
    let skip_self = signed_cert_from(ca_template("Explicit Skip Root", 323), skip_root, inter_pub, root_priv, "explicit skip self-issued inter")
    testing.is_true(x509.certificate_self_issued(skip_self), "explicit skip self-issued intermediate")
    let skip_self_leaf = signed_cert_from(leaf_template("explicit-self-leaf", 324, "self.explicit.test"), skip_self, leaf_pub, inter_priv, "explicit self leaf")
    expect_ok(skip_self_leaf, pool_of(skip_root), pool_of(skip_self), "", now, no_usages, no_policies, "self-issued intermediate preserves explicit policy skip count")

    let skip_normal = signed_cert_from(ca_template("Explicit Skip Inter", 325), skip_root, inter_pub, root_priv, "explicit skip normal inter")
    let skip_normal_leaf = signed_cert_from(leaf_template("explicit-normal-leaf", 326, "normal.explicit.test"), skip_normal, leaf_pub, inter_priv, "explicit normal leaf")
    expect_err_prefix(skip_normal_leaf, pool_of(skip_root), pool_of(skip_normal), "", now, no_usages, no_policies, "x509: certificate policies do not satisfy policy constraints", "normal intermediate consumes explicit policy skip count")

    // ================================================= policyMappings and inhibitPolicyMapping
    let map_root = root_cert_from(
        with_exts(ca_template("Mapping Root", 330), ext_list1(policies_extension(str_list1(policy_a), false))),
        root_pub, root_priv, "mapping root")
    let map_inter = signed_cert_from(
        with_exts2(
            ca_template("Mapping Inter", 331),
            policies_extension(str_list1(policy_a), false),
            mapping_extension(policy_a, policy_b, false)),
        map_root, inter_pub, root_priv, "mapping inter")
    let map_leaf = signed_cert_from(
        with_exts(leaf_template("mapping-leaf", 332, "map.policy.test"), ext_list1(policies_extension(str_list1(policy_b), false))),
        map_inter, leaf_pub, inter_priv, "mapping leaf")
    expect_ok(map_leaf, pool_of(map_root), pool_of(map_inter), "", now, no_usages, oid_list(str_list1(policy_a)), "policy mapping A->B satisfies requested A")
    expect_err_prefix(map_leaf, pool_of(map_root), pool_of(map_inter), "", now, no_usages, oid_list(str_list1(policy_b)), "x509: certificate policies do not satisfy policy constraints", "policy mapping is directional")

    let inh_map_root = root_cert_from(
        with_exts2(
            ca_template("Inhibit Mapping Root", 333),
            policies_extension(str_list1(policy_a), false),
            policy_constraints_extension(false, 0, true, 0, false)),
        root_pub, root_priv, "inhibit mapping root")
    let inh_map_inter = signed_cert_from(
        with_exts2(
            ca_template("Inhibit Mapping Inter", 334),
            policies_extension(str_list1(policy_a), false),
            mapping_extension(policy_a, policy_b, false)),
        inh_map_root, inter_pub, root_priv, "inhibit mapping inter")
    let inh_map_leaf = signed_cert_from(
        with_exts(leaf_template("inhibit-map-leaf", 335, "map.inhibit.test"), ext_list1(policies_extension(str_list1(policy_b), false))),
        inh_map_inter, leaf_pub, inter_priv, "inhibit mapping leaf")
    expect_err_prefix(inh_map_leaf, pool_of(inh_map_root), pool_of(inh_map_inter), "", now, no_usages, oid_list(str_list1(policy_a)), "x509: certificate policies do not satisfy policy constraints", "inhibitPolicyMapping 0 disables mapping")

    let map2_root = root_cert_from(
        with_exts(ca_template("Mapping Chain Root", 336), ext_list1(policies_extension(str_list1(policy_a), false))),
        root_pub, root_priv, "mapping chain root")
    let map2_inter1 = signed_cert_from(
        with_exts2(
            ca_template("Mapping Chain Inter1", 337),
            policies_extension(str_list1(policy_a), false),
            mapping_extension(policy_a, policy_b, false)),
        map2_root, inter_pub, root_priv, "mapping chain inter1")
    let map2_inter2 = signed_cert_from(
        with_exts2(
            ca_template("Mapping Chain Inter2", 338),
            policies_extension(str_list1(policy_b), false),
            mapping_extension(policy_b, policy_c, false)),
        map2_inter1, inter_pub, inter_priv, "mapping chain inter2")
    let map2_leaf = signed_cert_from(
        with_exts(leaf_template("mapping-chain-leaf", 339, "map2.policy.test"), ext_list1(policies_extension(str_list1(policy_c), false))),
        map2_inter2, leaf_pub, inter_priv, "mapping chain leaf")
    expect_ok(map2_leaf, pool_of(map2_root), pool_of2(map2_inter1, map2_inter2), "", now, no_usages, oid_list(str_list1(policy_a)), "chained A->B->C policy mapping")

    // ================================================= malformed critical policy extensions
    let bad_policies_root = root_cert_from(ca_template("Bad Policy Root", 340), root_pub, root_priv, "bad policy root")
    let bad_policies_leaf = signed_cert_from(
        with_exts(leaf_template("bad-policy-leaf", 341, "bad.policy.test"), ext_list1(PkixExtension(id: "2.5.29.32", critical: true, value: x509.der_sequence(bytes.new())))),
        bad_policies_root, leaf_pub, root_priv, "bad policy leaf")
    testing.equal(bad_policies_leaf.unhandled_critical_extensions.length(), 1, "empty certificatePolicies marked unhandled")
    testing.equal(bad_policies_leaf.unhandled_critical_extensions[0], "2.5.29.32", "empty certificatePolicies oid")
    expect_chain_err_prefix(bad_policies_leaf, pool_of(bad_policies_root), empty_intermediates, "", now, "x509: unhandled critical extension", "empty critical certificatePolicies rejected")

    let bad_mapping_leaf = signed_cert_from(
        with_exts(leaf_template("bad-map-leaf", 342, "bad.map.test"), ext_list1(mapping_extension(policy_a, any_policy, true))),
        bad_policies_root, leaf_pub, root_priv, "bad mapping leaf")
    testing.equal(bad_mapping_leaf.unhandled_critical_extensions.length(), 1, "anyPolicy mapping marked unhandled")
    expect_chain_err_prefix(bad_mapping_leaf, pool_of(bad_policies_root), empty_intermediates, "", now, "x509: unhandled critical extension", "anyPolicy policyMapping rejected")

    let unknown_tag_fields = ext_list1(x509.der_encode(0x82, der_int_content(0)))
    let bad_pc_leaf = signed_cert_from(
        with_exts(leaf_template("bad-pc-leaf", 343, "bad.pc.test"), ext_list1(policy_constraints_raw_extension(unknown_tag_fields, true))),
        bad_policies_root, leaf_pub, root_priv, "bad policy constraints leaf")
    testing.equal(bad_pc_leaf.unhandled_critical_extensions.length(), 1, "unknown policyConstraints tag marked unhandled")
    expect_chain_err_prefix(bad_pc_leaf, pool_of(bad_policies_root), empty_intermediates, "", now, "x509: unhandled critical extension", "unknown policyConstraints field rejected")

    let negative_fields = ext_list1(x509.der_encode(0x80, bytes.from_string("\x80")))
    let bad_pc_neg_leaf = signed_cert_from(
        with_exts(leaf_template("bad-pc-neg-leaf", 344, "bad.pcneg.test"), ext_list1(policy_constraints_raw_extension(negative_fields, true))),
        bad_policies_root, leaf_pub, root_priv, "bad negative policy constraints leaf")
    testing.equal(bad_pc_neg_leaf.unhandled_critical_extensions.length(), 1, "negative policyConstraints marked unhandled")
    expect_chain_err_prefix(bad_pc_neg_leaf, pool_of(bad_policies_root), empty_intermediates, "", now, "x509: unhandled critical extension", "negative policyConstraints rejected")

    let bad_any_leaf = signed_cert_from(
        with_exts(leaf_template("bad-any-leaf", 345, "bad.any.test"), ext_list1(PkixExtension(id: "2.5.29.54", critical: true, value: x509.der_encode(2, bytes.from_string("\x80"))))),
        bad_policies_root, leaf_pub, root_priv, "bad inhibitAnyPolicy leaf")
    testing.equal(bad_any_leaf.unhandled_critical_extensions.length(), 1, "negative inhibitAnyPolicy marked unhandled")
    expect_chain_err_prefix(bad_any_leaf, pool_of(bad_policies_root), empty_intermediates, "", now, "x509: unhandled critical extension", "negative inhibitAnyPolicy rejected")

    let noncritical_bad_pc_leaf = signed_cert_from(
        with_exts(leaf_template("noncrit-pc-leaf", 346, "noncrit.pc.test"), ext_list1(policy_constraints_raw_extension(unknown_tag_fields, false))),
        bad_policies_root, leaf_pub, root_priv, "noncritical bad policy constraints leaf")
    testing.equal(noncritical_bad_pc_leaf.unhandled_critical_extensions.length(), 0, "non-critical malformed policyConstraints ignored")
    expect_chain_ok(noncritical_bad_pc_leaf, pool_of(bad_policies_root), empty_intermediates, "", now, "non-critical malformed policyConstraints does not reject chain")

    // ================================================= alternate chain backtracking
    // Two intermediate certificates share subject and key; the first has
    // pathLenConstraint=0 and fails with a leaf below, the second succeeds.
    let alt_root = root_cert_from(ca_template("Alt Root", 400), root_pub, root_priv, "alt root")
    let alt_roots = pool_of(alt_root)
    let mutable bad_inter_tpl = ca_template("Alt Inter", 401)
    bad_inter_tpl.max_path_len = 0
    bad_inter_tpl.max_path_len_zero = true
    let alt_inter_bad = signed_cert_from(bad_inter_tpl, alt_root, inter_pub, root_priv, "alt bad inter")
    let alt_inter_good = signed_cert_from(ca_template("Alt Inter", 402), alt_root, inter_pub, root_priv, "alt good inter")
    let alt_leaf = signed_cert_from(leaf_template("alt-leaf", 403, "alt.chain.test"), alt_inter_good, leaf_pub, inter_priv, "alt leaf")
    expect_ok(alt_leaf, alt_roots, pool_of2(alt_inter_good, alt_inter_bad), "", now, no_usages, no_policies, "backtracks from invalid intermediate listed last")
    expect_ok(alt_leaf, alt_roots, pool_of2(alt_inter_bad, alt_inter_good), "", now, no_usages, no_policies, "backtracks from invalid intermediate listed first")

    // Dead-end intermediate signed by an untrusted root, same subject/key.
    let dead_root = root_cert_from(ca_template("Dead Root", 404), other_pub, other_priv, "dead root")
    let alt_inter_dead = signed_cert_from(ca_template("Alt Inter", 405), dead_root, inter_pub, root_priv, "alt dead inter")
    expect_ok(alt_leaf, alt_roots, pool_of2(alt_inter_dead, alt_inter_good), "", now, no_usages, no_policies, "backtracks from dead-end intermediate first")
    expect_ok(alt_leaf, alt_roots, pool_of2(alt_inter_good, alt_inter_dead), "", now, no_usages, no_policies, "backtracks from dead-end intermediate last")

    // Alternate trust anchors: same subject/key, first anchor expired.
    let mutable bad_anchor_tpl = base_template("Alt Anchor", 406, "2020-01-01T00:00:00Z", "2021-01-01T00:00:00Z")
    bad_anchor_tpl.is_ca = true
    bad_anchor_tpl.basic_constraints_valid = true
    bad_anchor_tpl.key_usage = 32 | 64
    let bad_anchor = root_cert_from(bad_anchor_tpl, root_pub, root_priv, "expired anchor")
    let good_anchor = root_cert_from(ca_template("Alt Anchor", 407), root_pub, root_priv, "good anchor")
    let anchor_leaf = signed_cert_from(leaf_template("anchor-leaf", 408, "anchor.chain.test"), good_anchor, leaf_pub, root_priv, "anchor leaf")
    expect_ok(anchor_leaf, pool_of2(good_anchor, bad_anchor), empty_intermediates, "", now, no_usages, no_policies, "backtracks from expired trust anchor listed last")
    expect_ok(anchor_leaf, pool_of2(bad_anchor, good_anchor), empty_intermediates, "", now, no_usages, no_policies, "backtracks from expired trust anchor listed first")

    // Alternate trust anchors combined with policy constraints.
    let policy_bad_anchor = root_cert_from(
        with_exts(ca_template("Alt Policy Anchor", 409), ext_list1(policies_extension(str_list1(policy_b), false))),
        root_pub, root_priv, "bad policy anchor")
    let policy_good_anchor = root_cert_from(
        with_exts(ca_template("Alt Policy Anchor", 410), ext_list1(policies_extension(str_list1(policy_a), false))),
        root_pub, root_priv, "good policy anchor")
    let policy_anchor_leaf = signed_cert_from(
        with_exts(leaf_template("anchor-policy-leaf", 411, "anchor.policy.test"), ext_list1(policies_extension(str_list1(policy_a), false))),
        policy_good_anchor, leaf_pub, root_priv, "anchor policy leaf")
    expect_ok(policy_anchor_leaf, pool_of2(policy_bad_anchor, policy_good_anchor), empty_intermediates, "", now, no_usages, oid_list(str_list1(policy_a)), "backtracks across policy-rejecting trust anchor")

    // Cycle avoidance: two same-named intermediates reference each other.
    let mutable cycle_parent_a = x509.dummy_certificate()
    cycle_parent_a.subject = make_name("Cycle A")
    let mutable cycle_parent_b = x509.dummy_certificate()
    cycle_parent_b.subject = make_name("Cycle B")
    let cycle_b = signed_cert_from(ca_template("Cycle B", 412), cycle_parent_a, inter_pub, other_priv, "cycle b")
    let cycle_a = signed_cert_from(ca_template("Cycle A", 413), cycle_parent_b, other_pub, inter_priv, "cycle a")
    let cycle_leaf = signed_cert_from(leaf_template("cycle-leaf", 414, "cycle.chain.test"), cycle_a, leaf_pub, other_priv, "cycle leaf")
    expect_chain_err_prefix(cycle_leaf, alt_roots, pool_of2(cycle_a, cycle_b), "", now, "x509: certificate signed by unknown authority", "cycle terminates as unknown authority")

    // ================================================= trust anchor behavior
    let direct_leaf = signed_cert_from(leaf_template("direct-leaf", 420, "direct.anchor.test"), eku_root, leaf_pub, root_priv, "direct leaf")
    expect_chain_ok(direct_leaf, pool_of(direct_leaf), empty_intermediates, "direct.anchor.test", now, "directly trusted non-CA leaf accepted")
    expect_ok(direct_leaf, pool_of(direct_leaf), empty_intermediates, "direct.anchor.test", now, server_usages, no_policies, "directly trusted leaf with absent EKU accepts serverAuth")
    let direct_client_leaf = signed_cert_from(
        with_eku(leaf_template("direct-client-leaf", 421, "direct-client.anchor.test"), client_usages, no_unknown_eku),
        eku_root, leaf_pub, root_priv, "direct client leaf")
    expect_err_prefix(direct_client_leaf, pool_of(direct_client_leaf), empty_intermediates, "", now, server_usages, no_policies, "x509: certificate specifies an incompatible key usage", "directly trusted leaf still enforces requested EKU")

    // ================================================= directoryName blank-subject hardening
    let dn_root_name = make_name_parts("", "US", "X Test Org")
    let dir_root = root_cert_from(
        with_exts(ca_template("Directory Blank Root", 430), ext_list1(directory_constraint_extension(dn_root_name, false))),
        root_pub, root_priv, "directory blank root")
    let mutable blank_leaf_tpl = base_template("ignored", 431, "2025-01-01T00:00:00Z", "2030-01-01T00:00:00Z")
    blank_leaf_tpl.subject = pkix.name_new()
    let blank_leaf = signed_cert_from(blank_leaf_tpl, dir_root, leaf_pub, root_priv, "blank subject leaf")
    expect_chain_err_prefix(blank_leaf, pool_of(dir_root), empty_intermediates, "", now, "x509: a root or intermediate certificate is not authorized to sign for this name", "blank subject rejected by non-empty permitted directoryName constraint")

    let empty_dn = pkix.name_new()
    let dir_empty_root = root_cert_from(
        with_exts(ca_template("Directory Empty Root", 432), ext_list1(directory_constraint_extension(empty_dn, false))),
        root_pub, root_priv, "directory empty root")
    let blank_leaf2 = signed_cert_from(blank_leaf_tpl, dir_empty_root, leaf_pub, root_priv, "blank subject leaf 2")
    expect_chain_ok(blank_leaf2, pool_of(dir_empty_root), empty_intermediates, "", now, "blank subject accepted by empty directoryName constraint")

    let dir_excl_root = root_cert_from(
        with_exts(ca_template("Directory Excluded Blank Root", 433), ext_list1(directory_constraint_extension(empty_dn, true))),
        root_pub, root_priv, "directory excluded blank root")
    let blank_leaf3 = signed_cert_from(blank_leaf_tpl, dir_excl_root, leaf_pub, root_priv, "blank subject leaf 3")
    expect_chain_err_prefix(blank_leaf3, pool_of(dir_excl_root), empty_intermediates, "", now, "x509: a root or intermediate certificate is not authorized to sign for this name", "blank subject rejected by empty excluded directoryName constraint")

    print("tls policy chain ok")
}
