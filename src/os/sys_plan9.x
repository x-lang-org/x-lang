// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/sys_plan9.go
module os

import unsafe as _

//go:linkname hostname_inner os.hostname
function hostname_inner() -> (string, Error) {
    let mutable err: Error = nil
    let mutable f: &File = nil
    (f, err) = open("#c/sysname")
    if err != nil {
        return ("", err)
    }
    defer f.close()
    let mutable buf: [byte; 128] = ([byte; 128])::zero()
    let mutable n: integer = 0
    (n, err) = f.read(buf[..<buf.length() - 1])
    if err != nil {
        return ("", err)
    }
    if n > 0 {
        buf[n] = 0
    }
    return (buf[0..<n] as string, nil)
}
