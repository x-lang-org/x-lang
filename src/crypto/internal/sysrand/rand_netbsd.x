// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/sysrand/rand_netbsd.go
module sysrand

import internal.syscall.unix

function read_inner(mutable b: [byte]) -> Error {
    while b.length() > 0 {
        let mutable size = b.length()
        if size > 256 {
            size = 256
        }
        {
            let err = unix::arandom(b[..<size])
            if err != nil {
                return err
            }
        }
        b = b[size..]
    }
    return nil
}
