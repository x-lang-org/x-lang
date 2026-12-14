// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/executable_solaris.go
module os

import syscall
import unsafe as _

//go:linkname executable_path os.executablePath
let mutable executable_path: string

//go:linkname init_cwd os.initCwd
let mutable init_cwd

//go:linkname init_cwd_err os.initCwdErr
let mutable init_cwd_err

//go:linkname executable_inner os.executable
function executable_inner() -> (string, Error) {
    let mutable path = executable_path
    if path.length() == 0 {
        let (path, err) = syscall::getexecname()
        if err != nil {
            return (path, err)
        }
    }
    if path.length() > 0 and path[0] != '/' {
        if init_cwd_err != nil {
            return (path, init_cwd_err)
        }
        if path.length() > 2 and path[0..<2] == "./" {
            path = path[2..]
        }
        return (init_cwd + "/" + path, nil)
    }
    return (path, nil)
}
