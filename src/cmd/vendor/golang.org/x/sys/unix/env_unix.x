// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris || zos
// Unix environment variables.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/env_unix.go
module unix

import syscall

export function getenv(key: string) -> (string, boolean) {
    return syscall::getenv(key)
}

export function setenv(key: string, value: string) -> Error {
    return syscall::setenv(key, value)
}

export function clearenv() {
    syscall::clearenv()
}

export function environ() -> [string] {
    return syscall::environ()
}

export function unsetenv(key: string) -> Error {
    return syscall::unsetenv(key)
}
