// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (windows && !amd64) || !windows

// X 0.0.3 — src/runtime/tls_stub.x
module runtime

import unsafe as _

//x:linkname os_setup_tls runtime.osSetupTLS
//x:nosplit
function os_setup_tls(mp: &M_inner) {
}
