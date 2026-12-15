// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/tls/certificates_generator_test.x
module tls

import bytes
import crypto.ecdsa
import crypto.ed25519
import crypto.elliptic
import crypto.internal.cryptotest as icryptotest
import crypto.mldsa
import crypto.rand
import crypto.rsa
import crypto.x509
import crypto.x509.pkix
import encoding.pem
import flag
import fmt
import internal.testenv
import math.big
import os
import strings
import testing
import testing.cryptotest
import time

let generate = flag::bool_val("generate", false, "regenerate certificates_test.x")

function x_name(camel: string) -> string {
    when camel is {
        "testRoot" => { return "test_root" }
        "testClientRoot" => { return "test_client_root" }
        "testECDSAP256" => { return "test_ecdsap256" }
        "testRSA2048" => { return "test_rsa2048" }
        "testECDSAP384" => { return "test_ecdsap384" }
        "testECDSAP521" => { return "test_ecdsap521" }
        "testEd25519" => { return "test_ed25519" }
        "testRSAPSS" => { return "test_rsapss" }
        "testRSA1024" => { return "test_rsa1024" }
        "testRSA512" => { return "test_rsa512" }
        "testSNI" => { return "test_sni" }
        "testClientRSA2048" => { return "test_client_rsa2048" }
        "testClientECDSAP256" => { return "test_client_ecdsap256" }
        "testClientEd25519" => { return "test_client_ed25519" }
        "testClientRSAPSS" => { return "test_client_rsapss" }
        "testMLDSA44" => { return "test_mldsa44" }
        "testMLDSA65" => { return "test_mldsa65" }
        "testMLDSA87" => { return "test_mldsa87" }
        "testClientMLDSA44" => { return "test_client_mldsa44" }
        "testClientMLDSA65" => { return "test_client_mldsa65" }
        "testClientMLDSA87" => { return "test_client_mldsa87" }
    }
    panic("unknown certificate name: " + camel)
}

export function test_generate_certificates(mutable t: &testing::T) {
    testenv::must_have_source(t)
    icryptotest::must_minimum_fips140_module_version(t, "v1.28.0")
    if testing::short() and not (*generate) {
        t.skip("set -generate to regenerate certificates_test.x, or run without -short to check")
    }
    testenv::set_godebug(t, "rsa1024min=0")
    cryptotest::set_global_random(t, 0)
    let not_before = time::unix(1476984729, 0).add(-100 * 24 * time::HOUR)
    let not_after = time::unix(1476984729, 0).add(100 * 24 * time::HOUR)
    let mutable serial = 0 as int64
    let next_serial = function() -> &big::Int {
        serial += 1
        return big::new_int(serial)
    }
    let (mutable root_key, mutable err) = rsa::generate_key(rand::reader, 2048)
    if err != nil {
        t.fatal(err)
    }
    let root_template = &x509::Certificate {
        serial_number: next_serial(),
        subject: pkix::Name { common_name: "Root" },
        not_before: not_before,
        not_after: not_after,
        key_usage: x509::KEY_USAGE_CERT_SIGN,
        basic_constraints_valid: true,
        is_ca: true,
    }
    let (root_der, _re_0_1) = x509::create_certificate(rand::reader, root_template, root_template, &root_key.public_key, root_key)
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    let (root_cert, _re_1_1) = x509::parse_certificate(root_der)
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    let (mutable client_root_key, _re_2_1) = rsa::generate_key(rand::reader, 2048)
    err = _re_2_1
    if err != nil {
        t.fatal(err)
    }
    let client_root_template = &x509::Certificate {
        serial_number: next_serial(),
        subject: pkix::Name { common_name: "Client Root" },
        not_before: not_before,
        not_after: not_after,
        key_usage: x509::KEY_USAGE_CERT_SIGN,
        basic_constraints_valid: true,
        is_ca: true,
    }
    let (client_root_der, _re_3_1) = x509::create_certificate(rand::reader, client_root_template, client_root_template, &client_root_key.public_key, client_root_key)
    err = _re_3_1
    if err != nil {
        t.fatal(err)
    }
    let (client_root_cert, _re_4_1) = x509::parse_certificate(client_root_der)
    err = _re_4_1
    if err != nil {
        t.fatal(err)
    }
    let server_leaf = function(cn: string, san: string) -> &x509::Certificate {
        return &x509::Certificate {
            serial_number: next_serial(),
            subject: pkix::Name { common_name: cn },
            not_before: not_before,
            not_after: not_after,
            key_usage: x509::KEY_USAGE_DIGITAL_SIGNATURE,
            ext_key_usage: [x509::EXT_KEY_USAGE_SERVER_AUTH],
            basic_constraints_valid: true,
            dns_names: [san],
        }
    }
    let client_leaf = function(cn: string, san: string) -> &x509::Certificate {
        return &x509::Certificate {
            serial_number: next_serial(),
            subject: pkix::Name { common_name: cn },
            not_before: not_before,
            not_after: not_after,
            key_usage: x509::KEY_USAGE_DIGITAL_SIGNATURE,
            ext_key_usage: [x509::EXT_KEY_USAGE_CLIENT_AUTH],
            basic_constraints_valid: true,
            dns_names: [san],
        }
    }
    struct CertKeyPair {
        name: string,
        comment: string,
        cert_pem: string,
        key_pem: string,
        key_type: string,
    }
    let mutable pairs: [CertKeyPair] = nil
    let emit = function(name: string, comment: string, cert_der: [byte], key: any) {
        let (key_der, err) = x509::marshal_pkcs8_private_key(key)
        if err != nil {
            t.fatal(err)
        }
        let cert_pem = pem::encode_to_memory(&pem::Block { type: "CERTIFICATE", bytes: cert_der }) as string
        let key_pem = pem::encode_to_memory(&pem::Block { type: "TESTING KEY", bytes: key_der }) as string
        pairs = pairs.appending(CertKeyPair {
            name: name,
            comment: comment,
            cert_pem: strings::trim_space(cert_pem),
            key_pem: strings::trim_space(key_pem),
            key_type: fmt::sprintf("%T", key),
        })
    }
    emit("testRoot", "Self-signed RSA 2048 root CA, CN=Root.", root_der, root_key)
    emit("testClientRoot", "Self-signed RSA 2048 root CA, CN=Client Root.", client_root_der, client_root_key)
    let (mutable ecdsa_p256_key, _re_5_1) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    err = _re_5_1
    if err != nil {
        t.fatal(err)
    }
    let mutable tmpl = server_leaf("ECDSA P-256", "test.golang.example")
    let (mutable der, _re_6_1) = x509::create_certificate(rand::reader, tmpl, root_cert, &ecdsa_p256_key.public_key, root_key)
    err = _re_6_1
    if err != nil {
        t.fatal(err)
    }
    emit("testECDSAP256", "ECDSA P-256 server leaf, SAN=test.golang.example, issued by Root.", der, ecdsa_p256_key)
    let (mutable rsa2048_key, _re_7_1) = rsa::generate_key(rand::reader, 2048)
    err = _re_7_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = server_leaf("RSA 2048", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &rsa2048_key.public_key, root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testRSA2048", "RSA 2048 server leaf, SAN=test.golang.example, issued by Root.", der, rsa2048_key)
    let (mutable ecdsa_p384_key, _re_8_1) = ecdsa::generate_key(elliptic::p384(), rand::reader)
    err = _re_8_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = server_leaf("ECDSA P-384", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &ecdsa_p384_key.public_key, root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testECDSAP384", "ECDSA P-384 server leaf, SAN=test.golang.example, issued by Root.", der, ecdsa_p384_key)
    let (mutable ecdsa_p521_key, _re_9_1) = ecdsa::generate_key(elliptic::p521(), rand::reader)
    err = _re_9_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = server_leaf("ECDSA P-521", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &ecdsa_p521_key.public_key, root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testECDSAP521", "ECDSA P-521 server leaf, SAN=test.golang.example, issued by Root.", der, ecdsa_p521_key)
    let (ed25519_pub, ed25519_key, _re_10_2) = ed25519::generate_key(rand::reader)
    err = _re_10_2
    if err != nil {
        t.fatal(err)
    }
    tmpl = server_leaf("Ed25519", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, ed25519_pub, root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testEd25519", "Ed25519 server leaf, SAN=test.golang.example, issued by Root.", der, ed25519_key)
    let (mutable rsa_pss_key, _re_11_1) = rsa::generate_key(rand::reader, 2048)
    err = _re_11_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = server_leaf("RSA-PSS", "test.golang.example")
    tmpl.signature_algorithm = x509::SHA512_WITH_RSAPSS
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &rsa_pss_key.public_key, root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testRSAPSS", "RSA 2048 server leaf, SAN=test.golang.example, issued by Root.\n\t// Signature algorithm is SHA512WithRSAPSS (rsaEncryption SPKI, rsassaPss signature).", der, rsa_pss_key)
    let (mutable rsa1024_key, _re_12_1) = rsa::generate_key(rand::reader, 1024)
    err = _re_12_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = server_leaf("RSA 1024", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &rsa1024_key.public_key, root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testRSA1024", "RSA 1024 server leaf, SAN=test.golang.example, issued by Root.\n\t// Key is too small for rsa_pss_rsae_sha512; used by TestHandshakeServerRSAPSS.", der, rsa1024_key)
    let (mutable rsa512_key, _re_13_1) = rsa::generate_key(rand::reader, 512)
    err = _re_13_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = server_leaf("RSA 512", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &rsa512_key.public_key, root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testRSA512", "RSA 512 server leaf, SAN=test.golang.example, issued by Root.\n\t// Key is too small for any rsa_pss_rsae_*; used by TestKeyTooSmallForRSAPSS.", der, rsa512_key)
    let (mutable sni_key, _re_14_1) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    err = _re_14_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = server_leaf("different.example.com", "different.example.com")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &sni_key.public_key, root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testSNI", "ECDSA P-256 server leaf, SAN=different.example.com, issued by Root.", der, sni_key)
    let (mutable client_rsa_key, _re_15_1) = rsa::generate_key(rand::reader, 2048)
    err = _re_15_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = client_leaf("clientAuth RSA 2048", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, &client_rsa_key.public_key, client_root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testClientRSA2048", "RSA 2048 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_rsa_key)
    let (mutable client_ecdsa_key, _re_16_1) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    err = _re_16_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = client_leaf("clientAuth ECDSA P-256", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, &client_ecdsa_key.public_key, client_root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testClientECDSAP256", "ECDSA P-256 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_ecdsa_key)
    let (client_ed25519_pub, client_ed25519_key, _re_17_2) = ed25519::generate_key(rand::reader)
    err = _re_17_2
    if err != nil {
        t.fatal(err)
    }
    tmpl = client_leaf("clientAuth Ed25519", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, client_ed25519_pub, client_root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testClientEd25519", "Ed25519 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_ed25519_key)
    let (mutable client_rsapss_key, _re_18_1) = rsa::generate_key(rand::reader, 2048)
    err = _re_18_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = client_leaf("clientAuth RSA-PSS", "test.golang.example")
    tmpl.signature_algorithm = x509::SHA512_WITH_RSAPSS
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, &client_rsapss_key.public_key, client_root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testClientRSAPSS", "RSA 2048 client leaf, SAN=test.golang.example, issued by Client Root.\n\t// Signature algorithm is SHA512WithRSAPSS (rsaEncryption SPKI, rsassaPss signature).", der, client_rsapss_key)
    let (mutable mldsa44_key, _re_19_1) = mldsa::generate_key(mldsa::mldsa44())
    err = _re_19_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = server_leaf("ML-DSA-44", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, mldsa44_key.public_key(), root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testMLDSA44", "ML-DSA-44 server leaf, SAN=test.golang.example, issued by Root.", der, mldsa44_key)
    let (mutable mldsa65_key, _re_20_1) = mldsa::generate_key(mldsa::mldsa65())
    err = _re_20_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = server_leaf("ML-DSA-65", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, mldsa65_key.public_key(), root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testMLDSA65", "ML-DSA-65 server leaf, SAN=test.golang.example, issued by Root.", der, mldsa65_key)
    let (mutable mldsa87_key, _re_21_1) = mldsa::generate_key(mldsa::mldsa87())
    err = _re_21_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = server_leaf("ML-DSA-87", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, mldsa87_key.public_key(), root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testMLDSA87", "ML-DSA-87 server leaf, SAN=test.golang.example, issued by Root.", der, mldsa87_key)
    let (mutable client_mldsa44_key, _re_22_1) = mldsa::generate_key(mldsa::mldsa44())
    err = _re_22_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = client_leaf("clientAuth ML-DSA-44", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, client_mldsa44_key.public_key(), client_root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testClientMLDSA44", "ML-DSA-44 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_mldsa44_key)
    let (mutable client_mldsa65_key, _re_23_1) = mldsa::generate_key(mldsa::mldsa65())
    err = _re_23_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = client_leaf("clientAuth ML-DSA-65", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, client_mldsa65_key.public_key(), client_root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testClientMLDSA65", "ML-DSA-65 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_mldsa65_key)
    let (mutable client_mldsa87_key, _re_24_1) = mldsa::generate_key(mldsa::mldsa87())
    err = _re_24_1
    if err != nil {
        t.fatal(err)
    }
    tmpl = client_leaf("clientAuth ML-DSA-87", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, client_mldsa87_key.public_key(), client_root_key)
    if err != nil {
        t.fatal(err)
    }
    emit("testClientMLDSA87", "ML-DSA-87 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_mldsa87_key)
    let mutable buf = bytes::Buffer {}
    fmt::fprint(&buf, "// Code generated by certificates_generator_test.x; DO NOT EDIT.\n// To regenerate, run: x generate\n\n// X 0.0.2 — src/crypto/tls/certificates_test.x\nmodule tls\n\nimport crypto.ecdsa\nimport crypto.ed25519\nimport crypto.mldsa\nimport crypto.rsa\nimport crypto.x509\nimport encoding.pem\n\n")
    for p in pairs {
        let xn = x_name(p.name)
        let uc = strings::to_upper(xn)
        let comment = strings::replace_all(p.comment, "\n\t// ", "\n// ")
        fmt::fprintf(&buf, "// %s\n", comment)
        fmt::fprintf(&buf, "let mutable %s_cert = parse_test_cert(%s_CERT_PEM, %s_KEY_PEM)\n\n", xn, uc, uc)
        when p.key_type is {
            "*mldsa.PrivateKey" => {
                fmt::fprintf(&buf, "let (%s_key, _) = try_as<&mldsa::PrivateKey>(%s_cert.private_key)\n\n", xn, xn)
            }
            "*rsa.PrivateKey" => {
                fmt::fprintf(&buf, "let mutable %s_key = assert_as<&rsa::PrivateKey>(%s_cert.private_key)\n\n", xn, xn)
            }
            "*ecdsa.PrivateKey" => {
                fmt::fprintf(&buf, "let mutable %s_key = assert_as<&ecdsa::PrivateKey>(%s_cert.private_key)\n\n", xn, xn)
            }
            _ => {
                fmt::fprintf(&buf, "let mutable %s_key = assert_as<ed25519::PrivateKey>(%s_cert.private_key)\n\n", xn, xn)
            }
        }
    }
    fmt::fprint(&buf, "// x509.CertPool containing testRootCert.\nlet test_root_cert_pool = new_test_cert_pool(TEST_ROOT_CERT_PEM)\n\n// x509.CertPool containing testClientRootCert.\nlet test_client_root_cert_pool = new_test_cert_pool(TEST_CLIENT_ROOT_CERT_PEM)\n\n")
    for p in pairs {
        let uc = strings::to_upper(x_name(p.name))
        fmt::fprintf(&buf, "const %s_CERT_PEM = %q\n\n", uc, "\n" + p.cert_pem)
        fmt::fprintf(&buf, "const %s_KEY_PEM = %q\n\n", uc, "\n" + p.key_pem)
    }
    fmt::fprint(&buf, "function parse_test_cert(cert_pem: string, key_pem: string) -> Certificate {\n    let mutable cert = Certificate {}\n    let (mutable block, _) = pem::decode(cert_pem as [byte])\n    if block == nil {\n        panic(\"failed to parse certificate PEM\")\n    }\n    cert.certificate = [block.bytes]\n    (cert.leaf, _) = x509::parse_certificate(block.bytes)\n    if cert.leaf == nil {\n        panic(\"failed to parse certificate\")\n    }\n    // Don't parse the private key for ML-DSA certificates with FIPS 140-3 module v1.0.0.\n    if cert.leaf.public_key_algorithm != x509::UNKNOWN_PUBLIC_KEY_ALGORITHM {\n        (block, _) = pem::decode(key_pem as [byte])\n        if block == nil {\n            panic(\"failed to parse key PEM\")\n        }\n        (cert.private_key, _) = x509::parse_pkcs8_private_key(block.bytes)\n        if cert.private_key == nil {\n            panic(\"failed to parse private key\")\n        }\n    }\n    return cert\n}\n\nfunction new_test_cert_pool(cert_pem: string) -> &x509::CertPool {\n    let mutable pool = x509::new_cert_pool()\n    if not pool.append_certs_from_pem(cert_pem as [byte]) {\n        panic(\"failed to parse certificate for pool\")\n    }\n    return pool\n}\n")
    if *generate {
        {
            let err = os::write_file("certificates_test.x", buf.bytes(), 0o644)
            if err != nil {
                t.fatal(err)
            }
        }
        t.log("wrote certificates_test.x")
    } else {
        let (existing, err) = os::read_file("certificates_test.x")
        if err != nil {
            t.fatal(err)
        }
        if not bytes::equal(existing, buf.bytes()) {
            t.fatal("certificates_test.x is out of date; run x generate to update it")
        }
    }
}
