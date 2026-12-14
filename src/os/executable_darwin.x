// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/os/executable_darwin.x
module os

import errors
import unsafe as _

//x:linkname executable_path os.executablePath
let mutable executable_path: string

//x:linkname init_cwd os.initCwd
let mutable init_cwd

//x:linkname init_cwd_err os.initCwdErr
let mutable init_cwd_err

//x:linkname executable_inner os.executable
function executable_inner() -> (string, Error) {
    let mutable ep = executable_path
    if ep.length() == 0 {
        return (ep, errors::new("cannot find executable path"))
    }
    if ep[0] != '/' {
        if init_cwd_err != nil {
            return (ep, init_cwd_err)
        }
        if ep.length() > 2 and ep[0..<2] == "./" {
            ep = ep[2..]
        }
        ep = init_cwd + "/" + ep
    }
    return (ep, nil)
}
