// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris || zos
// Unix environment variables.

// X 0.0.3 — src/cmd/vendor/golang.org/x/sys/unix/env_unix.x
module unix

import syscall as syscall_pkg
import unsafe as _

//x:linkname getenv cmd/vendor/golang.org/x/sys/unix.Getenv
export function getenv(key: string) -> (string, boolean) {
    return syscall_pkg::getenv(key)
}

//x:linkname setenv cmd/vendor/golang.org/x/sys/unix.Setenv
export function setenv(key: string, value: string) -> Error {
    return syscall_pkg::setenv(key, value)
}

//x:linkname clearenv cmd/vendor/golang.org/x/sys/unix.Clearenv
export function clearenv() {
    syscall_pkg::clearenv()
}

//x:linkname environ cmd/vendor/golang.org/x/sys/unix.Environ
export function environ() -> [string] {
    return syscall_pkg::environ()
}

//x:linkname unsetenv cmd/vendor/golang.org/x/sys/unix.Unsetenv
export function unsetenv(key: string) -> Error {
    return syscall_pkg::unsetenv(key)
}
