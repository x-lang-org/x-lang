// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package testpty is a simple pseudo-terminal package for Unix systems,
// implemented by calling C functions via cgo.

// Translated from go1.27.5 src/internal/testpty/pty.go
module testpty

import errors
import fmt
import os

export struct PtyError {
    export func_name: string,
    export error_string: string,
    export errno: Error,
}

function pty_error(name: string, err: Error) -> &PtyError {
    return &PtyError { func_name: name, error_string: err.error(), errno: err }
}

export function (e: &PtyError).error() -> string {
    return fmt::sprintf("%s: %s", e.func_name, e.error_string)
}

export function (e: &PtyError).unwrap() -> Error {
    return e.errno
}

export let err_not_supported = errors::new("testpty.Open not implemented on this platform")

// open returns a control pty and the name of the linked process tty.
// If Open is not implemented on this platform, it returns ErrNotSupported.
export function open() -> (&os::File, string, Error) {
    return open_inner()
}
