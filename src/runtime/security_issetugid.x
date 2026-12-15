// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd || illumos || netbsd || openbsd || solaris

// X 0.0.2 — src/runtime/security_issetugid.x
module runtime

import unsafe as _

//x:linkname secure_mode runtime.secureMode
// secure_mode is only ever mutated in schedinit, so we don't need to worry about
// synchronization primitives.
let mutable secure_mode: boolean

//x:linkname init_secure_mode runtime.initSecureMode
function init_secure_mode() {
    secure_mode = issetugid() == 1
}

//x:linkname is_secure_mode runtime.isSecureMode
function is_secure_mode() -> boolean {
    return secure_mode
}
