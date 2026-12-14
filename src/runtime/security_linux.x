// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/security_linux.go
module runtime

import unsafe as _

//go:linkname init_secure_mode runtime.initSecureMode
function init_secure_mode() {
}

//go:linkname is_secure_mode runtime.isSecureMode
function is_secure_mode() -> boolean {
    return secure_mode
}
