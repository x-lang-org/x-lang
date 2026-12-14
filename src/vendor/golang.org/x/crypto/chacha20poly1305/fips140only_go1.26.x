// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build go1.26

// Translated from go1.27.5 src/vendor/golang.org/x/crypto/chacha20poly1305/fips140only_go1.26.go
module chacha20poly1305

import crypto.fips140
import unsafe as _

//go:linkname fips140_enforced golang.org/x/crypto/chacha20poly1305.fips140Enforced
function fips140_enforced() -> boolean {
    return fips140::enforced()
}
