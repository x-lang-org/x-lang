// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/os/executable_solaris.x
module os

import syscall
import unsafe as _

//x:linkname executable_path os.executablePath
let mutable executable_path: string

//x:linkname init_cwd os.initCwd
let mutable init_cwd

//x:linkname init_cwd_err os.initCwdErr
let mutable init_cwd_err

//x:linkname executable_inner os.executable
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
