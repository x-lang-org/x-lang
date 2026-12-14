// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Recreate a getsystemcfg syscall handler instead of
// using the one provided by x/sys/unix to avoid having
// the dependency between them. (See golang.org/issue/32102)
// Moreover, this file will be used during the building of
// gccgo's libgo and thus must not used a CGo method.
//go:build aix && gccgo

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/syscall_aix_gccgo.go
module cpu

import syscall
import unsafe as _

//go:linkname gccgo_getsystemcfg golang.org/x/sys/cpu.gccgoGetsystemcfg
// extern getsystemcfg
extern function gccgo_getsystemcfg(label: uint32) -> uint64

function callgetsystemcfg(label: integer) -> (uintptr, syscall::Errno) {
    let mutable r1: uintptr = 0
    let mutable e1: syscall::Errno = 0
    r1 = gccgo_getsystemcfg(label as uint32) as uintptr
    e1 = syscall::get_errno()
    return (r1, e1)
}
