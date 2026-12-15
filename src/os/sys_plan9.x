// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/os/sys_plan9.x
module os

import unsafe as _

//x:linkname hostname_inner os.hostname
function hostname_inner() -> (string, Error) {
    let mutable err: Error = nil
    let (mutable f, _re_0_1) = open("#c/sysname")
    err = _re_0_1
    if err != nil {
        return ("", err)
    }
    defer f.close()
    let mutable buf: [byte; 128] = ([byte; 128])::zero()
    let (n, _re_1_1) = f.read(buf[..<buf.length() - 1])
    err = _re_1_1
    if err != nil {
        return ("", err)
    }
    if n > 0 {
        buf[n] = 0
    }
    return (buf[0..<n] as string, nil)
}
