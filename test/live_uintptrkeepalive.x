// errorcheck -0 -m -live -std
//x:build !windows && !js && !wasip1
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis and liveness inferred for uintptrkeepalive functions.
//
// This behavior is enabled automatically for function declarations with no
// bodies (assembly, linkname), as well as explicitly on complete functions
// with //go:uintptrkeepalive.
//
// This is most important for syscall.Syscall (and similar functions), so we
// test it explicitly.

// X 0.0.1 — test/live_uintptrkeepalive.x
module p

import syscall
import unsafe

extern function implicit(_: uintptr)

//x:uintptrkeepalive
//x:nosplit
function explicit(_: uintptr) {
}

function autotmp_implicit() {
    let mutable t: integer = 0
    implicit((&t) as unsafe::Pointer as uintptr)
}

function autotmp_explicit() {
    let mutable t: integer = 0
    explicit((&t) as unsafe::Pointer as uintptr)
}

function autotmp_syscall() {
    let mutable v: integer = 0
    syscall::syscall(0, 1, (&v) as unsafe::Pointer as uintptr, 2)
}

function local_implicit() {
    let mutable t: integer = 0
    let p = (&t) as unsafe::Pointer
    implicit(p as uintptr)
}

function local_explicit() {
    let mutable t: integer = 0
    let p = (&t) as unsafe::Pointer
    explicit(p as uintptr)
}

function local_syscall() {
    let mutable v: integer = 0
    let p = (&v) as unsafe::Pointer
    syscall::syscall(0, 1, p as uintptr, 2)
}
