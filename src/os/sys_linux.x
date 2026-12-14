// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/sys_linux.go
module os

import runtime
import syscall
import unsafe as _

//go:linkname hostname_inner os.hostname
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
    let mutable f: &File = nil
    (f, err) = open("/proc/sys/kernel/hostname")
    if err != nil {
        return ("", err)
    }
    defer f.close()
    let mutable n: integer = 0
    (n, err) = f.read(buf[..])
    if err != nil {
        return ("", err)
    }
    if n > 0 and buf[n - 1] == '\n' {
        n -= 1
    }
    return (buf[..<n] as string, nil)
}
