// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/nonblocking_windows.go
module windows

import syscall
import unsafe

//go:linkname is_nonblock internal/syscall/windows.IsNonblock
// is_nonblock returns whether the file descriptor fd is opened
// in non-blocking mode, that is, the `windows::O_FILE_FLAG_OVERLAPPED` flag
// was set when the file was opened.
export function is_nonblock(fd: syscall::Handle) -> (boolean, Error) {
    let mutable info = FILE_MODE_INFORMATION {}
    {
        let err = nt_query_information_file(fd as syscall::Handle, &IO_STATUS_BLOCK {}, (&info) as unsafe::Pointer, unsafe::sizeof(info) as uint32, FILE_MODE_INFORMATION_inner)
        if err != nil {
            return (false, err)
        }
    }
    return (info.mode & (FILE_SYNCHRONOUS_IO_ALERT | FILE_SYNCHRONOUS_IO_NONALERT) == 0, nil)
}
