// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/plan9/pwd_plan9.x
module plan9

import syscall as syscall_pkg
import unsafe as _

function fixwd() {
    syscall_pkg::fixwd()
}

//x:linkname getwd cmd/vendor/golang.org/x/sys/plan9.Getwd
export function getwd() -> (string, Error) {
    return syscall_pkg::getwd()
}

//x:linkname chdir cmd/vendor/golang.org/x/sys/plan9.Chdir
export function chdir(path: string) -> Error {
    return syscall_pkg::chdir(path)
}
