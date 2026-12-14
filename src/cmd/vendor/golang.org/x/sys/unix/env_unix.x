// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris || zos
// Unix environment variables.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/env_unix.go
module unix

import syscall
import unsafe as _

//go:linkname getenv golang.org/x/sys/unix.Getenv
export function getenv(key: string) -> (string, boolean) {
    return syscall::getenv(key)
}

//go:linkname setenv golang.org/x/sys/unix.Setenv
export function setenv(key: string, value: string) -> Error {
    return syscall::setenv(key, value)
}

//go:linkname clearenv golang.org/x/sys/unix.Clearenv
export function clearenv() {
    syscall::clearenv()
}

//go:linkname environ golang.org/x/sys/unix.Environ
export function environ() -> [string] {
    return syscall::environ()
}

//go:linkname unsetenv golang.org/x/sys/unix.Unsetenv
export function unsetenv(key: string) -> Error {
    return syscall::unsetenv(key)
}
