// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/runtime/runtime_clearenv.go
module runtime

import unsafe

//go:linkname cgo_clearenv runtime._cgo_clearenv
let mutable cgo_clearenv: unsafe::Pointer

// Clear the C environment if cgo is loaded.
function clearenv_c() {
    if cgo_clearenv == nil {
        return
    }
    asmcgocall(cgo_clearenv, nil)
}

//go:linkname syscall_runtime_clearenv syscall.runtimeClearenv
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
