// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/x509/hybrid_pool_test.x
module x509_test

import crypto.ecdsa
import crypto.elliptic
import crypto.rand
import crypto.tls
import crypto.x509
import crypto.x509.pkix
import internal.testenv
import math.big
import runtime
import testing
import time

export function test_hybrid_pool(mutable t: &testing::T) {
    t.parallel()
    if not (runtime::GOOS == "windows" or runtime::GOOS == "darwin" or runtime::GOOS == "ios") {
        t.skipf("platform verifier not available on %s", runtime::GOOS)
    }
    if not testenv::has_external_network() {
        t.skip()
    }
    if runtime::GOOS == "windows" {
        let deadline = time::now().add(time::SECOND * 10)
        let mutable next_sleep = 10 * time::MILLISECOND
        {
            let mutable i = 0
            loop {
                let (mutable c, err) = tls::dial("tcp", "google.com:443", nil)
                if err == nil {
                    c.close()
                    break
                }
                next_sleep = next_sleep * (i as time::Duration)
                if time::until(deadline) < next_sleep {
                    t.fatal("windows root pool appears to be in an uninitialized state (missing root that chains to google.com)")
                }
                time::sleep(next_sleep)
                i += 1
            }
        }
    }
    let (mutable c, mutable err) = tls::dial("tcp", "google.com:443", &tls::Config { insecure_skip_verify: true })
    if err != nil {
        t.fatalf("tls connection failed: %s", err)
    }
    let mutable goog_chain = c.connection_state().peer_certificates
    let root_tmpl = &x509::Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "Go test root" },
        is_ca: true,
        basic_constraints_valid: true,
        not_before: time::now().add(-time::HOUR),
        not_after: time::now().add(time::HOUR * 10),
    }
    let (mutable k, _re_0_1) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    err = _re_0_1
    if err != nil {
        t.fatalf("failed to generate test key: %s", err)
    }
    let (root_der, _re_1_1) = x509::create_certificate(rand::reader, root_tmpl, root_tmpl, k.public(), k)
    err = _re_1_1
    if err != nil {
        t.fatalf("failed to create test cert: %s", err)
    }
    let (root, _re_2_1) = x509::parse_certificate(root_der)
    err = _re_2_1
    if err != nil {
        t.fatalf("failed to parse test cert: %s", err)
    }
    let (mutable pool, _re_3_1) = x509::system_cert_pool()
    err = _re_3_1
    if err != nil {
        t.fatalf("SystemCertPool failed: %s", err)
    }
    let opts = x509::VerifyOptions { roots: pool }
    (_, err) = goog_chain[0].verify(opts)
    if err != nil {
        t.fatalf("verification failed for google.com chain (system only pool): %s", err)
    }
    pool.add_cert(root)
    (_, err) = goog_chain[0].verify(opts)
    if err != nil {
        t.fatalf("verification failed for google.com chain (hybrid pool): %s", err)
    }
    let cert_tmpl = &x509::Certificate {
        serial_number: big::new_int(1),
        not_before: time::now().add(-time::HOUR),
        not_after: time::now().add(time::HOUR * 10),
        dns_names: ["example.com"],
    }
    let (cert_der, _re_4_1) = x509::create_certificate(rand::reader, cert_tmpl, root_tmpl, k.public(), k)
    err = _re_4_1
    if err != nil {
        t.fatalf("failed to create test cert: %s", err)
    }
    let (mutable cert, _re_5_1) = x509::parse_certificate(cert_der)
    err = _re_5_1
    if err != nil {
        t.fatalf("failed to parse test cert: %s", err)
    }
    (_, err) = cert.verify(opts)
    if err != nil {
        t.fatalf("verification failed for custom chain (hybrid pool): %s", err)
    }
}
