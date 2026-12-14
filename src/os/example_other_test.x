// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows

// Translated from go1.27.5 src/os/example_other_test.go
module os_test

import errors
import unsafe as _

//go:linkname is_os_symlink_unsupported_error os.isOSSymlinkUnsupportedError
// is_os_symlink_unsupported_error returns true when err is an error
// returned by os.Symlink when symlinks are unsupported by OS.
function is_os_symlink_unsupported_error(err: Error) -> boolean {
    return errors::is(err, errors::err_unsupported)
}
