// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || (js && wasm) || netbsd || openbsd || wasip1

// Translated from go1.27.5 src/os/sys_bsd.go
module os

import syscall
import unsafe as _

//go:linkname hostname_inner os.hostname
function hostname_inner() -> (string, Error) {
    let mutable name: string = ""
    let mutable err: Error = nil
    (name, err) = syscall::sysctl("kern.hostname")
    if err != nil {
        return ("", new_syscall_error("sysctl kern.hostname", err))
    }
    return (name, nil)
}
