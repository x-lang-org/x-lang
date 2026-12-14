// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build plan9

// Translated from go1.27.5 src/os/executable_plan9.go
module os

import internal.strconv
import syscall
import unsafe as _

//go:linkname executable_inner os.executable
function executable_inner() -> (string, Error) {
    let fn = "/proc/" + strconv::itoa(getpid()) + "/text"
    let (mutable f, err) = open(fn)
    if err != nil {
        return ("", err)
    }
    defer f.close()
    return syscall::fd2path(f.fd() as integer)
}
