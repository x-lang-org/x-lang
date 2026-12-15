// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || windows
// Export guts for testing on posix.
// Since testing imports os and os imports internal/poll,
// the internal/poll tests can not be in package poll.

// X 0.0.3 — src/internal/poll/export_posix_test.x
module poll

export function (mutable fd: &FD).eof_error(n: integer, err: Error) -> Error {
    return fd.eof_error_inner(n, err)
}
