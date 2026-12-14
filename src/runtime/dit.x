// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/dit.go
module runtime

import internal.runtime.sys
import unsafe as _

//go:linkname dit_set_enabled crypto/subtle.setDITEnabled
function dit_set_enabled() -> boolean {
    let mutable g = getg()
    g.dit_wanted = true
    g.m.dit_enabled = true
    return sys::enable_dit()
}

//go:linkname dit_set_disabled crypto/subtle.setDITDisabled
function dit_set_disabled() {
    let mutable g = getg()
    g.dit_wanted = false
    g.m.dit_enabled = false
    sys::disable_dit()
}
