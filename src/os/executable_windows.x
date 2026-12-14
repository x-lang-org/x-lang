// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/executable_windows.go
module os

import internal.syscall.windows
import syscall
import unsafe as _

//go:linkname get_module_file_name os.getModuleFileName
function get_module_file_name(handle: syscall::Handle) -> (string, Error) {
    let mutable n = 1024 as uint32
    let mutable buf: [uint16] = nil
    loop {
        buf = ([uint16])::with_length(n)
        let (r, err) = windows::get_module_file_name(handle, &buf[0], n)
        if err != nil {
            return ("", err)
        }
        if r < n {
            break
        }
        n += 1024
    }
    return (syscall::utf16_to_string(buf), nil)
}

//go:linkname executable_inner os.executable
function executable_inner() -> (string, Error) {
    return get_module_file_name(0)
}
