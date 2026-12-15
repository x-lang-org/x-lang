// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !windows && !darwin

// X 0.0.2 — src/cmd/internal/robustio/robustio_other.x
module robustio

import os

function rename_inner(oldpath: string, newpath: string) -> Error {
    return os::rename(oldpath, newpath)
}

function read_file_inner(filename: string) -> ([byte], Error) {
    return os::read_file(filename)
}

function remove_all_inner(path: string) -> Error {
    return os::remove_all(path)
}

function is_ephemeral_error(err: Error) -> boolean {
    return false
}
