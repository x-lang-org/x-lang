// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/cert_pool_test.go
module x509

import testing

export function test_cert_pool_equal(mutable t: &testing::T) {
    let tc = &Certificate { raw: [1, 2, 3], raw_subject: [2] }
    let other_tc = &Certificate { raw: [9, 8, 7], raw_subject: [8] }
    let empty_pool = new_cert_pool()
    let mutable non_system_populated = new_cert_pool()
    non_system_populated.add_cert(tc)
    let mutable non_system_populated_alt = new_cert_pool()
    non_system_populated_alt.add_cert(other_tc)
    let (empty_system, mutable err) = system_cert_pool()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable populated_system: &CertPool = nil
    (populated_system, err) = system_cert_pool()
    if err != nil {
        t.common.fatal(err)
    }
    populated_system.add_cert(tc)
    let mutable populated_system_alt: &CertPool = nil
    (populated_system_alt, err) = system_cert_pool()
    if err != nil {
        t.common.fatal(err)
    }
    populated_system_alt.add_cert(other_tc)
    let tests: [struct { name: string, a: &CertPool, b: &CertPool, equal: boolean }] = [struct { name: string, a: &CertPool, b: &CertPool, equal: boolean } {
        name: "two empty pools",
        a: empty_pool,
        b: empty_pool,
        equal: true,
    }, struct { name: string, a: &CertPool, b: &CertPool, equal: boolean } {
        name: "one empty pool, one populated pool",
        a: empty_pool,
        b: non_system_populated,
        equal: false,
    }, struct { name: string, a: &CertPool, b: &CertPool, equal: boolean } {
        name: "two populated pools",
        a: non_system_populated,
        b: non_system_populated,
        equal: true,
    }, struct { name: string, a: &CertPool, b: &CertPool, equal: boolean } {
        name: "two populated pools, different content",
        a: non_system_populated,
        b: non_system_populated_alt,
        equal: false,
    }, struct { name: string, a: &CertPool, b: &CertPool, equal: boolean } {
        name: "two empty system pools",
        a: empty_system,
        b: empty_system,
        equal: true,
    }, struct { name: string, a: &CertPool, b: &CertPool, equal: boolean } {
        name: "one empty system pool, one populated system pool",
        a: empty_system,
        b: populated_system,
        equal: false,
    }, struct { name: string, a: &CertPool, b: &CertPool, equal: boolean } {
        name: "two populated system pools",
        a: populated_system,
        b: populated_system,
        equal: true,
    }, struct { name: string, a: &CertPool, b: &CertPool, equal: boolean } {
        name: "two populated pools, different content",
        a: populated_system,
        b: populated_system_alt,
        equal: false,
    }, struct { name: string, a: &CertPool, b: &CertPool, equal: boolean } {
        name: "two nil pools",
        a: nil,
        b: nil,
        equal: true,
    }, struct { name: string, a: &CertPool, b: &CertPool, equal: boolean } {
        name: "one nil pool, one empty pool",
        a: nil,
        b: empty_pool,
        equal: false,
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let equal = tc.a.equal(tc.b)
            if equal != tc.equal {
                t.common.errorf("Unexpected Equal result: got %t, want %t", equal, tc.equal)
            }
        })
    }
}
