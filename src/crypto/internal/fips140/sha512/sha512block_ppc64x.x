// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (ppc64 || ppc64le) && !purego

// Translated from go1.27.5 src/crypto/internal/fips140/sha512/sha512block_ppc64x.go
module sha512

import crypto.internal.fips140deps.godebug
import crypto.internal.impl
import unsafe as _

// The POWER architecture doesn't have a way to turn off SHA-512 support at
// runtime with GODEBUG=cpu.something=off, so introduce a new GODEBUG knob for
// that. It's intentionally only checked at init() time, to avoid the
// performance overhead of checking it on every block.
let mutable ppc64sha512 = godebug::value("#ppc64sha512") != "off"

function init() {
    impl::register("sha512", "POWER8", &ppc64sha512)
}

//go:linkname block_power crypto/internal/fips140/sha512.blockPOWER
//go:noescape
extern function block_power(dig: &Digest, p: [byte])

function block(dig: &Digest, p: [byte]) {
    if ppc64sha512 {
        block_power(dig, p)
    } else {
        block_generic(dig, p)
    }
}
