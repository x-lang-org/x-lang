// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/os/file_open_wasip1.go
module os

import internal.poll
import syscall
import unsafe as _

//go:linkname open_inner os.open
function open_inner(file_path: string, flag: integer, perm: uint32) -> (integer, poll::SysFile, Error) {
    if file_path == "" {
        return (-1, poll::SysFile {}, syscall::EINVAL)
    }
    let mutable abs_path = file_path
    if file_path[0] != '/' {
        let (wd, err) = syscall::getwd()
        if err != nil {
            return (-1, poll::SysFile {}, err)
        }
        abs_path = join_path(wd, file_path)
    }
    let (fd, err) = syscall::open(abs_path, flag, perm)
    return (fd, poll::SysFile { path: abs_path }, err)
}
