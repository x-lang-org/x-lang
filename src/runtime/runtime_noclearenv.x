// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux

// Translated from go1.27.5 src/runtime/runtime_noclearenv.go
module runtime

import unsafe as _

//go:linkname syscall_runtime_clearenv syscall.runtimeClearenv
function syscall_runtime_clearenv(env: {string: integer}) {
    for k in env.keys() {
        syscall_runtime_unsetenv(k)
    }
}
