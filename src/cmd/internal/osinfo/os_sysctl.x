// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/cmd/internal/osinfo/os_sysctl.go
module osinfo

import strings
import syscall

// version returns the OS version name/number.
export function version() -> (string, Error) {
    let (sysname, mutable err) = syscall::sysctl("kern.ostype")
    if err != nil {
        return ("", err)
    }
    let mutable release: string = ""
    (release, err) = syscall::sysctl("kern.osrelease")
    if err != nil {
        return ("", err)
    }
    let mutable version: string = ""
    (version, err) = syscall::sysctl("kern.version")
    if err != nil {
        return ("", err)
    }
    version = strings::replace_all(version, "\n", " ")
    version = strings::replace_all(version, "\t", " ")
    version = strings::trim_space(version)
    let mutable machine: string = ""
    (machine, err) = syscall::sysctl("hw.machine")
    if err != nil {
        return ("", err)
    }
    let ret = sysname + " " + release + " " + version + " " + machine
    return (ret, nil)
}
