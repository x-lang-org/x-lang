// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/certificates_generator_test.go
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

let generate = flag::bool("generate", false, "regenerate certificates_test.go")

export function test_generate_certificates(mutable t: &testing::T) {
    testenv::must_have_source(t)
    icryptotest::must_minimum_fips140_module_version(t, "v1.28.0")
    if testing::short() and not (*generate) {
        t.common.skip("set -generate to regenerate certificates_test.go, or run without -short to check")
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
        t.common.fatal(err)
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
    let mutable root_der: [byte] = nil
    (root_der, err) = x509::create_certificate(rand::reader, root_template, root_template, &root_key.public_key, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable root_cert: &x509::Certificate = nil
    (root_cert, err) = x509::parse_certificate(root_der)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable client_root_key: &rsa::PrivateKey = nil
    (client_root_key, err) = rsa::generate_key(rand::reader, 2048)
    if err != nil {
        t.common.fatal(err)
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
    let mutable client_root_der: [byte] = nil
    (client_root_der, err) = x509::create_certificate(rand::reader, client_root_template, client_root_template, &client_root_key.public_key, client_root_key)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable client_root_cert: &x509::Certificate = nil
    (client_root_cert, err) = x509::parse_certificate(client_root_der)
    if err != nil {
        t.common.fatal(err)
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
            t.common.fatal(err)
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
    let mutable ecdsa_p256_key: &ecdsa::PrivateKey = nil
    (ecdsa_p256_key, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable tmpl = server_leaf("ECDSA P-256", "test.golang.example")
    let mutable der: [byte] = nil
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &ecdsa_p256_key.public_key, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testECDSAP256", "ECDSA P-256 server leaf, SAN=test.golang.example, issued by Root.", der, ecdsa_p256_key)
    let mutable rsa2048_key: &rsa::PrivateKey = nil
    (rsa2048_key, err) = rsa::generate_key(rand::reader, 2048)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = server_leaf("RSA 2048", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &rsa2048_key.public_key, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testRSA2048", "RSA 2048 server leaf, SAN=test.golang.example, issued by Root.", der, rsa2048_key)
    let mutable ecdsa_p384_key: &ecdsa::PrivateKey = nil
    (ecdsa_p384_key, err) = ecdsa::generate_key(elliptic::p384(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = server_leaf("ECDSA P-384", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &ecdsa_p384_key.public_key, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testECDSAP384", "ECDSA P-384 server leaf, SAN=test.golang.example, issued by Root.", der, ecdsa_p384_key)
    let mutable ecdsa_p521_key: &ecdsa::PrivateKey = nil
    (ecdsa_p521_key, err) = ecdsa::generate_key(elliptic::p521(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = server_leaf("ECDSA P-521", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &ecdsa_p521_key.public_key, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testECDSAP521", "ECDSA P-521 server leaf, SAN=test.golang.example, issued by Root.", der, ecdsa_p521_key)
    let mutable ed25519_pub: ed25519::PublicKey = nil
    let mutable ed25519_key: ed25519::PrivateKey = nil
    (ed25519_pub, ed25519_key, err) = ed25519::generate_key(rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = server_leaf("Ed25519", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, ed25519_pub, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testEd25519", "Ed25519 server leaf, SAN=test.golang.example, issued by Root.", der, ed25519_key)
    let mutable rsa_pss_key: &rsa::PrivateKey = nil
    (rsa_pss_key, err) = rsa::generate_key(rand::reader, 2048)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = server_leaf("RSA-PSS", "test.golang.example")
    tmpl.signature_algorithm = x509::SHA512_WITH_RSAPSS
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &rsa_pss_key.public_key, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testRSAPSS", "RSA 2048 server leaf, SAN=test.golang.example, issued by Root.\n\t// Signature algorithm is SHA512WithRSAPSS (rsaEncryption SPKI, rsassaPss signature).", der, rsa_pss_key)
    let mutable rsa1024_key: &rsa::PrivateKey = nil
    (rsa1024_key, err) = rsa::generate_key(rand::reader, 1024)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = server_leaf("RSA 1024", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &rsa1024_key.public_key, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testRSA1024", "RSA 1024 server leaf, SAN=test.golang.example, issued by Root.\n\t// Key is too small for rsa_pss_rsae_sha512; used by TestHandshakeServerRSAPSS.", der, rsa1024_key)
    let mutable rsa512_key: &rsa::PrivateKey = nil
    (rsa512_key, err) = rsa::generate_key(rand::reader, 512)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = server_leaf("RSA 512", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &rsa512_key.public_key, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testRSA512", "RSA 512 server leaf, SAN=test.golang.example, issued by Root.\n\t// Key is too small for any rsa_pss_rsae_*; used by TestKeyTooSmallForRSAPSS.", der, rsa512_key)
    let mutable sni_key: &ecdsa::PrivateKey = nil
    (sni_key, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = server_leaf("different.example.com", "different.example.com")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, &sni_key.public_key, root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testSNI", "ECDSA P-256 server leaf, SAN=different.example.com, issued by Root.", der, sni_key)
    let mutable client_rsa_key: &rsa::PrivateKey = nil
    (client_rsa_key, err) = rsa::generate_key(rand::reader, 2048)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = client_leaf("clientAuth RSA 2048", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, &client_rsa_key.public_key, client_root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testClientRSA2048", "RSA 2048 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_rsa_key)
    let mutable client_ecdsa_key: &ecdsa::PrivateKey = nil
    (client_ecdsa_key, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = client_leaf("clientAuth ECDSA P-256", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, &client_ecdsa_key.public_key, client_root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testClientECDSAP256", "ECDSA P-256 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_ecdsa_key)
    let mutable client_ed25519_pub: ed25519::PublicKey = nil
    let mutable client_ed25519_key: ed25519::PrivateKey = nil
    (client_ed25519_pub, client_ed25519_key, err) = ed25519::generate_key(rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = client_leaf("clientAuth Ed25519", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, client_ed25519_pub, client_root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testClientEd25519", "Ed25519 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_ed25519_key)
    let mutable client_rsapss_key: &rsa::PrivateKey = nil
    (client_rsapss_key, err) = rsa::generate_key(rand::reader, 2048)
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = client_leaf("clientAuth RSA-PSS", "test.golang.example")
    tmpl.signature_algorithm = x509::SHA512_WITH_RSAPSS
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, &client_rsapss_key.public_key, client_root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testClientRSAPSS", "RSA 2048 client leaf, SAN=test.golang.example, issued by Client Root.\n\t// Signature algorithm is SHA512WithRSAPSS (rsaEncryption SPKI, rsassaPss signature).", der, client_rsapss_key)
    let mutable mldsa44_key: &mldsa::PrivateKey = nil
    (mldsa44_key, err) = mldsa::generate_key(mldsa::mldsa44())
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = server_leaf("ML-DSA-44", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, mldsa44_key.public_key(), root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testMLDSA44", "ML-DSA-44 server leaf, SAN=test.golang.example, issued by Root.", der, mldsa44_key)
    let mutable mldsa65_key: &mldsa::PrivateKey = nil
    (mldsa65_key, err) = mldsa::generate_key(mldsa::mldsa65())
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = server_leaf("ML-DSA-65", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, mldsa65_key.public_key(), root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testMLDSA65", "ML-DSA-65 server leaf, SAN=test.golang.example, issued by Root.", der, mldsa65_key)
    let mutable mldsa87_key: &mldsa::PrivateKey = nil
    (mldsa87_key, err) = mldsa::generate_key(mldsa::mldsa87())
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = server_leaf("ML-DSA-87", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, root_cert, mldsa87_key.public_key(), root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testMLDSA87", "ML-DSA-87 server leaf, SAN=test.golang.example, issued by Root.", der, mldsa87_key)
    let mutable client_mldsa44_key: &mldsa::PrivateKey = nil
    (client_mldsa44_key, err) = mldsa::generate_key(mldsa::mldsa44())
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = client_leaf("clientAuth ML-DSA-44", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, client_mldsa44_key.public_key(), client_root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testClientMLDSA44", "ML-DSA-44 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_mldsa44_key)
    let mutable client_mldsa65_key: &mldsa::PrivateKey = nil
    (client_mldsa65_key, err) = mldsa::generate_key(mldsa::mldsa65())
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = client_leaf("clientAuth ML-DSA-65", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, client_mldsa65_key.public_key(), client_root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testClientMLDSA65", "ML-DSA-65 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_mldsa65_key)
    let mutable client_mldsa87_key: &mldsa::PrivateKey = nil
    (client_mldsa87_key, err) = mldsa::generate_key(mldsa::mldsa87())
    if err != nil {
        t.common.fatal(err)
    }
    tmpl = client_leaf("clientAuth ML-DSA-87", "test.golang.example")
    (der, err) = x509::create_certificate(rand::reader, tmpl, client_root_cert, client_mldsa87_key.public_key(), client_root_key)
    if err != nil {
        t.common.fatal(err)
    }
    emit("testClientMLDSA87", "ML-DSA-87 client leaf, SAN=test.golang.example, issued by Client Root.", der, client_mldsa87_key)
    let mutable buf = bytes::Buffer {}
    fmt::fprint(&buf, "// Code generated by certificates_generator_test.go; DO NOT EDIT.\n// To regenerate, run: go generate\n\npackage tls\n\nimport (\n\t\"crypto/ecdsa\"\n\t\"crypto/ed25519\"\n\t\"crypto/mldsa\"\n\t\"crypto/rsa\"\n\t\"crypto/x509\"\n\t\"encoding/pem\"\n)\n\n")
    fmt::fprint(&buf, "var (\n")
    for p in pairs {
        fmt::fprintf(&buf, "\t// %s\n", p.comment)
        fmt::fprintf(&buf, "\t%sCert = parseTestCert(%sCertPEM, %sKeyPEM)\n", p.name, p.name, p.name)
        if p.key_type == "*mldsa.PrivateKey" {
            fmt::fprintf(&buf, "\t%sKey, _ = %sCert.PrivateKey.(%s)\n\n", p.name, p.name, p.key_type)
        } else {
            fmt::fprintf(&buf, "\t%sKey  = %sCert.PrivateKey.(%s)\n\n", p.name, p.name, p.key_type)
        }
    }
    fmt::fprint(&buf, "\t// x509.CertPool containing testRootCert.\n\ttestRootCertPool = newTestCertPool(testRootCertPEM)\n\t// x509.CertPool containing testClientRootCert.\n\ttestClientRootCertPool = newTestCertPool(testClientRootCertPEM)\n)\n\n")
    for p in pairs {
        fmt::fprintf(&buf, "const %sCertPEM = `\n%s`\n\n", p.name, p.cert_pem)
        fmt::fprintf(&buf, "const %sKeyPEM = `\n%s`\n\n", p.name, p.key_pem)
    }
    fmt::fprint(&buf, "func parseTestCert(certPEM, keyPEM string) Certificate {\n\tvar cert Certificate\n\tblock, _ := pem.Decode([]byte(certPEM))\n\tif block == nil {\n\t\tpanic(\"failed to parse certificate PEM\")\n\t}\n\tcert.Certificate = [][]byte{block.Bytes}\n\tcert.Leaf, _ = x509.ParseCertificate(block.Bytes)\n\tif cert.Leaf == nil {\n\t\tpanic(\"failed to parse certificate\")\n\t}\n\t// Don't parse the private key for ML-DSA certificates with FIPS 140-3 module v1.0.0.\n\tif cert.Leaf.PublicKeyAlgorithm != x509.UnknownPublicKeyAlgorithm {\n\t\tblock, _ = pem.Decode([]byte(keyPEM))\n\t\tif block == nil {\n\t\t\tpanic(\"failed to parse key PEM\")\n\t\t}\n\t\tcert.PrivateKey, _ = x509.ParsePKCS8PrivateKey(block.Bytes)\n\t\tif cert.PrivateKey == nil {\n\t\t\tpanic(\"failed to parse private key\")\n\t\t}\n\t}\n\treturn cert\n}\n\nfunc newTestCertPool(certPEM string) *x509.CertPool {\n\tpool := x509.NewCertPool()\n\tif !pool.AppendCertsFromPEM([]byte(certPEM)) {\n\t\tpanic(\"failed to parse certificate for pool\")\n\t}\n\treturn pool\n}\n")
    if *generate {
        {
            let err = os::write_file("certificates_test.go", buf.bytes(), 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
        t.common.log("wrote certificates_test.go")
    } else {
        let (existing, err) = os::read_file("certificates_test.go")
        if err != nil {
            t.common.fatal(err)
        }
        if not bytes::equal(existing, buf.bytes()) {
            t.common.fatal("certificates_test.go is out of date; run go generate to update it")
        }
    }
}
