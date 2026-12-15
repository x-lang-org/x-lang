// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/fipsbypass.x
module runtime

import unsafe as _

//x:linkname fips140_set_bypass crypto/fips140.setBypass
function fips140_set_bypass() {
    getg_inner().fips_only_bypass = true
}

//x:linkname fips140_unset_bypass crypto/fips140.unsetBypass
function fips140_unset_bypass() {
    getg_inner().fips_only_bypass = false
}

//x:linkname fips140_is_bypassed crypto/fips140.isBypassed
function fips140_is_bypassed() -> boolean {
    return getg_inner().fips_only_bypass
}
