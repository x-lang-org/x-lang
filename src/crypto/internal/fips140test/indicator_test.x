// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140test/indicator_test.go
module fipstest

import crypto.internal.fips140
import testing

export function test_indicator(mutable t: &testing::T) {
    fips140::reset_service_indicator()
    if fips140::service_indicator() {
        t.common.error("indicator should be false if no calls are made")
    }
    fips140::reset_service_indicator()
    fips140::record_approved()
    if not fips140::service_indicator() {
        t.common.error("indicator should be true if RecordApproved is called")
    }
    fips140::reset_service_indicator()
    fips140::record_approved()
    fips140::record_approved()
    if not fips140::service_indicator() {
        t.common.error("indicator should be true if RecordApproved is called multiple times")
    }
    fips140::reset_service_indicator()
    fips140::record_non_approved()
    if fips140::service_indicator() {
        t.common.error("indicator should be false if RecordNonApproved is called")
    }
    fips140::reset_service_indicator()
    fips140::record_approved()
    fips140::record_non_approved()
    if fips140::service_indicator() {
        t.common.error("indicator should be false if both RecordApproved and RecordNonApproved are called")
    }
    fips140::reset_service_indicator()
    fips140::record_non_approved()
    fips140::record_approved()
    if fips140::service_indicator() {
        t.common.error("indicator should be false if both RecordNonApproved and RecordApproved are called")
    }
    fips140::reset_service_indicator()
    fips140::record_non_approved()
    let mutable done = Channel<struct {}>::new()
    concurrently { function() {
        fips140::reset_service_indicator()
        fips140::record_approved()
        done.close()
    }() }
    done.receive()
    if fips140::service_indicator() {
        t.common.error("indicator should be false if RecordApproved is called in a different goroutine")
    }
    fips140::reset_service_indicator()
    fips140::record_approved()
    done = Channel<struct {}>::new()
    concurrently { function() {
        fips140::reset_service_indicator()
        fips140::record_non_approved()
        done.close()
    }() }
    done.receive()
    if not fips140::service_indicator() {
        t.common.error("indicator should be true if RecordNonApproved is called in a different goroutine")
    }
}
