// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Plan 9 environment variables.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/plan9/env_plan9.go
module plan9

import syscall as syscall_pkg
import unsafe as _

//go:linkname getenv golang.org/x/sys/plan9.Getenv
export function getenv(key: string) -> (string, boolean) {
    return syscall_pkg::getenv(key)
}

//go:linkname setenv golang.org/x/sys/plan9.Setenv
export function setenv(key: string, value: string) -> Error {
    return syscall_pkg::setenv(key, value)
}

//go:linkname clearenv golang.org/x/sys/plan9.Clearenv
export function clearenv() {
    syscall_pkg::clearenv()
}

//go:linkname environ golang.org/x/sys/plan9.Environ
export function environ() -> [string] {
    return syscall_pkg::environ()
}

//go:linkname unsetenv golang.org/x/sys/plan9.Unsetenv
export function unsetenv(key: string) -> Error {
    return syscall_pkg::unsetenv(key)
}
