// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/security_unix.go
module runtime

import internal.stringslite
import unsafe as _

function secure() {
    init_secure_mode()
    if not is_secure_mode() {
        return
    }
    secure_env()
}

//go:linkname secure_env runtime.secureEnv
function secure_env() {
    let mutable has_traceback: boolean = false
    {
        let mutable i = 0
        while i < envs.length() {
            if stringslite::has_prefix(envs[i], "GOTRACEBACK=") {
                has_traceback = true
                envs[i] = "GOTRACEBACK=none"
            }
            i += 1
        }
    }
    if not has_traceback {
        envs = envs.appending("GOTRACEBACK=none")
    }
}
