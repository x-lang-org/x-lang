// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/zero_copy_freebsd.go
module os

import internal.poll
import io
import unsafe as _

//go:linkname poll_copy_file_range os.pollCopyFileRange
let poll_copy_file_range = poll::copy_file_range

function (f: &File).write_to_inner(w: io::Writer) -> (int64, boolean, Error) {
    return (0, false, nil)
}

function (mutable f: &File).read_from_inner(mutable r: io::Reader) -> (int64, boolean, Error) {
    let mutable written: int64 = 0
    let mutable handled: boolean = false
    let mutable err: Error = nil
    if f.file.append_mode {
        return (0, false, nil)
    }
    let mutable remain: int64 = 0
    let mutable lr: &io::LimitedReader = nil
    {
        (lr, r, remain) = try_limited_reader(r)
        if remain <= 0 {
            return (0, true, nil)
        }
    }
    let mutable src: &File = nil
    when r is {
        &File as v => {
            src = v
        }
        FileWithoutWriteTo as v => {
            src = v.file
        }
        _ => {
            return (0, false, nil)
        }
    }
    if src.check_valid("ReadFrom") != nil {
        return (0, false, nil)
    }
    (written, handled, err) = poll_copy_file_range(&f.file.pfd, &src.file.pfd, remain)
    if lr != nil {
        lr.n -= written
    }
    return (written, handled, wrap_syscall_error("copy_file_range", err))
}
