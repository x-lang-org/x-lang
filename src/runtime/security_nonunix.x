// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !unix

// X 0.0.1 — src/runtime/security_nonunix.x
module runtime

import unsafe as _

//x:linkname is_secure_mode runtime.isSecureMode
function is_secure_mode() -> boolean {
    return false
}

function secure() {
}
