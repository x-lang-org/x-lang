// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/runtime/security_unix.x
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

//x:linkname secure_env runtime.secureEnv
function secure_env() {
    let mutable has_traceback: boolean = false
    {
        let mutable i = 0
        while i < envs_inner.length() {
            if stringslite::has_prefix(envs_inner[i], "GOTRACEBACK=") {
                has_traceback = true
                envs_inner[i] = "GOTRACEBACK=none"
            }
            i += 1
        }
    }
    if not has_traceback {
        envs_inner = envs_inner.appending("GOTRACEBACK=none")
    }
}
