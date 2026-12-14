// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/platform_test.go
module x509

import crypto.ecdsa
import crypto.elliptic
import crypto.rand
import encoding.pem
import math.big
import os
import runtime
import strings
import testing
import time

const ROOT_CERT_PATH = "platform_root_cert.pem"

const ROOT_KEY_PATH = "platform_root_key.pem"

export function test_platform_verifier(mutable t: &testing::T) {
    if runtime::GOOS != "windows" and runtime::GOOS != "darwin" {
        t.common.skip("only tested on windows and darwin")
    }
    let (mutable der, mutable err) = os::read_file(ROOT_CERT_PATH)
    if err != nil {
        t.common.fatalf("failed to read test root: %s", err)
    }
    let (mutable b, _) = pem::decode(der)
    let mutable test_root: &Certificate = nil
    (test_root, err) = parse_certificate(b.bytes)
    if err != nil {
        t.common.fatalf("failed to parse test root: %s", err)
    }
    (der, err) = os::read_file(ROOT_KEY_PATH)
    if err != nil {
        t.common.fatalf("failed to read test key: %s", err)
    }
    (b, _) = pem::decode(der)
    let mutable test_root_key: &ecdsa::PrivateKey = nil
    (test_root_key, err) = parse_ec_private_key(b.bytes)
    if err != nil {
        t.common.fatalf("failed to parse test key: %s", err)
    }
    {
        let (_, err) = test_root.verify(VerifyOptions {})
        if err != nil {
            t.common.skipf("test root is not in trust store, skipping (err: %q)", err)
        }
    }
    let now = time::now()
    let tests: [struct { name: string, cert: &Certificate, self_signed: boolean, dns_name: string, time: time::Time, eku: [ExtKeyUsage], expected_err: string, windows_err: string, macos_err: string }] = [struct { name: string, cert: &Certificate, self_signed: boolean, dns_name: string, time: time::Time, eku: [ExtKeyUsage], expected_err: string, windows_err: string, macos_err: string } { name: "valid", cert: &Certificate {
        serial_number: big::new_int(1),
        dns_names: ["valid.testing.golang.invalid"],
        not_before: now.add(-time::HOUR),
        not_after: now.add(time::HOUR),
        ext_key_usage: [EXT_KEY_USAGE_SERVER_AUTH],
    } }, struct { name: string, cert: &Certificate, self_signed: boolean, dns_name: string, time: time::Time, eku: [ExtKeyUsage], expected_err: string, windows_err: string, macos_err: string } { name: "valid (with name)", cert: &Certificate {
        serial_number: big::new_int(1),
        dns_names: ["valid.testing.golang.invalid"],
        not_before: now.add(-time::HOUR),
        not_after: now.add(time::HOUR),
        ext_key_usage: [EXT_KEY_USAGE_SERVER_AUTH],
    }, dns_name: "valid.testing.golang.invalid" }, struct { name: string, cert: &Certificate, self_signed: boolean, dns_name: string, time: time::Time, eku: [ExtKeyUsage], expected_err: string, windows_err: string, macos_err: string } { name: "valid (with time)", cert: &Certificate {
        serial_number: big::new_int(1),
        dns_names: ["valid.testing.golang.invalid"],
        not_before: now.add(-time::HOUR),
        not_after: now.add(time::HOUR),
        ext_key_usage: [EXT_KEY_USAGE_SERVER_AUTH],
    }, time: now.add(time::MINUTE * 30) }, struct { name: string, cert: &Certificate, self_signed: boolean, dns_name: string, time: time::Time, eku: [ExtKeyUsage], expected_err: string, windows_err: string, macos_err: string } { name: "valid (with eku)", cert: &Certificate {
        serial_number: big::new_int(1),
        dns_names: ["valid.testing.golang.invalid"],
        not_before: now.add(-time::HOUR),
        not_after: now.add(time::HOUR),
        ext_key_usage: [EXT_KEY_USAGE_SERVER_AUTH],
    }, eku: [EXT_KEY_USAGE_SERVER_AUTH] }, struct { name: string, cert: &Certificate, self_signed: boolean, dns_name: string, time: time::Time, eku: [ExtKeyUsage], expected_err: string, windows_err: string, macos_err: string } {
        name: "wrong name",
        cert: &Certificate {
            serial_number: big::new_int(1),
            dns_names: ["valid.testing.golang.invalid"],
            not_before: now.add(-time::HOUR),
            not_after: now.add(time::HOUR),
            ext_key_usage: [EXT_KEY_USAGE_SERVER_AUTH],
        },
        dns_name: "invalid.testing.golang.invalid",
        expected_err: "x509: certificate is valid for valid.testing.golang.invalid, not invalid.testing.golang.invalid",
    }, struct { name: string, cert: &Certificate, self_signed: boolean, dns_name: string, time: time::Time, eku: [ExtKeyUsage], expected_err: string, windows_err: string, macos_err: string } {
        name: "expired (future)",
        cert: &Certificate {
            serial_number: big::new_int(1),
            dns_names: ["valid.testing.golang.invalid"],
            not_before: now.add(-time::HOUR),
            not_after: now.add(time::HOUR),
            ext_key_usage: [EXT_KEY_USAGE_SERVER_AUTH],
        },
        time: now.add(time::HOUR * 2),
        expected_err: "x509: certificate has expired or is not yet valid",
    }, struct { name: string, cert: &Certificate, self_signed: boolean, dns_name: string, time: time::Time, eku: [ExtKeyUsage], expected_err: string, windows_err: string, macos_err: string } {
        name: "expired (past)",
        cert: &Certificate {
            serial_number: big::new_int(1),
            dns_names: ["valid.testing.golang.invalid"],
            not_before: now.add(-time::HOUR),
            not_after: now.add(time::HOUR),
            ext_key_usage: [EXT_KEY_USAGE_SERVER_AUTH],
        },
        time: now.add(time::HOUR * 2),
        expected_err: "x509: certificate has expired or is not yet valid",
    }, struct { name: string, cert: &Certificate, self_signed: boolean, dns_name: string, time: time::Time, eku: [ExtKeyUsage], expected_err: string, windows_err: string, macos_err: string } {
        name: "self-signed",
        cert: &Certificate {
            serial_number: big::new_int(1),
            dns_names: ["valid.testing.golang.invalid"],
            not_before: now.add(-time::HOUR),
            not_after: now.add(time::HOUR),
            ext_key_usage: [EXT_KEY_USAGE_SERVER_AUTH],
        },
        self_signed: true,
        macos_err: "x509: “valid.testing.golang.invalid” certificate is not trusted",
        windows_err: "x509: certificate signed by unknown authority",
    }, struct { name: string, cert: &Certificate, self_signed: boolean, dns_name: string, time: time::Time, eku: [ExtKeyUsage], expected_err: string, windows_err: string, macos_err: string } {
        name: "non-specified KU",
        cert: &Certificate {
            serial_number: big::new_int(1),
            dns_names: ["valid.testing.golang.invalid"],
            not_before: now.add(-time::HOUR),
            not_after: now.add(time::HOUR),
            ext_key_usage: [EXT_KEY_USAGE_SERVER_AUTH],
        },
        eku: [EXT_KEY_USAGE_EMAIL_PROTECTION],
        expected_err: "x509: certificate specifies an incompatible key usage",
    }, struct { name: string, cert: &Certificate, self_signed: boolean, dns_name: string, time: time::Time, eku: [ExtKeyUsage], expected_err: string, windows_err: string, macos_err: string } {
        name: "non-nested KU",
        cert: &Certificate {
            serial_number: big::new_int(1),
            dns_names: ["valid.testing.golang.invalid"],
            not_before: now.add(-time::HOUR),
            not_after: now.add(time::HOUR),
            ext_key_usage: [EXT_KEY_USAGE_EMAIL_PROTECTION],
        },
        macos_err: "x509: “valid.testing.golang.invalid” certificate is not permitted for this usage",
        windows_err: "x509: certificate specifies an incompatible key usage",
    }]
    let mutable leaf_key: &ecdsa::PrivateKey = nil
    (leaf_key, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatalf("ecdsa.GenerateKey failed: %s", err)
    }
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let mutable parent = test_root
            if tc.self_signed {
                parent = tc.cert
            }
            let (cert_der, mutable err) = create_certificate(rand::reader, tc.cert, parent, leaf_key.public(), test_root_key)
            if err != nil {
                t.common.fatalf("CreateCertificate failed: %s", err)
            }
            let mutable cert: &Certificate = nil
            (cert, err) = parse_certificate(cert_der)
            if err != nil {
                t.common.fatalf("ParseCertificate failed: %s", err)
            }
            let mutable opts = VerifyOptions {}
            if tc.dns_name != "" {
                opts.dns_name = tc.dns_name
            }
            if not tc.time.is_zero() {
                opts.current_time = tc.time
            }
            if tc.eku.length() > 0 {
                opts.key_usages = tc.eku
            }
            let mutable expected_err = tc.expected_err
            if runtime::GOOS == "darwin" and tc.macos_err != "" {
                expected_err = tc.macos_err
            } else if runtime::GOOS == "windows" and tc.windows_err != "" {
                expected_err = tc.windows_err
            }
            (_, err) = cert.verify(opts)
            if err != nil and expected_err == "" {
                t.common.errorf("unexpected verification error: %s", err)
            } else if err != nil and not strings::has_prefix(err.error(), expected_err) {
                t.common.errorf("unexpected verification error: got %q, want %q", err.error(), expected_err)
            } else if err == nil and expected_err != "" {
                t.common.errorf("unexpected verification success: want %q", expected_err)
            }
        })
    }
}
