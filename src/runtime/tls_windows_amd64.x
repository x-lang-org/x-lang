// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/tls_windows_amd64.x
module runtime

import unsafe as _

//x:linkname os_setup_tls runtime.osSetupTLS
// os_setup_tls is called by needm to set up TLS for non-Go threads.
// Defined in assembly.
extern function os_setup_tls(mp: &M_inner)
