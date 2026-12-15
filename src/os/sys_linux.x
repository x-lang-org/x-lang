// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/os/sys_linux.x
module os

import runtime
import syscall
import unsafe as _

//x:linkname hostname_inner os.hostname
function hostname_inner() -> (string, Error) {
    let mutable name: string = ""
    let mutable err: Error = nil
    let mutable un = syscall::Utsname {}
    err = syscall::uname(&un)
    let mutable buf: [byte; 512] = ([byte; 512])::zero()
    for (i, b) in un.nodename[..] {
        buf[i] = b as uint8
        if b == 0 {
            name = buf[..<i] as string
            break
        }
    }
    if err == nil and name.length() > 0 and name.length() < 64 {
        return (name, nil)
    }
    if runtime::GOOS == "android" {
        if name != "" {
            return (name, nil)
        }
        return ("localhost", nil)
    }
    let (mutable f, _re_0_1) = open("/proc/sys/kernel/hostname")
    err = _re_0_1
    if err != nil {
        return ("", err)
    }
    defer f.close()
    let (mutable n, _re_1_1) = f.read(buf[..])
    err = _re_1_1
    if err != nil {
        return ("", err)
    }
    if n > 0 and buf[n - 1] == '\n' {
        n -= 1
    }
    return (buf[..<n] as string, nil)
}
