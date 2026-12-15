// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux

// X 0.0.3 — src/runtime/runtime_clearenv.x
module runtime

import unsafe

//x:linkname cx_clearenv runtime._cx_clearenv
let mutable cx_clearenv: unsafe::Pointer

// Clear the C environment if cx is loaded.
function clearenv_c() {
    if cx_clearenv == nil {
        return
    }
    asmcxcall(cx_clearenv, nil)
}

//x:linkname syscall_runtime_clearenv syscall.runtimeClearenv
function syscall_runtime_clearenv(env: {string: integer}) {
    clearenv_c()
    {
        let (_, ok) = env["GODEBUG"]
        if ok {
            godebug_env.store(nil)
            godebug_notify(true)
        }
    }
}
