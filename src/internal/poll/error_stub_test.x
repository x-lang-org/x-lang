// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !linux

// X 0.0.1 — src/internal/poll/error_stub_test.x
module poll_test

import errors
import os
import runtime
import unsafe as _

//x:linkname bad_state_file internal/poll.badStateFile
function bad_state_file() -> (&os::File, Error) {
    return (nil, errors::new("not supported on " + runtime::GOOS))
}

//x:linkname is_bad_state_file_error internal/poll.isBadStateFileError
function is_bad_state_file_error(err: Error) -> (string, boolean) {
    return ("", false)
}
