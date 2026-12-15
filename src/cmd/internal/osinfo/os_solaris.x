// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Supporting definitions for os_uname.go on Solaris.

// X 0.0.2 — src/cmd/internal/osinfo/os_solaris.x
module osinfo

import syscall
import unsafe

struct Utsname {
    export sysname: [byte; 257],
    export nodename: [byte; 257],
    export release: [byte; 257],
    export version: [byte; 257],
    export machine: [byte; 257],
}

let mutable proc_uname: uintptr

//x:linkname rawsysvicall6 runtime.syscall_rawsysvicall6
extern function rawsysvicall6(fn: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (syscall::Errno, syscall::Errno, syscall::Errno)

function uname(buf: &Utsname) -> Error {
    let (_, _, errno) = rawsysvicall6((&proc_uname) as unsafe::Pointer as uintptr, 1, buf as unsafe::Pointer as uintptr, 0, 0, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//x:cgo_import_dynamic libc_uname uname "libc.so"
//x:linkname proc_uname libc_uname
