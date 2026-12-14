// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9 && !windows

// Translated from go1.27.5 src/os/exec/exec_unix.go
module exec

import io.fs
import syscall

// skip_stdin_copy_error optionally specifies a function which reports
// whether the provided stdin copy error should be ignored.
function skip_stdin_copy_error(err: Error) -> boolean {
    let (pe, ok) = try_as<&fs::PathError>(err)
    return ok and pe.op == "write" and pe.path == "|1" and pe.err == syscall::EPIPE
}
