// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/security_linux.x
module runtime

import unsafe as _

//x:linkname init_secure_mode runtime.initSecureMode
function init_secure_mode() {
}

//x:linkname is_secure_mode runtime.isSecureMode
function is_secure_mode() -> boolean {
    return secure_mode
}
