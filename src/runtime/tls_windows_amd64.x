// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/tls_windows_amd64.go
module runtime

import unsafe as _

//go:linkname os_setup_tls runtime.osSetupTLS
// os_setup_tls is called by needm to set up TLS for non-Go threads.
// Defined in assembly.
extern function os_setup_tls(mp: &M)
