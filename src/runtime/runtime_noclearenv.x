// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !linux

// X 0.0.3 — src/runtime/runtime_noclearenv.x
module runtime

import unsafe as _

//x:linkname syscall_runtime_clearenv syscall.runtimeClearenv
function syscall_runtime_clearenv(env: {string: integer}) {
    for k in env.keys() {
        syscall_runtime_unsetenv(k)
    }
}
