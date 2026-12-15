// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build fips140v1.0

// X 0.0.3 — src/crypto/x509/parser_fips140v1.0_test.x
module x509

import testing

// test_parse_mldsa_certificate_fips140v1_0 verifies that ML-DSA certificates can
// still be parsed under the FIPS 140-3 module v1.0.0, which doesn't support
// ML-DSA. The parsed certificate has PublicKeyAlgorithm set to
// UnknownPublicKeyAlgorithm and a nil PublicKey, so callers can inspect the
// rest of the certificate without erroring.
export function test_parse_mldsa_certificate_fips140v1_0(mutable t: &testing::T) {
    for tt in (([struct { name: string, pem: string }]) { struct { name: string, pem: string } { name: "ML-DSA-44", pem: rfc9881_example_certificate_mldsa44 }, struct { name: string, pem: string } { name: "ML-DSA-65", pem: rfc9881_example_certificate_mldsa65 }, struct { name: string, pem: string } { name: "ML-DSA-87", pem: rfc9881_example_certificate_mldsa87 } }) {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (cert, err) = parse_certificate(pem_decode(t, tt.pem))
            if err != nil {
                t.fatalf("ParseCertificate failed: %v", err)
            }
            if cert.public_key_algorithm != unknown_public_key_algorithm {
                t.errorf("PublicKeyAlgorithm = %v, want UnknownPublicKeyAlgorithm", cert.public_key_algorithm)
            }
            if cert.public_key != nil {
                t.errorf("PublicKey = %v, want nil", cert.public_key)
            }
            if cert.subject.common_name == "" {
                t.error("Subject.CommonName is empty; expected the certificate to be parsed")
            }
        })
    }
}

// test_mldsa_unavailable_errors_not_panics asserts that the public x509 entry
// points return errors (rather than panicking) when ML-DSA is unavailable.
// The mldsa package documents that "methods are unreachable" on v1.0.0; this
// test ensures x509 callers stay on the error path.
export function test_mldsa_unavailable_errors_not_panics(mutable t: &testing::T) {
    let (cert, err) = parse_certificate(pem_decode(t, rfc9881_example_certificate_mldsa44))
    if err != nil {
        t.fatalf("ParseCertificate failed: %v", err)
    }
    {
        let (_, err) = parse_pkix_public_key(cert.raw_subject_public_key_info)
        if err == nil {
            t.error("ParsePKIXPublicKey: expected error, got nil")
        }
    }
    for tt in (([struct { name: string, pem: string }]) { struct { name: string, pem: string } { name: "ML-DSA-44", pem: rfc9881_example_private_key_mldsa44 }, struct { name: string, pem: string } { name: "ML-DSA-65", pem: rfc9881_example_private_key_mldsa65 }, struct { name: string, pem: string } { name: "ML-DSA-87", pem: rfc9881_example_private_key_mldsa87 } }) {
        t.run(tt.name, function(mutable t: &testing::T) {
            {
                let (_, err) = parse_pkcs8_private_key(pem_decode(t, tt.pem))
                if err == nil {
                    t.error("ParsePKCS8PrivateKey: expected error, got nil")
                }
            }
        })
    }
}
