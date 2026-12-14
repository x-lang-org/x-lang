// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/indicator.go
module fips140

import unsafe as _

//go:linkname get_indicator crypto/internal/fips140.getIndicator
extern function get_indicator() -> uint8

//go:linkname set_indicator crypto/internal/fips140.setIndicator
extern function set_indicator(_: uint8)

const INDICATOR_UNSET: uint8 = 0

const INDICATOR_FALSE: uint8 = 1

const INDICATOR_TRUE: uint8 = 2

//go:linkname reset_service_indicator crypto/internal/fips140.ResetServiceIndicator
// reset_service_indicator clears the service indicator for the running task.
export function reset_service_indicator() {
    set_indicator(INDICATOR_UNSET)
}

//go:linkname service_indicator crypto/internal/fips140.ServiceIndicator
// service_indicator returns true if and only if all services invoked by this
// task since the last ResetServiceIndicator call are approved.
// If ResetServiceIndicator was not called before by this task, its return
// value is undefined.
export function service_indicator() -> boolean {
    return get_indicator() == INDICATOR_TRUE
}

//go:linkname record_approved crypto/internal/fips140.RecordApproved
// record_approved is an internal function that records the use of an approved
// service. It does not override RecordNonApproved calls in the same span.
// It should be called by exposed functions that perform a whole cryptographic
// alrgorithm (e.g. by Sum, not by New, unless a cryptographic Instantiate
// algorithm is performed) and should be called after any checks that may cause
// the function to error out or panic.
export function record_approved() {
    if get_indicator() == INDICATOR_UNSET {
        set_indicator(INDICATOR_TRUE)
    }
}

//go:linkname record_non_approved crypto/internal/fips140.RecordNonApproved
// record_non_approved is an internal function that records the use of a
// non-approved service. It overrides any RecordApproved calls in the same span.
export function record_non_approved() {
    set_indicator(INDICATOR_FALSE)
}
