import bigint
import bytes
import crypto
import ecdsa
import elliptic
import pkix
import rsa
import testing
import x509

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

function main() {
    let seed = crypto.random_bytes(32)
    let mutable seed_bytes = bytes.new()
    when seed is {
        Result.ok(value: value) => { seed_bytes = value }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let ed_priv = make_ed_private(seed_bytes)
    let mutable pub = x509.dummy_public_key()
    when x509.public_key_from_private(ed_priv) is {
        Result.ok(value: value) => { pub = value }
        Result.error(problem: e) => { testing.fail("ed pub: " + e.message) }
    }

    // Ed25519 self-signed CA.
    let mutable ca_template = x509.dummy_certificate()
    ca_template.serial_number = bigint_from_integer(1)
    ca_template.subject = name_with_cn("Test CA")
    ca_template.issuer = name_with_cn("Test CA")
    ca_template.not_before = "2025-01-01T00:00:00Z"
    ca_template.not_after = "2035-01-01T00:00:00Z"
    ca_template.is_ca = true
    ca_template.basic_constraints_valid = true
    ca_template.key_usage = 32 | 64
    ca_template.subject_key_id = bytes.from_string("ca-key-id")
    let ca_der_result = x509.create_certificate(ca_template, ca_template, pub, ed_priv)
    let mutable ca_der = bytes.new()
    when ca_der_result is {
        Result.ok(value: d) => { ca_der = d }
        Result.error(problem: e) => { testing.fail("create ca: " + e.message) }
    }
    let parsed_ca_result = x509.parse_certificate(ca_der)
    let mutable ca_cert = ca_template
    when parsed_ca_result is {
        Result.ok(value: c) => { ca_cert = c }
        Result.error(problem: e) => { testing.fail("parse ca: " + e.message) }
    }
    testing.equal(ca_cert.subject.common_name, "Test CA", "ca subject cn")
    testing.equal(ca_cert.issuer.common_name, "Test CA", "ca issuer cn")
    testing.is_true(ca_cert.is_ca, "ca is_ca")
    testing.is_true(ca_cert.key_usage == (32 | 64), "ca key usage")
    testing.is_true(bytes.equal(ca_cert.subject_key_id, bytes.from_string("ca-key-id")), "ca ski")
    testing.equal(ca_cert.signature_algorithm, "Ed25519", "ca sig alg")
    when x509.certificate_check_signature(ca_cert) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("self sig: " + e.message) }
    }

    // Leaf signed by CA with SAN and EKU.
    let mutable leaf_template = x509.dummy_certificate()
    leaf_template.serial_number = bigint_from_integer(2)
    leaf_template.subject = name_with_cn("leaf.example.test")
    leaf_template.not_before = "2025-01-01T00:00:00Z"
    leaf_template.not_after = "2030-01-01T00:00:00Z"
    leaf_template.key_usage = 1
    let mutable eku_leaf: [integer] = []
    eku_leaf.push(1)
    leaf_template.ext_key_usage = eku_leaf
    let mutable dns: [string] = []
    dns.push("leaf.example.test")
    dns.push("alt.example.test")
    leaf_template.dns_names = dns
    let mutable emails: [string] = []
    emails.push("ops@example.test")
    leaf_template.email_addresses = emails
    let mutable ips: [string] = []
    ips.push("192.0.2.10")
    leaf_template.ip_addresses = ips
    let mutable uri_names: [string] = []
    uri_names.push("spiffe://example.test/workload")
    leaf_template.uris = uri_names
    leaf_template.signature_algorithm = "Ed25519"
    let leaf_der_result = x509.create_certificate(leaf_template, ca_cert, pub, ed_priv)
    let mutable leaf_der = bytes.new()
    when leaf_der_result is {
        Result.ok(value: d) => { leaf_der = d }
        Result.error(problem: e) => { testing.fail("create leaf: " + e.message) }
    }
    let parsed_leaf_result = x509.parse_certificate(leaf_der)
    let mutable leaf_cert = leaf_template
    when parsed_leaf_result is {
        Result.ok(value: c) => { leaf_cert = c }
        Result.error(problem: e) => { testing.fail("parse leaf: " + e.message) }
    }
    testing.equal(leaf_cert.dns_names.length(), 2, "leaf dns count")
    testing.equal(leaf_cert.dns_names[0], "leaf.example.test", "leaf dns0")
    testing.equal(leaf_cert.email_addresses[0], "ops@example.test", "leaf email")
    testing.equal(leaf_cert.ip_addresses[0], "192.0.2.10", "leaf ip")
    testing.equal(leaf_cert.uris[0], "spiffe://example.test/workload", "leaf uri")
    testing.equal(leaf_cert.ext_key_usage[0], 1, "leaf eku")
    testing.is_true(bytes.equal(leaf_cert.authority_key_id, bytes.from_string("ca-key-id")), "leaf aki")
    when x509.certificate_check_signature_from(leaf_cert, ca_cert) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("leaf sig: " + e.message) }
    }
    let mutable roots = x509.new_cert_pool()
    x509.cert_pool_add_cert(roots, ca_cert)
    let mutable opts = x509.verify_options()
    opts.dns_name = "alt.example.test"
    opts.roots = roots
    when x509.certificate_verify_with_options(leaf_cert, opts) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("verify leaf: " + e.message) }
    }

    // AddCertWithConstraint stores and applies a verification constraint.
    let reject_constraint = function (chain: [X509Certificate]) -> Result<unit, Error> {
        return Result.error(problem: x509.error("rejected by constraint"))
    }
    let mutable constrained_roots = x509.new_cert_pool()
    x509.cert_pool_add_cert_with_constraint(constrained_roots, ca_cert, reject_constraint)
    testing.equal(constrained_roots.certs.length(), 1, "constrained roots size")
    let mutable constrained_opts = x509.verify_options()
    constrained_opts.roots = constrained_roots
    when x509.certificate_verify_with_options(leaf_cert, constrained_opts) is {
        Result.ok(value: _) => { testing.fail("constraint should reject verification") }
        Result.error(problem: e) => { testing.equal(e.message, "rejected by constraint", "constraint error message") }
    }

    // ECDSA P-256 self-signed certificate.
    let ec_curve = elliptic.p256()
    when ecdsa.generate_key(ec_curve) is {
        Result.ok(value: ec_key) => {
            let ecdsa_x509 = X509PrivateKey(kind: "ECDSA", rsa_key: x509.dummy_rsa_private(), ec_key: ec_key, ed25519_seed: bytes.new())
            let ecdsa_pub = x509.public_key_from_ecdsa(ecdsa.private_key_public(ec_key))
            let mutable tpl = x509.dummy_certificate()
            tpl.serial_number = bigint_from_integer(3)
            tpl.subject = name_with_cn("ecdsa.example.test")
            tpl.not_before = "2025-01-01T00:00:00Z"
            tpl.not_after = "2030-01-01T00:00:00Z"
            when x509.create_certificate(tpl, tpl, ecdsa_pub, ecdsa_x509) is {
                Result.ok(value: der) => {
                    when x509.parse_certificate(der) is {
                        Result.ok(value: cert) => {
                            testing.equal(cert.signature_algorithm, "ECDSA-SHA256", "ecdsa sig alg")
                            when x509.certificate_check_signature(cert) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail("ecdsa self sig: " + e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail("ecdsa parse: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("ecdsa create: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("ecdsa key: " + e.message) }
    }

    // RSA self-signed certificate.
    when rsa.generate_key(512) is {
        Result.ok(value: rsa_key) => {
            let rsa_x509 = X509PrivateKey(kind: "RSA", rsa_key: rsa_key, ec_key: x509.dummy_ec_private(), ed25519_seed: bytes.new())
            let rsa_pub = x509.public_key_from_rsa(rsa.private_key_public(rsa_key))
            let mutable tpl = x509.dummy_certificate()
            tpl.serial_number = bigint_from_integer(4)
            tpl.subject = name_with_cn("rsa.example.test")
            tpl.not_before = "2025-01-01T00:00:00Z"
            tpl.not_after = "2030-01-01T00:00:00Z"
            tpl.signature_algorithm = "SHA256-RSA"
            when x509.create_certificate(tpl, tpl, rsa_pub, rsa_x509) is {
                Result.ok(value: der) => {
                    when x509.parse_certificate(der) is {
                        Result.ok(value: cert) => {
                            testing.equal(cert.signature_algorithm, "SHA256-RSA", "rsa sig alg")
                            when x509.certificate_check_signature(cert) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail("rsa self sig: " + e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail("rsa parse: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("rsa create: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("rsa key: " + e.message) }
    }

    // CSR with SAN extension.
    let mutable csr_template = x509.dummy_certificate()
    csr_template.subject = name_with_cn("csr.example.test")
    let mutable csr_dns: [string] = []
    csr_dns.push("csr.example.test")
    csr_template.dns_names = csr_dns
    when x509.create_certificate_request(csr_template, ed_priv) is {
        Result.ok(value: csr_der) => {
            when x509.parse_certificate_request(csr_der) is {
                Result.ok(value: req) => {
                    testing.equal(req.subject.common_name, "csr.example.test", "csr subject")
                    testing.equal(req.dns_names.length(), 1, "csr dns count")
                    testing.equal(req.dns_names[0], "csr.example.test", "csr dns0")
                    when x509.certificate_request_check_signature(req) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("csr sig: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("csr parse: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("csr create: " + e.message) }
    }

    // CRL with one revoked entry and a reason code.
    let mutable revoked: [X509RevocationListEntry] = []
    let mutable empty_exts: [PkixExtension] = []
    revoked.push(X509RevocationListEntry(
        serial_number: bigint_from_integer(2),
        revocation_time: "2025-05-01T00:00:00Z",
        extensions: empty_exts,
        extra_extensions: empty_exts,
        raw: bytes.new(),
        reason_code: 1))
    when x509.create_crl(ca_cert, ed_priv, revoked, "2025-06-01T00:00:00Z", "2025-07-01T00:00:00Z") is {
        Result.ok(value: crl_der) => {
            when x509.parse_crl(crl_der) is {
                Result.ok(value: crl) => {
                    testing.equal(crl.issuer.common_name, "Test CA", "crl issuer")
                    testing.equal(crl.this_update, "2025-06-01T00:00:00Z", "crl this update")
                    testing.equal(crl.next_update, "2025-07-01T00:00:00Z", "crl next update")
                    testing.equal(crl.revoked.length(), 1, "crl revoked count")
                    testing.equal(crl.revoked[0].reason_code, 1, "crl reason code")
                    when x509.revocation_list_check_signature_from(crl, ca_cert) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("crl sig: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("crl parse: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("crl create: " + e.message) }
    }

    // CreateRevocationList with number and authority key id.
    let mutable rl_template = x509.dummy_revocation_list()
    rl_template.issuer = ca_cert.subject
    rl_template.raw_issuer = ca_cert.subject_raw
    rl_template.this_update = "2025-06-02T00:00:00Z"
    rl_template.next_update = "2025-08-02T00:00:00Z"
    rl_template.number = bigint_from_integer(77)
    rl_template.authority_key_id = bytes.from_string("ca-key-id")
    let mutable rl_revoked: [X509RevocationListEntry] = []
    rl_revoked.push(X509RevocationListEntry(
        serial_number: bigint_from_integer(9),
        revocation_time: "2025-05-20T00:00:00Z",
        extensions: empty_exts,
        extra_extensions: empty_exts,
        raw: bytes.new(),
        reason_code: 4))
    rl_template.revoked = rl_revoked
    when x509.create_revocation_list(rl_template, ed_priv) is {
        Result.ok(value: der) => {
            when x509.parse_crl(der) is {
                Result.ok(value: crl) => {
                    testing.equal(crl.revoked.length(), 1, "template crl revoked")
                    testing.equal(crl.revoked[0].reason_code, 4, "template crl reason")
                    testing.is_true(bigint_compare(crl.number, bigint_from_integer(77)) == 0, "template crl number")
                    testing.is_true(bytes.equal(crl.authority_key_id, bytes.from_string("ca-key-id")), "template crl aki")
                }
                Result.error(problem: e) => { testing.fail("template crl parse: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("template crl create: " + e.message) }
    }

    // Fallback roots and SystemCertPool.
    x509.set_fallback_roots(roots)
    testing.equal(x509.fallback_roots().certs.length(), 1, "fallback roots count")
    when x509.system_cert_pool() is {
        Result.ok(value: pool) => { testing.is_true(pool.certs.length() >= 1, "system cert pool nonempty") }
        Result.error(problem: _) => {
            // On hosts without a filesystem trust bundle, fallback roots above
            // are still loaded by SetFallbackRoots, so this should succeed.
            testing.fail("system cert pool failed despite fallback roots")
        }
    }
    print("x509 create ok")
}
