// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fips140tls controls whether crypto/tls requires FIPS-approved settings.

// Translated from go1.27.5 src/crypto/tls/internal/fips140tls/fipstls.go
module fips140tls

import crypto.fips140
import sync.atomic

let mutable required_inner = atomic::Bool {}

function init() {
    if fips140::enabled() {
        force()
    }
}

// force forces crypto/tls to restrict TLS configurations to FIPS-approved settings.
// By design, this call is impossible to undo (except in tests).
export function force() {
    required_inner.store(true)
}

// required reports whether FIPS-approved settings are required.
// Required is true if FIPS 140-3 mode is enabled with GODEBUG=fips140=on, or if
// the crypto/tls/fipsonly package is imported by a Go+BoringCrypto build.
export function required() -> boolean {
    return required_inner.load()
}

export function testing_only_abandon() {
    required_inner.store(false)
}
