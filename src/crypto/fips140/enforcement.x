// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/fips140/enforcement.go
module fips140

import internal.godebug
import unsafe as _

//go:linkname without_enforcement crypto/fips140.WithoutEnforcement
// without_enforcement disables strict FIPS 140-3 enforcement while executing f.
// Calling WithoutEnforcement without strict enforcement enabled
// (GODEBUG=fips140=only is not set or already inside of a call to
// WithoutEnforcement) is a no-op.
// WithoutEnforcement is inherited by any tasks spawned while executing f.
// As this disables enforcement, it should be applied carefully to tightly
// scoped functions.
export function without_enforcement(f: () -> unit) {
    if not enabled() or not enforced() {
        f()
        return
    }
    set_bypass()
    defer unset_bypass()
    f()
}

//go:linkname enabled_inner crypto/fips140.enabled
let enabled_inner = godebug::new("fips140").value() == "only"

//go:linkname enforced crypto/fips140.Enforced
// enforced indicates if strict FIPS 140-3 enforcement is enabled. Strict
// enforcement is enabled when a program is run with GODEBUG=fips140=only and
// enforcement has not been disabled by a call to `without_enforcement`.
export function enforced() -> boolean {
    return enabled_inner and not is_bypassed()
}

//go:linkname set_bypass crypto/fips140.setBypass
extern function set_bypass()

//go:linkname is_bypassed crypto/fips140.isBypassed
extern function is_bypassed() -> boolean

//go:linkname unset_bypass crypto/fips140.unsetBypass
extern function unset_bypass()
