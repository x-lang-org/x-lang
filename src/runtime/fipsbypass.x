// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/fipsbypass.go
module runtime

import unsafe as _

//go:linkname fips140_set_bypass crypto/fips140.setBypass
function fips140_set_bypass() {
    getg().fips_only_bypass = true
}

//go:linkname fips140_unset_bypass crypto/fips140.unsetBypass
function fips140_unset_bypass() {
    getg().fips_only_bypass = false
}

//go:linkname fips140_is_bypassed crypto/fips140.isBypassed
function fips140_is_bypassed() -> boolean {
    return getg().fips_only_bypass
}
