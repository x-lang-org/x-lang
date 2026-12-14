// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (windows && !amd64) || !windows

// Translated from go1.27.5 src/runtime/tls_stub.go
module runtime

import unsafe as _

//go:linkname os_setup_tls runtime.osSetupTLS
//go:nosplit
function os_setup_tls(mp: &M) {
}
