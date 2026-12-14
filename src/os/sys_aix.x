// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/sys_aix.go
module os

import syscall
import unsafe as _

//go:linkname hostname_inner os.hostname
function hostname_inner() -> (string, Error) {
    let mutable u = syscall::Utsname {}
    {
        let errno = syscall::uname(&u)
        if errno != nil {
            return ("", new_syscall_error("uname", errno))
        }
    }
    let mutable b = ([byte])::with_length(u.nodename.length())
    let mutable i = 0
    while i < u.nodename.length() {
        if u.nodename[i] == 0 {
            break
        }
        b[i] = u.nodename[i] as byte
        i += 1
    }
    return (b[..<i] as string, nil)
}
