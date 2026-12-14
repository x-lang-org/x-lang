// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/example_windows_test.go
module os_test

import errors
import syscall
import unsafe as _

//go:linkname is_os_symlink_unsupported_error os.isOSSymlinkUnsupportedError
// is_os_symlink_unsupported_error returns true when err is an error
// returned by os.Symlink when symlinks are unsupported by OS.
function is_os_symlink_unsupported_error(err: Error) -> boolean {
    return errors::is(err, errors::err_unsupported) or errors::is(err, syscall::EWINDOWS) or errors::is(err, syscall::ERROR_PRIVILEGE_NOT_HELD)
}
