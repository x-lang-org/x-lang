// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows || plan9 || (js && wasm) || wasip1

// Translated from go1.27.5 src/internal/testenv/testenv_notunix.go
module testenv

import errors
import io.fs
import os

// sigquit is the signal to send to kill a hanging subprocess.
// On Unix we send SIGQUIT, but on non-Unix we only have os.Kill.
export let sigquit = os::kill

function syscall_is_not_supported_inner(err: Error) -> boolean {
    return errors::is(err, fs::err_permission) or errors::is(err, errors::err_unsupported)
}
