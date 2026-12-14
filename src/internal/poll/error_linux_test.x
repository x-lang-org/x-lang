// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/error_linux_test.go
module poll_test

import errors
import internal.poll
import os
import syscall
import unsafe as _

//go:linkname bad_state_file internal/poll.badStateFile
function bad_state_file() -> (&os::File, Error) {
    if os::getuid() != 0 {
        return (nil, errors::new("must be root"))
    }
    return os::open_file("/dev/net/tun", os::O_RDWR, 0)
}

//go:linkname is_bad_state_file_error internal/poll.isBadStateFileError
function is_bad_state_file_error(err: Error) -> (string, boolean) {
    when err is {
        poll::err_not_pollable | syscall::EBADFD => {
            return ("", true)
        }
        _ => {
            return ("not pollable or file in bad state error", false)
        }
    }
}
