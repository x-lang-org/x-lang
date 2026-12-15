// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd || netbsd || openbsd

// X 0.0.1 — src/cmd/internal/osinfo/os_sysctl.x
module osinfo

import strings
import syscall

// version returns the OS version name/number.
export function version() -> (string, Error) {
    let (sysname, mutable err) = syscall::sysctl("kern.ostype")
    if err != nil {
        return ("", err)
    }
    let (release, _re_0_1) = syscall::sysctl("kern.osrelease")
    err = _re_0_1
    if err != nil {
        return ("", err)
    }
    let (mutable version, _re_1_1) = syscall::sysctl("kern.version")
    err = _re_1_1
    if err != nil {
        return ("", err)
    }
    version = strings::replace_all(version, "\n", " ")
    version = strings::replace_all(version, "\t", " ")
    version = strings::trim_space(version)
    let (machine, _re_2_1) = syscall::sysctl("hw.machine")
    err = _re_2_1
    if err != nil {
        return ("", err)
    }
    let ret = sysname + " " + release + " " + version + " " + machine
    return (ret, nil)
}
