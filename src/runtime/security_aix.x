// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/security_aix.go
module runtime

// secure_mode is only ever mutated in schedinit, so we don't need to worry about
// synchronization primitives.
let mutable secure_mode: boolean = false

function init_secure_mode() {
    secure_mode = not (getuid() == geteuid() and getgid() == getegid())
}

function is_secure_mode() -> boolean {
    return secure_mode
}
