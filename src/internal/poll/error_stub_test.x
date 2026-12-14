// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux

// Translated from go1.27.5 src/internal/poll/error_stub_test.go
module poll_test

import errors
import os
import runtime
import unsafe as _

//go:linkname bad_state_file internal/poll.badStateFile
function bad_state_file() -> (&os::File, Error) {
    return (nil, errors::new("not supported on " + runtime::GOOS))
}

//go:linkname is_bad_state_file_error internal/poll.isBadStateFileError
function is_bad_state_file_error(err: Error) -> (string, boolean) {
    return ("", false)
}
