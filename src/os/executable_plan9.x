// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build plan9

// X 0.0.2 — src/os/executable_plan9.x
module os

import internal.strconv
import syscall
import unsafe as _

//x:linkname executable_inner os.executable
function executable_inner() -> (string, Error) {
    let fn = "/proc/" + strconv::itoa(getpid()) + "/text"
    let (mutable f, err) = open(fn)
    if err != nil {
        return ("", err)
    }
    defer f.close()
    return syscall::fd2path(f.fd() as integer)
}
