// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/poll/error_linux_test.x
module poll_test

import errors
import internal.poll
import os
import syscall
import unsafe as _

//x:linkname bad_state_file internal/poll.badStateFile
function bad_state_file() -> (&os::File, Error) {
    if os::getuid() != 0 {
        return (nil, errors::new("must be root"))
    }
    return os::open_file("/dev/net/tun", os::O_RDWR, 0)
}

//x:linkname is_bad_state_file_error internal/poll.isBadStateFileError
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
