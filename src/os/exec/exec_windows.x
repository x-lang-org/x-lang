// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec/exec_windows.go
module exec

import io.fs
import syscall

// skip_stdin_copy_error optionally specifies a function which reports
// whether the provided stdin copy error should be ignored.
function skip_stdin_copy_error(err: Error) -> boolean {
    // Ignore ERROR_BROKEN_PIPE and ERROR_NO_DATA errors copying
    // to stdin if the program completed successfully otherwise.
    // See Issue 20445.
    const ERROR_NO_DATA = 0xe8 as syscall::Errno
    let (pe, ok) = try_as<&fs::PathError>(err)
    return ok and pe.op == "write" and pe.path == "|1" and (pe.err == syscall::ERROR_BROKEN_PIPE or pe.err == ERROR_NO_DATA)
}
