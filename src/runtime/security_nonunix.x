// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !unix

// Translated from go1.27.5 src/runtime/security_nonunix.go
module runtime

import unsafe as _

//go:linkname is_secure_mode runtime.isSecureMode
function is_secure_mode() -> boolean {
    return false
}

function secure() {
}
