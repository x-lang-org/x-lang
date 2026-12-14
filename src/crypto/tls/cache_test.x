// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/cache_test.go
module tls

import encoding.pem
import runtime
import testing
import time
import crypto.x509

export function test_weak_cert_cache(mutable t: &testing::T) {
    let mutable wcc = WeakCertCache {}
    let (p, _) = pem::decode(TEST_RSA2048_CERT_PEM as [byte])
    if p == nil {
        t.common.fatal("Failed to decode certificate")
    }
    let (mutable cert_a, mutable err) = wcc.new_cert(p.bytes)
    if err != nil {
        t.common.fatalf("newCert failed: %s", err)
    }
    let mutable cert_b: &x509::Certificate = nil
    (cert_b, err) = wcc.new_cert(p.bytes)
    if err != nil {
        t.common.fatalf("newCert failed: %s", err)
    }
    if cert_a != cert_b {
        t.common.fatal("newCert returned a unique reference for a duplicate certificate")
    }
    {
        let (_, ok) = wcc.map.load(p.bytes as string)
        if not ok {
            t.common.fatal("cache does not contain expected entry")
        }
    }
    let timeout_ref_check = function(mutable t: &testing::T, key: string, present: boolean) {
        t.common.helper()
        let timeout = time::after(4 * time::SECOND)
        loop {
            wait race {
                timeout.receive() => {
                    t.common.fatal("timed out waiting for expected ref count")
                }
                _ => {
                    let (_, ok) = wcc.map.load(key)
                    if ok == present {
                        return
                    }
                }
            }
            runtime::gosched()
        }
    }
    runtime::keep_alive(cert_a)
    cert_a = nil
    runtime::gc()
    timeout_ref_check(t, p.bytes as string, true)
    runtime::keep_alive(cert_b)
    cert_b = nil
    runtime::gc()
    timeout_ref_check(t, p.bytes as string, false)
}
