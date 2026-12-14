// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Plan 9 environment variables.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/plan9/env_plan9.go
module plan9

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
