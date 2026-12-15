// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/dit.x
module runtime

import internal.runtime.sys
import unsafe as _

//x:linkname dit_set_enabled crypto/subtle.setDITEnabled
function dit_set_enabled() -> boolean {
    let mutable g = getg_inner()
    g.dit_wanted = true
    g.m.dit_enabled = true
    return sys::enable_dit()
}

//x:linkname dit_set_disabled crypto/subtle.setDITDisabled
function dit_set_disabled() {
    let mutable g = getg_inner()
    g.dit_wanted = false
    g.m.dit_enabled = false
    sys::disable_dit()
}
