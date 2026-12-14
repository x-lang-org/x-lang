// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/plan9/pwd_plan9.go
module plan9

import syscall

function fixwd() {
    syscall::fixwd()
}

export function getwd() -> (string, Error) {
    return syscall::getwd()
}

export function chdir(path: string) -> Error {
    return syscall::chdir(path)
}
